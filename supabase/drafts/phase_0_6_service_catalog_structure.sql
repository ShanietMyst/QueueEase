-- QueueEase Phase 0.6: additive service catalog structure.
-- NOT APPLIED. Draft for review only; do not execute against Supabase.
--
-- Scope is intentionally limited to the service catalog, nullable service
-- associations, service-scoped/legacy-scoped uniqueness, queue counters, and
-- catalog/counter access controls. It does not modify RPCs or existing row
-- values, assign legacy rows to services, or seed any service.
--
-- Live baseline supplied for Phase 0.5.9.1:
--   * uq_schedules_date_slot and uq_queue_daily_number exist.
--   * queue_records.appointment_id is NOT NULL and UNIQUE.
--   * Existing schedules and queue records must retain NULL service_id.
-- Before deployment, confirm the two uniqueness definitions below still
-- match the live constraints. This migration fails closed if they do not.

begin;

-- Preflight guard for the exact old global uniqueness keys and the required
-- queue-to-appointment uniqueness. It checks definitions by column key rather
-- than relying only on local constraint-name assumptions. The old appointment
-- unique rule is verified but never dropped or changed in this migration.
do $phase_0_6_preflight$
declare
  v_schedule_keys text[];
  v_queue_keys text[];
  v_has_appointment_unique boolean;
  v_appointment_id_not_null boolean;
  v_has_referencing_foreign_key boolean;
  v_expected_index_columns_valid boolean;
  v_general_queue_count bigint;
begin
  if pg_catalog.to_regclass('public.hospital_services') is not null
     or pg_catalog.to_regclass('public.queue_counters') is not null then
    raise exception
      'hospital_services or queue_counters already exists; inspect existing objects before proceeding.';
  end if;

  if exists (
       select 1 from pg_catalog.pg_attribute a
        where a.attrelid = 'public.schedules'::regclass
          and a.attname = 'service_id'
          and not a.attisdropped
     )
     or exists (
       select 1 from pg_catalog.pg_attribute a
        where a.attrelid = 'public.queue_records'::regclass
          and a.attname in ('service_id', 'checked_in_at')
          and not a.attisdropped
     ) then
    raise exception
      'A target service/check-in column already exists; inspect existing objects before proceeding.';
  end if;

  if not exists (
       select 1
         from pg_catalog.pg_proc p
        where p.oid = pg_catalog.to_regprocedure('private.set_updated_at()')
          and p.prorettype = 'trigger'::regtype
     ) then
    raise exception
      'private.set_updated_at() is missing or does not return trigger; review the timestamp trigger dependency.';
  end if;

  select count(*) = 6
    into v_expected_index_columns_valid
    from (
      values
        ('schedules', 'service_date', 'date', true),
        ('schedules', 'time_slot', 'character varying(80)', true),
        ('queue_records', 'service_date', 'date', true),
        ('queue_records', 'service_name', 'character varying(80)', true),
        ('queue_records', 'queue_number_int', 'integer', true),
        ('queue_records', 'status', 'text', true)
    ) as expected(table_name, column_name, formatted_type, must_be_not_null)
    join pg_catalog.pg_class t
      on t.relname = expected.table_name
    join pg_catalog.pg_namespace n
      on n.oid = t.relnamespace and n.nspname = 'public'
    join pg_catalog.pg_attribute a
      on a.attrelid = t.oid
     and a.attname = expected.column_name
     and not a.attisdropped
   where pg_catalog.format_type(a.atttypid, a.atttypmod) = expected.formatted_type
     and a.attnotnull = expected.must_be_not_null;

  if not coalesce(v_expected_index_columns_valid, false) then
    raise exception
      'Schedule/queue index columns do not match the expected local types and NOT NULL definitions; inspect live metadata.';
  end if;

  select pg_catalog.array_agg(a.attname::text order by k.ordinality)
    into v_schedule_keys
    from pg_catalog.pg_constraint c
    cross join lateral pg_catalog.unnest(c.conkey)
      with ordinality as k(attnum, ordinality)
    join pg_catalog.pg_attribute a
      on a.attrelid = c.conrelid and a.attnum = k.attnum
   where c.conrelid = 'public.schedules'::regclass
     and c.conname = 'uq_schedules_date_slot'
     and c.contype = 'u';

  if v_schedule_keys is distinct from array['service_date', 'time_slot']::text[] then
    raise exception
      'Expected public.schedules.uq_schedules_date_slot UNIQUE (service_date, time_slot); found %.',
      coalesce(v_schedule_keys::text, 'no matching unique constraint');
  end if;

  select pg_catalog.array_agg(a.attname::text order by k.ordinality)
    into v_queue_keys
    from pg_catalog.pg_constraint c
    cross join lateral pg_catalog.unnest(c.conkey)
      with ordinality as k(attnum, ordinality)
    join pg_catalog.pg_attribute a
      on a.attrelid = c.conrelid and a.attnum = k.attnum
   where c.conrelid = 'public.queue_records'::regclass
     and c.conname = 'uq_queue_daily_number'
     and c.contype = 'u';

  if v_queue_keys is distinct from
     array['service_date', 'service_name', 'queue_number_int']::text[] then
    raise exception
      'Expected public.queue_records.uq_queue_daily_number UNIQUE (service_date, service_name, queue_number_int); found %.',
      coalesce(v_queue_keys::text, 'no matching unique constraint');
  end if;

  -- Dropping a referenced unique constraint must not cascade. Detect known FK
  -- dependencies explicitly so the migration stops with a targeted message.
  select exists (
    select 1
      from pg_catalog.pg_constraint old_unique
      join pg_catalog.pg_constraint referencing_fk
        on referencing_fk.contype = 'f'
       and referencing_fk.conindid = old_unique.conindid
     where old_unique.contype = 'u'
       and (
         (old_unique.conrelid = 'public.schedules'::regclass
          and old_unique.conname = 'uq_schedules_date_slot')
         or
         (old_unique.conrelid = 'public.queue_records'::regclass
          and old_unique.conname = 'uq_queue_daily_number')
       )
  ) into v_has_referencing_foreign_key;

  if v_has_referencing_foreign_key then
    raise exception
      'A foreign key depends on a uniqueness constraint this migration replaces; review dependencies first.';
  end if;

  select exists (
    select 1
      from pg_catalog.pg_constraint c
     where c.conrelid = 'public.queue_records'::regclass
       and c.contype = 'u'
       and (
         select pg_catalog.array_agg(a.attname::text order by k.ordinality)
           from pg_catalog.unnest(c.conkey)
             with ordinality as k(attnum, ordinality)
           join pg_catalog.pg_attribute a
             on a.attrelid = c.conrelid and a.attnum = k.attnum
       ) = array['appointment_id']::text[]
  ) into v_has_appointment_unique;

  select a.attnotnull
    into v_appointment_id_not_null
    from pg_catalog.pg_attribute a
   where a.attrelid = 'public.queue_records'::regclass
     and a.attname = 'appointment_id'
     and not a.attisdropped;

  if not coalesce(v_has_appointment_unique, false)
     or not coalesce(v_appointment_id_not_null, false) then
    raise exception
      'queue_records.appointment_id must remain NOT NULL with a single-column UNIQUE constraint.';
  end if;

  -- The hosted preflight reported seven historical General queue rows. This
  -- migration adds nullable service_id values and replaces only uniqueness
  -- indexes; it must never classify or rewrite those rows.
  select pg_catalog.count(*) into v_general_queue_count
    from public.queue_records q where q.service_name = 'General';
  if v_general_queue_count <> 7 then
    raise exception
      'Phase 0.6 preflight: expected the seven reported historical General queue rows, found %. Reconcile the baseline before deployment.',
      v_general_queue_count;
  end if;
end;
$phase_0_6_preflight$;

-- No services are inserted here. Catalog records require a separately reviewed
-- admin-authorized operation and explicit hospital approval.
create table public.hospital_services (
  id bigint generated by default as identity primary key,
  service_code varchar(80) not null unique,
  service_name varchar(120) not null,
  description text not null default '',
  is_active boolean not null default false,
  is_bookable boolean not null default false,
  is_published boolean not null default false,
  display_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint hospital_services_code_check
    check (service_code ~ '^[a-z0-9][a-z0-9_-]{0,79}$'),
  constraint hospital_services_name_check
    check (pg_catalog.btrim(service_name) <> ''),
  constraint hospital_services_display_order_check
    check (display_order >= 0),
  constraint hospital_services_bookable_active_check
    check (not is_bookable or is_active)
);

-- Keep updated_at consistent with the existing application-table convention.
-- This uses the private trigger helper defined by the initial schema migration;
-- it does not add or replace a client-callable RPC.
create trigger hospital_services_set_updated_at
  before update on public.hospital_services
  for each row execute function private.set_updated_at();

-- Revoke any privileges introduced by the migration executor's default ACLs.
-- Column-level SELECT is granted below only for the public catalog fields.
revoke all privileges on table public.hospital_services
  from public, anon, authenticated;

-- Identity sequences can receive their own default privileges. Revoke client
-- sequence access without assuming the generated sequence's exact name.
do $phase_0_6_sequence_privileges$
declare
  v_sequence text;
begin
  v_sequence := pg_catalog.pg_get_serial_sequence(
    'public.hospital_services', 'id'
  );
  if v_sequence is not null then
    execute pg_catalog.format(
      'revoke all privileges on sequence %s from public, anon, authenticated',
      v_sequence
    );
  end if;
end;
$phase_0_6_sequence_privileges$;

-- Legacy schedules remain NULL-associated and unchanged. New schedule RPCs
-- must require an explicit service_id; no default-to-General trigger is added.
alter table public.schedules
  add column service_id bigint;
alter table public.schedules
  add constraint schedules_service_id_fkey
  foreign key (service_id)
  references public.hospital_services (id)
  on delete restrict;

-- Historical queues remain NULL-associated and retain checked_in_at = NULL.
-- Future check-in RPCs must explicitly set both service_id and checked_in_at.
alter table public.queue_records
  add column service_id bigint,
  add column checked_in_at timestamptz;
alter table public.queue_records
  add constraint queue_records_service_id_fkey
  foreign key (service_id)
  references public.hospital_services (id)
  on delete restrict;

-- Build replacement uniqueness before removing the old global constraints.
-- The partial indexes apply service/date/slot uniqueness to assigned schedules
-- and preserve global date/slot uniqueness for legacy NULL-service schedules.
-- A duplicate group causes CREATE UNIQUE INDEX to fail and rolls this whole
-- transaction back without changing any records.
create unique index schedules_service_date_slot_uq_idx
  on public.schedules (service_id, service_date, time_slot)
  where service_id is not null;
create unique index schedules_legacy_date_slot_uq_idx
  on public.schedules (service_date, time_slot)
  where service_id is null;

-- These drops are guarded by the exact catalog checks above. The replacement
-- indexes already exist in this transaction before the old constraints are
-- removed. Existing schedule rows remain protected by the legacy partial index.
alter table public.schedules
  drop constraint uq_schedules_date_slot;

-- Assigned queues are unique by service/date/number. Legacy NULL-service rows
-- retain their original uniqueness scope by date/service_name/number.
create unique index queue_records_service_number_uq_idx
  on public.queue_records (service_id, service_date, queue_number_int)
  where service_id is not null;
create unique index queue_records_legacy_number_uq_idx
  on public.queue_records (service_date, service_name, queue_number_int)
  where service_id is null;

-- Preserve queue_records.appointment_id NOT NULL and UNIQUE: the migration has
-- not altered it, and the preflight guard above fails if that protection is
-- missing. Only the global queue-number constraint is replaced.
alter table public.queue_records
  drop constraint uq_queue_daily_number;

-- idx_queue_order supports the legacy service_name path. This additional index
-- supports service/date/status/order queries for new assigned queue records.
-- No extra schedule index is added because the unique service/date/slot index
-- supports the service/date lookup prefix.
create index queue_records_service_order_idx
  on public.queue_records
    (service_id, service_date, status, checked_in_at, queue_number_int)
  where service_id is not null;

-- Counters start empty. next_number means the next number a future atomic
-- check-in RPC will allocate. No historical queue numbers seed these rows.
create table public.queue_counters (
  service_id bigint not null
    references public.hospital_services (id) on delete restrict,
  service_date date not null,
  next_number integer not null check (next_number > 0),
  primary key (service_id, service_date)
);

-- Counters have RLS enabled and no client table privileges or policies.
alter table public.queue_counters enable row level security;
revoke all privileges on table public.queue_counters
  from public, anon, authenticated;

-- Public callers can read only the approved catalog columns. Service codes and
-- publication/activation/bookability flags remain private to later admin RPCs.
alter table public.hospital_services enable row level security;
grant select (id, service_name, description, display_order)
  on table public.hospital_services to anon, authenticated;

create policy hospital_services_anon_published_read
  on public.hospital_services
  for select to anon
  using (is_published and is_active and is_bookable);

create policy hospital_services_authenticated_patient_read
  on public.hospital_services
  for select to authenticated
  using (is_published and is_active and is_bookable);

create policy hospital_services_authenticated_admin_read
  on public.hospital_services
  for select to authenticated
  using ((select private.is_queueease_admin()));

commit;

-- NOT APPLIED. Review-only draft. No Supabase connection or SQL execution has
-- been performed. Do not deploy until the live checks documented in the review
-- report have been completed and the migration is approved.
