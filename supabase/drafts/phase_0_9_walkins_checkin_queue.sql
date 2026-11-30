-- QueueEase Phase 0.9 — walk-in registration and appointment check-in.
-- LOCAL REVIEW DRAFT ONLY. DO NOT APPLY TO THE LIVE PROJECT FROM THIS FILE.
--
-- Dependencies: reviewed Phase 0.6 service structure, Phase 0.6.2 Manila
-- date/approval behavior, Phase 0.6.3 capacity locking, and Phase 0.8 service
-- schedules/references. Reconcile live signatures, grants, constraints,
-- schedule columns, service codes, and private helpers before deployment.
-- This migration preserves all historical appointment and queue values.

begin;

-- Accountless appointments use NULL instead of a fabricated email address.
-- Verify the reported current NOT NULL contract and refuse any unexpected
-- nullable/changed schema before relaxing it. The check also confirms there
-- are no pre-existing NULLs; this migration performs no email data updates.
do $phase_0_9_email_preflight$
declare
  v_email_not_null boolean;
begin
  select a.attnotnull into v_email_not_null
    from pg_catalog.pg_attribute a
   where a.attrelid = 'public.appointments'::regclass
     and a.attname = 'email' and a.attnum > 0 and not a.attisdropped;
  if v_email_not_null is distinct from true then
    raise exception
      'Phase 0.9 preflight: appointments.email must match the reported existing NOT NULL column before the accountless-walk-in change.';
  end if;
  if exists (select 1 from public.appointments a where a.email is null) then
    raise exception
      'Phase 0.9 preflight: existing appointment email values are inconsistent with the NOT NULL contract; preserve and inspect them before continuing.';
  end if;
end;
$phase_0_9_email_preflight$;

-- Existing email values remain exactly as stored. NULL becomes permitted only
-- for new accountless rows; no placeholder address or historical rewrite.
alter table public.appointments alter column email drop not null;
comment on column public.appointments.email is
  'Optional for accountless walk-ins; existing patient email values are preserved.';

-- Service codes may be up to 80 characters. Leave room for the separator and
-- sequence suffix; no queue prefix is generated except from hospital_services.
alter table public.queue_records alter column queue_number type varchar(100);
alter table public.queue_records alter column service_name type varchar(120);

-- Priority is admin-verified. Nullable values preserve historical records and
-- avoid guessing the priority of pre-migration users or queue entries.
alter table public.users
  add column priority_type text,
  add column priority_verified_at timestamptz,
  add column priority_verified_by uuid references public.users(id) on delete set null;
alter table public.users
  add constraint users_priority_type_check
  check (priority_type is null or priority_type in ('senior_citizen', 'pwd'))
  not valid;
alter table public.appointments add column walk_in_priority_type text;
alter table public.appointments
  add constraint appointments_walk_in_priority_type_check
  check (walk_in_priority_type is null or
    (appointment_source = 'walk_in' and walk_in_priority_type in ('senior_citizen', 'pwd')))
  not valid;
alter table public.queue_records
  add column priority_verified boolean,
  add column priority_type text;
alter table public.queue_records
  add constraint queue_records_priority_snapshot_check
  check ((priority_verified is null and priority_type is null)
    or (priority_verified = false and priority_type is null)
    or (priority_verified = true and priority_type in ('senior_citizen', 'pwd')))
  not valid;
do $phase_0_9_serving_queue_preflight$
begin
  if exists (
    select 1 from public.queue_records q
     where q.service_id is not null and q.status = 'Serving'
     group by q.service_id, q.service_date having pg_catalog.count(*) > 1
  ) then
    raise exception 'Phase 0.9 preflight failed: a service/date has multiple active Serving entries; reconcile through an approved process before continuing.';
  end if;
end;
$phase_0_9_serving_queue_preflight$;
create unique index queue_records_one_serving_per_service_day_uq_idx
  on public.queue_records(service_id, service_date)
  where service_id is not null and status = 'Serving';
comment on column public.users.priority_type is
  'Admin-verified category used for future check-ins; NULL means regular/unverified.';
comment on column public.queue_records.priority_verified is
  'Immutable-at-application-level priority snapshot taken at successful check-in; NULL is historical/unknown.';
comment on column public.queue_records.priority_type is
  'Priority category snapshot taken at check-in; Senior Citizen and PWD share the same priority rank.';

create table public.queueease_checkin_policy (
  id smallint primary key check (id = 1),
  open_minutes_before integer,
  close_minutes_after integer,
  updated_at timestamptz not null default now(),
  constraint checkin_window_values_check check (
    (open_minutes_before is null and close_minutes_after is null)
    or (open_minutes_before between 0 and 1440
      and close_minutes_after between 0 and 1440)
  )
);
insert into public.queueease_checkin_policy (id, open_minutes_before, close_minutes_after)
values (1, null, null);
alter table public.queueease_checkin_policy enable row level security;
revoke all privileges on table public.queueease_checkin_policy
  from public, anon, authenticated;

create function public.admin_get_checkin_policy()
returns table (open_minutes_before integer, close_minutes_after integer)
language plpgsql stable security definer set search_path = ''
as $function$
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  return query select p.open_minutes_before, p.close_minutes_after
    from public.queueease_checkin_policy p where p.id = 1;
end;
$function$;
alter function public.admin_get_checkin_policy() owner to postgres;
revoke all on function public.admin_get_checkin_policy() from public, anon, authenticated;
grant execute on function public.admin_get_checkin_policy() to authenticated;

create function public.admin_set_checkin_policy(
  p_open_minutes_before integer,
  p_close_minutes_after integer
)
returns void
language plpgsql security definer set search_path = ''
as $function$
begin
  if auth.uid() is null or not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if (p_open_minutes_before is null) <> (p_close_minutes_after is null)
     or (p_open_minutes_before is not null and
       (p_open_minutes_before not between 0 and 1440
        or p_close_minutes_after not between 0 and 1440)) then
    raise exception using errcode = '22023',
      message = 'Set both check-in limits from 0 to 1440 minutes, or leave both blank to disable check-in.';
  end if;
  update public.queueease_checkin_policy
     set open_minutes_before = p_open_minutes_before,
         close_minutes_after = p_close_minutes_after,
         updated_at = pg_catalog.now()
   where id = 1;
  perform private.write_activity(auth.uid(), 'administrator',
    'checkin_policy_updated', 'system_setting', null,
    pg_catalog.jsonb_build_object('open_minutes_before', p_open_minutes_before,
      'close_minutes_after', p_close_minutes_after));
end;
$function$;
alter function public.admin_set_checkin_policy(integer, integer) owner to postgres;
revoke all on function public.admin_set_checkin_policy(integer, integer) from public, anon, authenticated;
grant execute on function public.admin_set_checkin_policy(integer, integer) to authenticated;

create function public.admin_register_walk_in(
  p_service_id bigint,
  p_schedule_id bigint,
  p_full_name text,
  p_contact_number text,
  p_purpose text,
  p_priority_type text default null
)
returns table (appointment_id bigint, appointment_reference text)
language plpgsql security definer set search_path = ''
as $function$
declare
  v_schedule public.schedules%rowtype;
  v_service public.hospital_services%rowtype;
  v_count bigint;
  v_id bigint;
  v_reference text;
begin
  if auth.uid() is null or not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_service_id is null or p_schedule_id is null
     or p_full_name is null or pg_catalog.char_length(pg_catalog.btrim(p_full_name)) not between 2 and 150
     or p_contact_number is null or pg_catalog.char_length(pg_catalog.btrim(p_contact_number)) not between 1 and 30
     or p_purpose is null or pg_catalog.char_length(pg_catalog.btrim(p_purpose)) not between 2 and 160
     or (p_priority_type is not null and p_priority_type not in ('senior_citizen', 'pwd')) then
    raise exception using errcode = '22023', message = 'Provide a valid name, contact number, service, schedule, and purpose.';
  end if;

  select hs.* into v_service from public.hospital_services hs
   where hs.id = p_service_id and hs.is_active;
  if not found then
    raise exception using errcode = 'P0002', message = 'Choose an active hospital service.';
  end if;
  select s.* into v_schedule from public.schedules s
   where s.id = p_schedule_id and s.service_id = p_service_id
   for update;
  if not found or not v_schedule.is_available
     or v_schedule.service_date < private.queueease_today()
     or v_schedule.start_time is null or v_schedule.end_time is null
     or v_schedule.end_time <= v_schedule.start_time then
    raise exception using errcode = 'P0002', message = 'Choose a valid available schedule for this service.';
  end if;
  select pg_catalog.count(*) into v_count from public.appointments a
   where a.schedule_id = v_schedule.id
     and a.status in ('Pending', 'Confirmed', 'Completed');
  if v_count >= v_schedule.capacity then
    raise exception using errcode = '23514', message = 'This schedule has reached its shared appointment and walk-in capacity.';
  end if;

  v_reference := 'APT-' || pg_catalog.to_char(v_schedule.service_date, 'YYYY') || '-'
    || pg_catalog.lpad(pg_catalog.nextval('public.appointment_reference_seq')::text, 6, '0');
  insert into public.appointments (
    user_id, schedule_id, full_name, contact_number, email, purpose, notes,
    appointment_date, time_slot, details, status, appointment_reference, appointment_source,
    walk_in_priority_type
  ) values (
    null, v_schedule.id, pg_catalog.btrim(p_full_name), pg_catalog.btrim(p_contact_number),
    null, pg_catalog.btrim(p_purpose), '', v_schedule.service_date, v_schedule.time_slot,
    pg_catalog.btrim(p_purpose), 'Confirmed', v_reference, 'walk_in', p_priority_type
  ) returning id into v_id;

  perform private.write_activity(auth.uid(), 'administrator', 'walk_in_registered',
    'appointment', v_id, pg_catalog.jsonb_build_object('service_id', p_service_id,
      'schedule_id', v_schedule.id, 'appointment_reference', v_reference,
      'priority_type', p_priority_type));
  return query select v_id, v_reference;
end;
$function$;
alter function public.admin_register_walk_in(bigint, bigint, text, text, text, text) owner to postgres;
revoke all on function public.admin_register_walk_in(bigint, bigint, text, text, text, text)
  from public, anon, authenticated;
grant execute on function public.admin_register_walk_in(bigint, bigint, text, text, text, text)
  to authenticated;

create function public.check_in_appointment(p_appointment_id bigint)
returns table (queue_id bigint, queue_number text, appointment_reference text, checked_in_at timestamptz)
language plpgsql security definer set search_path = ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_is_admin boolean;
  v_schedule_id bigint;
  v_schedule_date date;
  v_time_slot text;
  v_service_id bigint;
  v_service_name text;
  v_schedule public.schedules%rowtype;
  v_appointment public.appointments%rowtype;
  v_service public.hospital_services%rowtype;
  v_policy public.queueease_checkin_policy%rowtype;
  v_number integer;
  v_queue_number text;
  v_queue_id bigint;
  v_checked_in_at timestamptz;
  v_priority_type text;
begin
  if v_uid is null or not private.is_queueease_active_user() then
    raise exception using errcode = '42501', message = 'An active QueueEase session is required.';
  end if;
  v_is_admin := private.is_queueease_admin();

  -- Read schedule identity first, then lock in the same order used by
  -- appointment booking/approval. The unique appointment_id constraint is the
  -- final guard against a second queue entry.
  select a.schedule_id, s.service_date, s.time_slot, s.service_id, hs.service_name::text
    into v_schedule_id, v_schedule_date, v_time_slot, v_service_id, v_service_name
    from public.appointments a join public.schedules s on s.id = a.schedule_id
    join public.hospital_services hs on hs.id = s.service_id
   where a.id = p_appointment_id
     and (v_is_admin or a.user_id = v_uid);
  if not found then
    raise exception using errcode = 'P0002', message = 'Appointment not found.';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'queueease-schedule|' || v_schedule_date::text || '|' || pg_catalog.btrim(v_time_slot), 0));
  -- Match service queue operations' lock order: schedule key, queue day, then
  -- schedule/appointment rows. This serializes successful check-ins against
  -- Call Next while avoiding lock inversion with queue status changes.
  perform private.lock_queue_day(v_schedule_date, v_service_name);
  select s.* into v_schedule from public.schedules s where s.id = v_schedule_id for update;
  if not found or v_schedule.service_date is distinct from v_schedule_date
     or v_schedule.time_slot is distinct from v_time_slot
     or v_schedule.service_id is distinct from v_service_id then
    raise exception using errcode = '40001', message = 'The appointment schedule changed; retry check-in.';
  end if;
  select a.* into v_appointment from public.appointments a
   where a.id = p_appointment_id and (v_is_admin or a.user_id = v_uid) for update;
  if not found or v_appointment.schedule_id is distinct from v_schedule.id then
    raise exception using errcode = 'P0002', message = 'Appointment not found.';
  end if;
  if v_appointment.status <> 'Confirmed' then
    raise exception using errcode = '23514', message = 'Only confirmed appointments can be checked in.';
  end if;
  if exists (select 1 from public.queue_records q where q.appointment_id = p_appointment_id) then
    raise exception using errcode = '23514', message = 'This appointment has already been checked in.';
  end if;
  if v_schedule.service_date <> private.queueease_today()
     or v_schedule.start_time is null or v_schedule.end_time is null
     or v_schedule.end_time <= v_schedule.start_time then
    raise exception using errcode = '23514', message = 'Check-in is available only on the appointment date for a valid service schedule.';
  end if;
  select p.* into v_policy from public.queueease_checkin_policy p where p.id = 1;
  if not found or v_policy.open_minutes_before is null or v_policy.close_minutes_after is null then
    raise exception using errcode = '23514', message = 'Check-in is not configured. Please contact the hospital administrator.';
  end if;
  select hs.* into v_service from public.hospital_services hs
   where hs.id = v_schedule.service_id and hs.is_active;
  if not found or pg_catalog.btrim(v_service.service_code) = '' then
    raise exception using errcode = '23514', message = 'The appointment service has no approved queue code.';
  end if;
  if v_appointment.appointment_source = 'walk_in' then
    v_priority_type := v_appointment.walk_in_priority_type;
  elsif v_appointment.user_id is not null then
    select u.priority_type into v_priority_type
      from public.users u where u.id = v_appointment.user_id for update;
  end if;
  -- Timestamp after all lock waits so the window and priority ordering use the
  -- actual successful check-in time rather than transaction start time.
  v_checked_in_at := pg_catalog.clock_timestamp();
  if v_checked_in_at < ((v_schedule.service_date + v_schedule.start_time)
        at time zone 'Asia/Manila') - pg_catalog.make_interval(mins => v_policy.open_minutes_before)
     or v_checked_in_at > ((v_schedule.service_date + v_schedule.start_time)
        at time zone 'Asia/Manila') + pg_catalog.make_interval(mins => v_policy.close_minutes_after) then
    raise exception using errcode = '23514', message = 'This appointment is outside its configured check-in window.';
  end if;

  insert into public.queue_counters(service_id, service_date, next_number)
  values (v_service.id, v_schedule.service_date, 2)
  on conflict (service_id, service_date) do update
    set next_number = public.queue_counters.next_number + 1
  returning next_number - 1 into v_number;
  v_queue_number := v_service.service_code || '-' || pg_catalog.lpad(v_number::text, 3, '0');
  insert into public.queue_records (
    appointment_id, queue_number, queue_number_int, service_date, service_name,
    status, service_id, checked_in_at, priority_verified, priority_type
  ) values (
    v_appointment.id, v_queue_number, v_number, v_schedule.service_date,
    v_service.service_name, 'Waiting', v_service.id, v_checked_in_at,
    v_priority_type is not null, v_priority_type
  ) returning id into v_queue_id;

  if v_appointment.user_id is not null then
    perform private.write_notification(v_appointment.user_id, 'user', 'appointments',
      'Checked in', 'You are checked in. Your queue number is ' || v_queue_number || '.',
      'appointment-checked-in-' || v_appointment.id::text);
  end if;
  perform private.write_activity(v_uid,
    case when v_is_admin then 'administrator' else 'user' end,
    'appointment_checked_in', 'queue_record', v_queue_id,
    pg_catalog.jsonb_build_object('appointment_id', v_appointment.id,
      'appointment_reference', v_appointment.appointment_reference,
      'queue_number', v_queue_number));
  return query select v_queue_id, v_queue_number,
    v_appointment.appointment_reference::text, v_checked_in_at;
end;
$function$;
alter function public.check_in_appointment(bigint) owner to postgres;
revoke all on function public.check_in_appointment(bigint) from public, anon, authenticated;
grant execute on function public.check_in_appointment(bigint) to authenticated;

create function public.admin_list_patient_priorities()
returns table (user_id uuid, full_name text, email text, priority_type text, verified_at timestamptz)
language plpgsql stable security definer set search_path = ''
as $function$
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  return query
  select u.id, u.full_name::text, u.email::text,
         u.priority_type, u.priority_verified_at
    from public.users u
   where u.role = 'user'
   order by u.full_name, u.id;
end;
$function$;
alter function public.admin_list_patient_priorities() owner to postgres;
revoke all on function public.admin_list_patient_priorities() from public, anon, authenticated;
grant execute on function public.admin_list_patient_priorities() to authenticated;

create function public.admin_set_patient_priority(
  p_user_id uuid,
  p_priority_type text
)
returns void
language plpgsql security definer set search_path = ''
as $function$
declare
  v_actor uuid := auth.uid();
  v_previous text;
begin
  if v_actor is null or not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_user_id is null or (p_priority_type is not null
      and p_priority_type not in ('senior_citizen', 'pwd')) then
    raise exception using errcode = '22023',
      message = 'Choose Senior Citizen, PWD, or revoke priority verification.';
  end if;
  select u.priority_type into v_previous from public.users u
   where u.id = p_user_id and u.role = 'user' for update;
  if not found then
    raise exception using errcode = 'P0002', message = 'Active patient account not found.';
  end if;
  update public.users
     set priority_type = p_priority_type,
         priority_verified_at = case when p_priority_type is null then null else pg_catalog.now() end,
         priority_verified_by = case when p_priority_type is null then null else v_actor end
   where id = p_user_id;
  perform private.write_activity(v_actor, 'administrator',
    case when p_priority_type is null then 'patient_priority_revoked'
         else 'patient_priority_verified' end,
    'user', null::bigint,
    pg_catalog.jsonb_build_object('user_id', p_user_id,
      'previous_priority_type', v_previous,
      'priority_type', p_priority_type));
end;
$function$;
alter function public.admin_set_patient_priority(uuid, text) owner to postgres;
revoke all on function public.admin_set_patient_priority(uuid, text) from public, anon, authenticated;
grant execute on function public.admin_set_patient_priority(uuid, text) to authenticated;

create function public.admin_set_walk_in_priority(
  p_appointment_id bigint,
  p_priority_type text
)
returns void
language plpgsql security definer set search_path = ''
as $function$
declare
  v_actor uuid := auth.uid();
  v_appointment public.appointments%rowtype;
  v_previous text;
begin
  if v_actor is null or not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_appointment_id is null or (p_priority_type is not null
      and p_priority_type not in ('senior_citizen', 'pwd')) then
    raise exception using errcode = '22023', message = 'Choose Senior Citizen, PWD, or revoke priority verification.';
  end if;
  select a.* into v_appointment from public.appointments a
   where a.id = p_appointment_id and a.user_id is null
     and a.appointment_source = 'walk_in' and a.status = 'Confirmed'
   for update;
  if not found then
    raise exception using errcode = 'P0002', message = 'An unchecked-in confirmed walk-in appointment was not found.';
  end if;
  if exists (select 1 from public.queue_records q where q.appointment_id = p_appointment_id) then
    raise exception using errcode = '23514', message = 'Priority snapshots cannot be changed after check-in.';
  end if;
  v_previous := v_appointment.walk_in_priority_type;
  update public.appointments set walk_in_priority_type = p_priority_type where id = p_appointment_id;
  perform private.write_activity(v_actor, 'administrator',
    case when p_priority_type is null then 'walk_in_priority_revoked' else 'walk_in_priority_verified' end,
    'appointment', p_appointment_id,
    pg_catalog.jsonb_build_object('previous_priority_type', v_previous,
      'priority_type', p_priority_type));
end;
$function$;
alter function public.admin_set_walk_in_priority(bigint, text) owner to postgres;
revoke all on function public.admin_set_walk_in_priority(bigint, text) from public, anon, authenticated;
grant execute on function public.admin_set_walk_in_priority(bigint, text) to authenticated;

create function public.admin_list_walk_in_priorities()
returns table (appointment_id bigint, walk_in_priority_type text)
language plpgsql stable security definer set search_path = ''
as $function$
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  return query select a.id, a.walk_in_priority_type
    from public.appointments a
   where a.user_id is null and a.appointment_source = 'walk_in';
end;
$function$;
alter function public.admin_list_walk_in_priorities() owner to postgres;
revoke all on function public.admin_list_walk_in_priorities() from public, anon, authenticated;
grant execute on function public.admin_list_walk_in_priorities() to authenticated;

create function public.admin_list_service_queues(p_service_date date)
returns table (
  queue_id bigint, service_id bigint, service_name text, queue_number text,
  queue_number_int integer, status text, checked_in_at timestamptz,
  priority_verified boolean, priority_type text, patient_name text, purpose text
)
language plpgsql stable security definer set search_path = ''
as $function$
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_service_date is null then
    raise exception using errcode = '22023', message = 'A queue date is required.';
  end if;
  return query
  select q.id, q.service_id, hs.service_name::text, q.queue_number::text,
         q.queue_number_int, q.status::text, q.checked_in_at,
         q.priority_verified, q.priority_type,
         a.full_name::text, a.purpose::text
    from public.queue_records q
    join public.hospital_services hs on hs.id = q.service_id
    join public.appointments a on a.id = q.appointment_id
   where q.service_id is not null and q.service_date = p_service_date
   order by q.service_id,
     q.priority_verified desc nulls last,
     q.checked_in_at asc nulls last,
     q.queue_number_int;
end;
$function$;
alter function public.admin_list_service_queues(date) owner to postgres;
revoke all on function public.admin_list_service_queues(date) from public, anon, authenticated;
grant execute on function public.admin_list_service_queues(date) to authenticated;

create function public.admin_list_legacy_general_queue(p_service_date date)
returns table (
  id bigint, appointment_id bigint, queue_number text, queue_number_int integer,
  service_date date, service_name text, status text
)
language plpgsql stable security definer set search_path = ''
as $function$
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_service_date is null then
    raise exception using errcode = '22023', message = 'A queue date is required.';
  end if;
  return query select q.id, q.appointment_id, q.queue_number::text,
      q.queue_number_int, q.service_date, q.service_name::text, q.status::text
    from public.queue_records q
   where q.service_id is null and q.service_name = 'General'
     and q.service_date = p_service_date
   order by q.queue_number_int;
end;
$function$;
alter function public.admin_list_legacy_general_queue(date) owner to postgres;
revoke all on function public.admin_list_legacy_general_queue(date) from public, anon, authenticated;
grant execute on function public.admin_list_legacy_general_queue(date) to authenticated;

create function public.admin_advance_service_queue(p_service_id bigint)
returns text
language plpgsql security definer set search_path = ''
as $function$
declare
  v_date date := private.queueease_today();
  v_service public.hospital_services%rowtype;
  v_next public.queue_records%rowtype;
  v_user_id uuid;
begin
  if auth.uid() is null or not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  select hs.* into v_service from public.hospital_services hs where hs.id = p_service_id;
  if not found then
    raise exception using errcode = 'P0002', message = 'Hospital service not found.';
  end if;
  perform private.lock_queue_day(v_date, v_service.service_name);
  if exists (select 1 from public.queue_records q
      where q.service_id = p_service_id and q.service_date = v_date and q.status = 'Serving') then
    raise exception using errcode = '23514', message = 'Complete, skip, or recall the currently serving entry before calling next.';
  end if;
  select q.* into v_next from public.queue_records q
    join public.appointments a on a.id = q.appointment_id
   where q.service_id = p_service_id and q.service_date = v_date
     and q.status = 'Waiting' and a.status = 'Confirmed'
   order by q.priority_verified desc nulls last,
     q.checked_in_at asc nulls last, q.queue_number_int
   limit 1 for update;
  if not found then
    raise exception using errcode = 'P0002', message = 'There are no waiting queue entries for this service.';
  end if;
  update public.queue_records set status = 'Serving' where id = v_next.id;
  select a.user_id into v_user_id from public.appointments a where a.id = v_next.appointment_id;
  if v_user_id is not null then
    perform private.write_notification(v_user_id, 'user', 'queue_updates',
      'Your turn', 'Queue number ' || v_next.queue_number || ' is now being served.',
      'service-queue-serving-' || v_next.id::text);
  end if;
  perform private.write_activity(auth.uid(), 'administrator', 'service_queue_called_next',
    'queue_record', v_next.id,
    pg_catalog.jsonb_build_object('service_id', p_service_id,
      'queue_number', v_next.queue_number));
  return v_next.queue_number;
end;
$function$;
alter function public.admin_advance_service_queue(bigint) owner to postgres;
revoke all on function public.admin_advance_service_queue(bigint) from public, anon, authenticated;
grant execute on function public.admin_advance_service_queue(bigint) to authenticated;

create function public.admin_set_service_queue_status(
  p_queue_id bigint,
  p_status text
)
returns void
language plpgsql security definer set search_path = ''
as $function$
declare
  v_service_id bigint;
  v_queue_date date;
  v_service_name text;
  v_schedule_date date;
  v_time_slot text;
  v_schedule_id bigint;
  v_schedule public.schedules%rowtype;
  v_appointment public.appointments%rowtype;
  v_record public.queue_records%rowtype;
begin
  if auth.uid() is null or not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_status not in ('Serving', 'Completed', 'Skipped', 'Waiting', 'Cancelled') then
    raise exception using errcode = '22023', message = 'Unsupported service queue action.';
  end if;
  select q.service_id, q.service_date, q.service_name, a.schedule_id,
         s.service_date, s.time_slot
    into v_service_id, v_queue_date, v_service_name, v_schedule_id,
         v_schedule_date, v_time_slot
    from public.queue_records q
    join public.appointments a on a.id = q.appointment_id
    join public.schedules s on s.id = a.schedule_id
   where q.id = p_queue_id and q.service_id is not null;
  if not found then
    raise exception using errcode = 'P0002', message = 'Service queue entry not found.';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'queueease-schedule|' || v_schedule_date::text || '|' || pg_catalog.btrim(v_time_slot), 0));
  perform private.lock_queue_day(v_queue_date, v_service_name);
  select s.* into v_schedule from public.schedules s where s.id = v_schedule_id for update;
  if not found or v_schedule.service_date is distinct from v_schedule_date
     or v_schedule.time_slot is distinct from v_time_slot then
    raise exception using errcode = '40001', message = 'The linked schedule changed; retry the queue action.';
  end if;
  select a.* into v_appointment from public.appointments a
   join public.queue_records q on q.appointment_id = a.id
   where q.id = p_queue_id and q.service_id = v_service_id for update of a;
  if not found then
    raise exception using errcode = '40001', message = 'The linked appointment changed; retry the queue action.';
  end if;
  select q.* into v_record from public.queue_records q
   where q.id = p_queue_id and q.service_id = v_service_id for update;
  if not found or v_record.service_date is distinct from v_schedule.service_date
     or v_record.service_name is distinct from v_service_name then
    raise exception using errcode = '40001', message = 'The queue entry changed; retry the queue action.';
  end if;
  if not coalesce(
       (v_record.status = 'Waiting' and p_status in ('Serving', 'Skipped', 'Cancelled'))
    or (v_record.status = 'Serving' and p_status in ('Completed', 'Skipped', 'Cancelled'))
    or (v_record.status = 'Skipped' and p_status = 'Waiting'), false) then
    raise exception using errcode = '23514', message = 'This service queue entry cannot make that status transition.';
  end if;
  if p_status in ('Waiting', 'Serving') and v_appointment.status <> 'Confirmed' then
    raise exception using errcode = '23514', message = 'Only confirmed appointments can be active in the queue.';
  end if;
  if p_status = 'Serving' and exists (
    select 1 from public.queue_records q where q.service_id = v_service_id
      and q.service_date = v_queue_date and q.status = 'Serving' and q.id <> p_queue_id
  ) then
    raise exception using errcode = '23514', message = 'Another patient is already being served for this service.';
  end if;
  update public.queue_records set status = p_status where id = p_queue_id;
  if p_status = 'Completed' then
    update public.appointments set status = 'Completed' where id = v_appointment.id;
  elsif p_status = 'Cancelled' then
    update public.appointments set status = 'Cancelled' where id = v_appointment.id;
  end if;
  if v_appointment.user_id is not null then
    perform private.write_notification(v_appointment.user_id, 'user', 'queue_updates',
      'Queue update', 'Queue number ' || v_record.queue_number || ' is now ' || pg_catalog.lower(p_status) || '.',
      'service-queue-status-' || p_queue_id::text || '-' || pg_catalog.lower(p_status));
  end if;
  perform private.write_activity(auth.uid(), 'administrator',
    case when v_record.status = 'Skipped' and p_status = 'Waiting'
      then 'service_queue_recalled' else 'service_queue_' || pg_catalog.lower(p_status) end,
    'queue_record', p_queue_id,
    pg_catalog.jsonb_build_object('service_id', v_service_id,
      'queue_number', v_record.queue_number));
end;
$function$;
alter function public.admin_set_service_queue_status(bigint, text) owner to postgres;
revoke all on function public.admin_set_service_queue_status(bigint, text) from public, anon, authenticated;
grant execute on function public.admin_set_service_queue_status(bigint, text) to authenticated;

-- Public queue display contains only the service label, queue numbers, counts,
-- and an authenticated caller's own position. It never returns names, purpose,
-- appointment IDs, contact details, or another patient's account data.
create function public.public_service_queue_snapshot(p_service_id bigint)
returns jsonb
language plpgsql stable security definer set search_path = ''
as $function$
declare
  v_today date := private.queueease_today();
  v_uid uuid := auth.uid();
  v_service_name text;
  v_serving text;
  v_waiting jsonb;
  v_mine record;
  v_your_queue jsonb := null;
begin
  select hs.service_name::text into v_service_name
    from public.hospital_services hs where hs.id = p_service_id and hs.is_active;
  if not found then
    raise exception using errcode = 'P0002', message = 'Queue service is unavailable.';
  end if;
  select q.queue_number::text into v_serving from public.queue_records q
   where q.service_id = p_service_id and q.service_date = v_today and q.status = 'Serving'
   limit 1;
  select coalesce(pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object('queue_number', ranked.queue_number)
      order by ranked.priority_verified desc nulls last,
        ranked.checked_in_at asc nulls last, ranked.queue_number_int), '[]'::jsonb)
    into v_waiting
    from public.queue_records ranked
   where ranked.service_id = p_service_id and ranked.service_date = v_today
     and ranked.status = 'Waiting';
  if v_uid is not null and private.is_queueease_active_user() then
    with ordered_waiting as (
      select q.id, q.queue_number, q.checked_in_at, q.priority_verified,
        q.queue_number_int,
        pg_catalog.row_number() over (order by q.priority_verified desc nulls last,
          q.checked_in_at asc nulls last, q.queue_number_int) as waiting_position
        from public.queue_records q
       where q.service_id = p_service_id and q.service_date = v_today
         and q.status = 'Waiting'
    )
    select q.id, q.queue_number, q.status, coalesce(w.waiting_position, 0) as waiting_position
      into v_mine
      from public.queue_records q
      join public.appointments a on a.id = q.appointment_id
      left join ordered_waiting w on w.id = q.id
     where q.service_id = p_service_id and q.service_date = v_today
       and q.status in ('Waiting', 'Serving') and a.user_id = v_uid
     order by q.checked_in_at desc nulls last limit 1;
    if found then
      v_your_queue := pg_catalog.jsonb_build_object(
        'queue_number', v_mine.queue_number, 'status', v_mine.status,
        'people_ahead', greatest(v_mine.waiting_position - 1, 0),
        'service_id', p_service_id, 'service_name', v_service_name);
    end if;
  end if;
  return pg_catalog.jsonb_build_object(
    'service_id', p_service_id, 'service_name', v_service_name,
    'currently_serving', v_serving, 'waiting', v_waiting,
    'waiting_count', pg_catalog.jsonb_array_length(v_waiting),
    'your_queue', v_your_queue, 'updated_at', pg_catalog.now());
end;
$function$;
alter function public.public_service_queue_snapshot(bigint) owner to postgres;
revoke all on function public.public_service_queue_snapshot(bigint) from public, anon, authenticated;
grant execute on function public.public_service_queue_snapshot(bigint) to anon, authenticated;

create function public.get_my_service_queue_snapshot()
returns jsonb
language plpgsql stable security definer set search_path = ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_service_id bigint;
begin
  if v_uid is null or not private.is_queueease_active_user() then
    raise exception using errcode = '42501', message = 'An active patient account is required.';
  end if;
  select q.service_id into v_service_id
    from public.queue_records q
    join public.appointments a on a.id = q.appointment_id
   where a.user_id = v_uid and q.service_id is not null
     and q.service_date = private.queueease_today()
     and q.status in ('Waiting', 'Serving')
   order by q.checked_in_at desc nulls last limit 1;
  if v_service_id is null then
    return null;
  end if;
  return public.public_service_queue_snapshot(v_service_id);
end;
$function$;
alter function public.get_my_service_queue_snapshot() owner to postgres;
revoke all on function public.get_my_service_queue_snapshot() from public, anon, authenticated;
grant execute on function public.get_my_service_queue_snapshot() to authenticated;

commit;

-- This file is an unapplied draft. Review live object state, lock ordering,
-- administrator role helpers, and function owner/grants before deployment.
