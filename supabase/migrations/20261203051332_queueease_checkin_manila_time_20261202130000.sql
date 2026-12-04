-- QueueEase check-in and hospital business-date correction.
-- Additive, local-only migration. Review hosted migration history and schema before
-- applying; this file has not been run against Supabase.
-- Depends on the initial QueueEase schema and the Phase 1 booking calendar migration.

begin;

-- Hospital business dates use Asia/Manila. Replacing this helper updates the date
-- boundary used by existing appointment and queue RPCs without changing records.
create or replace function private.queueease_today()
returns date
language sql
stable
set search_path = pg_catalog
as $function$
  select pg_catalog.timezone('Asia/Manila', pg_catalog.now())::date;
$function$;
revoke all on function private.queueease_today() from public, anon, authenticated;

-- Approval changes appointment status only. Queue admission is a separate action
-- performed after arrival through check_in_appointment().
create or replace function public.admin_decide_appointment(
  p_appointment_id bigint,
  p_status text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_appointment public.appointments%rowtype;
  v_schedule public.schedules%rowtype;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_appointment_id is null or p_status is null
     or p_status not in ('Confirmed', 'Rejected') then
    raise exception using errcode = '22023', message = 'Decision must be Confirmed or Rejected.';
  end if;

  select a.* into v_appointment
    from public.appointments a
   where a.id = p_appointment_id
   for update;
  if not found or v_appointment.status <> 'Pending' then
    raise exception using errcode = '23514', message = 'This request is no longer pending.';
  end if;
  select s.* into v_schedule
    from public.schedules s
   where s.id = v_appointment.schedule_id;
  if not found then
    raise exception using errcode = '23503', message = 'The appointment schedule could not be found.';
  end if;

  update public.appointments set status = p_status where id = p_appointment_id;
  perform private.write_notification(
    v_appointment.user_id, 'user', 'appointments', 'Appointment update',
    case when p_status = 'Confirmed'
      then 'Your appointment for ' || v_appointment.purpose || ' on '
        || v_schedule.service_date::text || ' at ' || v_schedule.time_slot
        || ' has been confirmed. Queue admission happens after you arrive and check in.'
      else 'Your appointment for ' || v_appointment.purpose || ' on '
        || v_schedule.service_date::text || ' at ' || v_schedule.time_slot
        || ' was not approved.'
    end,
    'appointment-' || p_appointment_id::text || '-' || lower(p_status)
  );
  perform private.write_activity(
    auth.uid(), 'administrator', 'appointment_' || lower(p_status),
    'appointment', p_appointment_id
  );
  return jsonb_build_object(
    'appointment_id', p_appointment_id,
    'status', p_status,
    'queue_id', null,
    'queue_number', null
  );
end;
$function$;
alter function public.admin_decide_appointment(bigint, text) owner to postgres;
revoke all on function public.admin_decide_appointment(bigint, text)
  from public, anon, authenticated;
grant execute on function public.admin_decide_appointment(bigint, text)
  to authenticated;

-- Current schema supports one administrator role and a single General queue.
-- This RPC is the authorized arrival/check-in path until a reviewed department
-- and staff assignment schema is approved.
create function public.check_in_appointment(p_appointment_id bigint)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_appointment public.appointments%rowtype;
  v_schedule public.schedules%rowtype;
  v_number integer;
  v_queue_id bigint;
  v_queue_text text;
begin
  if auth.uid() is null or not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required to check in a patient.';
  end if;
  if p_appointment_id is null then
    raise exception using errcode = '22023', message = 'Choose an appointment to check in.';
  end if;

  select a.* into v_appointment
    from public.appointments a
   where a.id = p_appointment_id
   for update;
  if not found then
    raise exception using errcode = 'P0002', message = 'Appointment not found.';
  end if;
  if v_appointment.status <> 'Confirmed' then
    raise exception using errcode = '23514', message = 'Only confirmed appointments can be checked in.';
  end if;
  select s.* into v_schedule
    from public.schedules s
   where s.id = v_appointment.schedule_id;
  if not found or v_schedule.service_date <> private.queueease_today() then
    raise exception using errcode = '23514', message = 'Check-in is available only on the appointment date.';
  end if;

  perform private.lock_queue_day(v_schedule.service_date, 'General');
  if exists (select 1 from public.queue_records q where q.appointment_id = p_appointment_id) then
    raise exception using errcode = '23514', message = 'This appointment has already been checked in.';
  end if;
  v_number := private.next_queue_number(v_schedule.service_date, 'General');
  v_queue_text := 'Q-' || pg_catalog.lpad(v_number::text, 3, '0');
  insert into public.queue_records
    (appointment_id, queue_number, queue_number_int, service_date,
     service_name, queue_date, status)
  values
    (p_appointment_id, v_queue_text, v_number, v_schedule.service_date,
     'General', v_schedule.service_date, 'Waiting')
  returning id into v_queue_id;

  perform private.write_notification(
    v_appointment.user_id, 'user', 'queue_updates', 'You are checked in',
    'Your queue number is ' || v_queue_text || '. Please wait for your number to be called.',
    'queue-checked-in-' || v_queue_id::text
  );
  perform private.write_activity(
    auth.uid(), 'administrator', 'appointment_checked_in',
    'queue_record', v_queue_id,
    pg_catalog.jsonb_build_object('appointment_id', p_appointment_id,
      'service_name', 'General', 'queue_number', v_queue_text)
  );
  return pg_catalog.jsonb_build_object(
    'queue_id', v_queue_id,
    'queue_number', v_queue_text,
    'service_name', 'General',
    'status', 'Waiting'
  );
end;
$function$;
alter function public.check_in_appointment(bigint) owner to postgres;
revoke all on function public.check_in_appointment(bigint)
  from public, anon, authenticated;
grant execute on function public.check_in_appointment(bigint)
  to authenticated;

commit;
