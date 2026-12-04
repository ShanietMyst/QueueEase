-- QueueEase Phase 1: patient booking calendar publication controls.
-- Additive local migration; do not assume this file or its prerequisites are
-- deployed. Apply only after a read-only hosted schema/history review.
--
-- Adds independent per-schedule publication and global monthly booking windows.
-- Existing schedules remain unpublished (the new column defaults to false).
-- No existing appointment, queue, schedule, or booking-period rows are updated.
-- Appointment and queue approval/check-in behavior is outside this migration.

begin;

do $$
begin
  if to_regclass('public.schedules') is null
     or to_regclass('public.appointments') is null then
    raise exception 'QueueEase Phase 1 requires public.schedules and public.appointments';
  end if;
  if to_regprocedure('public.get_available_slots(date)') is null then
    raise exception 'QueueEase Phase 1 requires public.get_available_slots(date); reconcile the Phase B migration first';
  end if;
  if to_regprocedure('public.book_appointment(date,text,text,text)') is null then
    raise exception 'QueueEase Phase 1 requires public.book_appointment(date,text,text,text)';
  end if;
  if to_regprocedure('public.admin_upsert_schedule(date,text,integer,boolean)') is null then
    raise exception 'QueueEase Phase 1 requires public.admin_upsert_schedule(date,text,integer,boolean)';
  end if;
  if to_regclass('public.booking_periods') is not null then
    raise exception 'public.booking_periods already exists; inspect its schema before continuing';
  end if;
  if exists (
    select 1 from pg_catalog.pg_attribute a
    where a.attrelid = 'public.schedules'::regclass
      and a.attname = 'is_published' and not a.attisdropped
  ) then
    raise exception 'public.schedules.is_published already exists; inspect its definition before continuing';
  end if;
end;
$$;

alter table public.schedules
  add column is_published boolean not null default false;

create table public.booking_periods (
  period_month date primary key,
  is_published boolean not null default false,
  is_open boolean not null default false,
  updated_at timestamptz not null default now(),
  constraint booking_period_month_start_check
    check (period_month = pg_catalog.date_trunc('month', period_month::timestamp)::date),
  constraint booking_period_open_requires_published_check
    check (not is_open or is_published)
);

alter table public.booking_periods enable row level security;
revoke all privileges on table public.booking_periods from public, anon, authenticated;
-- Schedules are now read directly only by administrators. Patients use the
-- filtered SECURITY DEFINER RPC below; anon has no schedule-table access.
drop policy if exists schedules_read_available_anon on public.schedules;
drop policy if exists schedules_read_available_authenticated on public.schedules;
drop policy if exists schedules_read_admin_only on public.schedules;
create policy schedules_read_admin_only on public.schedules
  for select to authenticated
  using ((select private.is_queueease_admin()));
revoke select on table public.schedules from public, anon;
grant select on table public.schedules to authenticated;

create function public.admin_list_booking_periods()
returns table (period_month date, is_published boolean, is_open boolean, updated_at timestamptz)
language plpgsql stable security definer set search_path = ''
as $function$
begin
  if auth.uid() is null or not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  return query
    select bp.period_month, bp.is_published, bp.is_open, bp.updated_at
      from public.booking_periods bp
     order by bp.period_month desc;
end;
$function$;
alter function public.admin_list_booking_periods() owner to postgres;
revoke all on function public.admin_list_booking_periods() from public, anon, authenticated;
grant execute on function public.admin_list_booking_periods() to authenticated;

create function public.admin_set_booking_period(
  p_period_month date,
  p_is_published boolean,
  p_is_open boolean
)
returns void
language plpgsql security definer set search_path = ''
as $function$
begin
  if auth.uid() is null or not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_period_month is null
     or p_period_month <> pg_catalog.date_trunc('month', p_period_month::timestamp)::date
     or p_is_published is null or p_is_open is null
     or (p_is_open and not p_is_published) then
    raise exception using errcode = '22023',
      message = 'Choose the first day of a month; an open booking period must be published.';
  end if;

  insert into public.booking_periods(period_month, is_published, is_open, updated_at)
  values (p_period_month, p_is_published, p_is_open, pg_catalog.now())
  on conflict (period_month) do update
    set is_published = excluded.is_published,
        is_open = excluded.is_open,
        updated_at = excluded.updated_at;

  perform private.write_activity(
    auth.uid(), 'administrator', 'booking_period_updated', 'booking_period', null::bigint,
    pg_catalog.jsonb_build_object('period_month', p_period_month,
      'is_published', p_is_published, 'is_open', p_is_open)
  );
end;
$function$;
alter function public.admin_set_booking_period(date, boolean, boolean) owner to postgres;
revoke all on function public.admin_set_booking_period(date, boolean, boolean)
  from public, anon, authenticated;
grant execute on function public.admin_set_booking_period(date, boolean, boolean)
  to authenticated;

create function public.admin_set_schedule_published(
  p_schedule_id bigint,
  p_is_published boolean
)
returns void
language plpgsql security definer set search_path = ''
as $function$
declare
  v_service_date date;
begin
  if auth.uid() is null or not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_schedule_id is null or p_is_published is null then
    raise exception using errcode = '22023', message = 'Choose a schedule and publication state.';
  end if;

  update public.schedules
     set is_published = p_is_published
   where id = p_schedule_id
   returning service_date into v_service_date;
  if not found then
    raise exception using errcode = 'P0002', message = 'Schedule not found.';
  end if;

  perform private.write_activity(
    auth.uid(), 'administrator',
    case when p_is_published then 'schedule_published' else 'schedule_unpublished' end,
    'schedule', p_schedule_id,
    pg_catalog.jsonb_build_object('service_date', v_service_date,
      'is_published', p_is_published)
  );
end;
$function$;
alter function public.admin_set_schedule_published(bigint, boolean) owner to postgres;
revoke all on function public.admin_set_schedule_published(bigint, boolean)
  from public, anon, authenticated;
grant execute on function public.admin_set_schedule_published(bigint, boolean)
  to authenticated;

-- Return only published schedules in a published and open global month.
-- Include disabled and full published schedules so the patient calendar can
-- render those dates red; unpublished/closed/out-of-period schedules stay out.
create or replace function public.get_available_slots(p_service_date date default null)
returns table (
  schedule_id bigint,
  service_date date,
  time_slot text,
  capacity integer,
  booked integer,
  remaining integer,
  is_available boolean
)
language plpgsql stable security definer set search_path = ''
as $function$
begin
  if auth.uid() is null or not private.is_queueease_active_user() then
    raise exception using errcode = '42501', message = 'An active QueueEase patient account is required.';
  end if;
  if p_service_date is not null and p_service_date < private.queueease_today() then
    raise exception using errcode = '22023', message = 'Choose a date that is today or later.';
  end if;

  return query
  select s.id, s.service_date, s.time_slot::text, s.capacity,
         pg_catalog.count(a.id)::integer,
         greatest(s.capacity - pg_catalog.count(a.id)::integer, 0),
         s.is_available
    from public.schedules s
    join public.booking_periods bp
      on bp.period_month = pg_catalog.date_trunc('month', s.service_date::timestamp)::date
    left join public.appointments a
      on a.schedule_id = s.id
     and a.status in ('Pending', 'Confirmed', 'Completed')
   where s.is_published
     and bp.is_published and bp.is_open
     and s.service_date >= private.queueease_today()
     and (p_service_date is null or s.service_date = p_service_date)
   group by s.id, s.service_date, s.time_slot, s.capacity, s.is_available
   order by s.service_date, s.time_slot;
end;
$function$;
alter function public.get_available_slots(date) owner to postgres;
revoke all on function public.get_available_slots(date) from public, anon, authenticated;
grant execute on function public.get_available_slots(date) to authenticated;

-- Lock order is booking-period row then schedule row. The period RPC updates
-- only the period row, so a concurrent close/unpublish waits for an in-flight
-- booking and later bookings observe the closed state. Schedule publication
-- and capacity are rechecked while the schedule row is locked.
create or replace function public.book_appointment(
  p_appointment_date date,
  p_time_slot text,
  p_purpose text,
  p_notes text default ''
)
returns bigint
language plpgsql security definer set search_path = ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_user public.users%rowtype;
  v_schedule public.schedules%rowtype;
  v_period public.booking_periods%rowtype;
  v_booked integer;
  v_id bigint;
  v_period_month date;
begin
  if v_uid is null or not private.is_queueease_active_user() then
    raise exception using errcode = '42501', message = 'An active QueueEase patient account is required.';
  end if;
  if p_purpose is null or pg_catalog.btrim(p_purpose) = ''
     or pg_catalog.char_length(pg_catalog.btrim(p_purpose)) > 160 then
    raise exception using errcode = '22023', message = 'Purpose is required and must be at most 160 characters.';
  end if;
  if coalesce(pg_catalog.char_length(p_notes), 0) > 1000 then
    raise exception using errcode = '22023', message = 'Notes must be at most 1000 characters.';
  end if;
  select u.* into v_user from public.users u
   where u.id = v_uid and u.role = 'user' and u.is_active;
  if not found then
    raise exception using errcode = '42501', message = 'Only active patient accounts may book appointments.';
  end if;
  if p_appointment_date is null or p_time_slot is null
     or pg_catalog.btrim(p_time_slot) = '' then
    raise exception using errcode = '22023', message = 'Choose a valid appointment date and time slot.';
  end if;
  if p_appointment_date < private.queueease_today() then
    raise exception using errcode = 'P0002', message = 'That appointment time is unavailable.';
  end if;

  v_period_month := pg_catalog.date_trunc('month', p_appointment_date::timestamp)::date;
  select bp.* into v_period
    from public.booking_periods bp
   where bp.period_month = v_period_month
     and bp.is_published and bp.is_open
   for update;
  if not found then
    raise exception using errcode = 'P0002', message = 'This booking period is not published and open.';
  end if;

  select s.* into v_schedule
    from public.schedules s
   where s.service_date = p_appointment_date
     and s.time_slot = pg_catalog.btrim(p_time_slot)
   for update;
  if not found or not v_schedule.is_published or not v_schedule.is_available then
    raise exception using errcode = 'P0002', message = 'That published appointment time is unavailable.';
  end if;

  select pg_catalog.count(*)::integer into v_booked
    from public.appointments a
   where a.schedule_id = v_schedule.id
     and a.status in ('Pending', 'Confirmed', 'Completed');
  if v_booked >= v_schedule.capacity then
    raise exception using errcode = '23514', message = 'That appointment time has reached capacity.';
  end if;

  insert into public.appointments
    (user_id, schedule_id, full_name, contact_number, email, purpose, notes,
     appointment_date, time_slot, details)
  values
    (v_uid, v_schedule.id, v_user.full_name, v_user.contact_number, v_user.email,
     pg_catalog.btrim(p_purpose), coalesce(pg_catalog.btrim(p_notes), ''),
     v_schedule.service_date, v_schedule.time_slot, pg_catalog.btrim(p_purpose))
  returning id into v_id;

  perform private.write_notification(
    v_uid, 'user', 'appointments', 'Appointment requested',
    'Your appointment request for ' || v_schedule.service_date::text || ' at ' || v_schedule.time_slot || ' is awaiting approval.',
    'appointment-requested-' || v_id::text
  );
  perform private.write_activity(v_uid, 'user', 'appointment_requested', 'appointment', v_id);
  return v_id;
end;
$function$;
alter function public.book_appointment(date, text, text, text) owner to postgres;
revoke all on function public.book_appointment(date, text, text, text) from public, anon, authenticated;
grant execute on function public.book_appointment(date, text, text, text) to authenticated;

-- Keep administrator capacity edits consistent with the approved capacity
-- statuses. New schedules use is_published's false default; updates preserve
-- their current publication state.
create or replace function public.admin_upsert_schedule(
  p_service_date date,
  p_time_slot text,
  p_capacity integer,
  p_is_available boolean default true
)
returns bigint
language plpgsql security definer set search_path = ''
as $function$
declare
  v_schedule public.schedules%rowtype;
  v_booked integer;
  v_id bigint;
  v_changed boolean := false;
  v_message text;
  v_user record;
begin
  if auth.uid() is null or not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_service_date is null or p_service_date < private.queueease_today()
     or p_time_slot is null or pg_catalog.btrim(p_time_slot) = ''
     or pg_catalog.char_length(pg_catalog.btrim(p_time_slot)) > 80
     or p_capacity is null or p_capacity < 1 or p_capacity > 500
     or p_is_available is null then
    raise exception using errcode = '22023', message = 'Provide a valid date, time slot, capacity, and availability.';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'queueease-schedule|' || p_service_date::text || '|' || pg_catalog.btrim(p_time_slot), 0));
  select s.* into v_schedule from public.schedules s
   where s.service_date = p_service_date and s.time_slot = pg_catalog.btrim(p_time_slot)
   for update;
  if found then
    select pg_catalog.count(*)::integer into v_booked from public.appointments a
     where a.schedule_id = v_schedule.id
       and a.status in ('Pending', 'Confirmed', 'Completed');
    if p_capacity < v_booked then
      raise exception using errcode = '23514', message = 'Capacity cannot be lower than appointments that consume capacity.';
    end if;
    v_changed := v_schedule.capacity <> p_capacity or v_schedule.is_available <> p_is_available;
    update public.schedules s
       set capacity = p_capacity, is_available = p_is_available
     where s.id = v_schedule.id returning s.id into v_id;
    if v_changed then
      v_message := case when p_is_available
        then 'The schedule for ' || p_service_date::text || ' at ' || pg_catalog.btrim(p_time_slot) || ' was updated.'
        else 'The schedule for ' || p_service_date::text || ' at ' || pg_catalog.btrim(p_time_slot) || ' is now unavailable. Contact the clinic about your appointment.'
      end;
      for v_user in
        select distinct a.user_id from public.appointments a
         where a.schedule_id = v_id and a.user_id is not null
           and a.status in ('Pending', 'Confirmed')
      loop
        perform private.write_notification(
          v_user.user_id, 'user', 'appointments', 'Schedule update', v_message,
          'schedule-update-' || v_id::text || '-' || p_capacity::text || '-' || p_is_available::text || '-' || v_user.user_id::text
        );
      end loop;
    end if;
  else
    insert into public.schedules (service_date, time_slot, capacity, is_available)
    values (p_service_date, pg_catalog.btrim(p_time_slot), p_capacity, p_is_available)
    returning id into v_id;
  end if;
  perform private.write_activity(auth.uid(), 'administrator', 'schedule_saved', 'schedule', v_id);
  return v_id;
end;
$function$;
alter function public.admin_upsert_schedule(date, text, integer, boolean) owner to postgres;
revoke all on function public.admin_upsert_schedule(date, text, integer, boolean)
  from public, anon, authenticated;
grant execute on function public.admin_upsert_schedule(date, text, integer, boolean)
  to authenticated;

commit;
