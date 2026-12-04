-- QueueEase Phase 0.6.3 — Capacity Consistency and Queue Locking
-- LOCAL REVIEW DRAFT ONLY. NOT APPLIED.
--
-- Preconditions:
--   * Apply/reconcile Phase 0.6.2 first. In particular, private.queueease_today()
--     must use Asia/Manila, and admin_decide_appointment() must not create a
--     queue entry during approval.
--   * Verify live function signatures, owners, grants, constraints, status
--     values, and advisory-lock implementations using the preflight queries
--     documented in the review accompanying this draft.
--   * The replacement below coordinates the local Auth user-deletion trigger
--     with schedule/queue locks. A BEFORE DELETE trigger necessarily starts
--     after the users row has been locked; see its comment for the remaining
--     deadlock/retry limitation and possible external orchestration.
--   * Confirm there are no live callers of private.next_queue_number() other
--     than the legacy approval function being replaced below.
--
-- This draft replaces functions only. It does not update historical rows,
-- queue numbers, appointment IDs, or queue assignments. It introduces no
-- service-catalog, reference, priority, check-in, or counter structures.

begin;

-- Read-only deployment preflight guards. They deliberately fail rather than
-- normalize or rewrite legacy schedule values. A live result is not available
-- from this local draft review; inspect/fix data only through a separately
-- approved process if either condition is reported.
do $phase_0_6_3_schedule_slot_preflight$
begin
  if exists (
    select 1 from public.schedules s
     where s.time_slot is distinct from pg_catalog.btrim(s.time_slot)
  ) then
    raise exception 'Phase 0.6.3 preflight failed: schedules contains whitespace-padded time_slot values.';
  end if;

  if exists (
    select 1
      from public.schedules s
     group by s.service_date, pg_catalog.btrim(s.time_slot)
    having pg_catalog.count(*) > 1
  ) then
    raise exception 'Phase 0.6.3 preflight failed: duplicate normalized (service_date, btrim(time_slot)) pairs exist.';
  end if;
end;
$phase_0_6_3_schedule_slot_preflight$;

-- Lock protocol used by writers in this draft:
--   1. schedule-slot transaction advisory lock, key
--      hashtextextended('queueease-schedule|' || date || '|' || trimmed slot, 0)
--   2. General queue-day transaction advisory lock, when a queue row is touched
--   3. schedule row
--   4. appointment row
--   5. queue row
-- The legacy date/time-only schedule RPC is deliberately NULL-service scoped.
-- Schedule upsert uses steps 1 and 3. Booking/approval use 1 and 3, then the
-- appointment insert/update. Cancellation and queue-status writers use all
-- five. No function in this draft locks an appointment before its schedule.

create or replace function public.book_appointment(
  p_appointment_date date,
  p_time_slot text,
  p_purpose text,
  p_notes text default ''
)
returns bigint
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_user public.users%rowtype;
  v_schedule public.schedules%rowtype;
  v_count bigint;
  v_id bigint;
begin
  if v_uid is null or not private.is_queueease_active_user() then
    raise exception using errcode = '42501', message = 'An active QueueEase user account is required.';
  end if;
  if p_purpose is null or pg_catalog.btrim(p_purpose) = '' or pg_catalog.char_length(pg_catalog.btrim(p_purpose)) > 160 then
    raise exception using errcode = '22023', message = 'Purpose is required and must be at most 160 characters.';
  end if;
  if coalesce(pg_catalog.char_length(p_notes), 0) > 1000 then
    raise exception using errcode = '22023', message = 'Notes must be at most 1000 characters.';
  end if;

  select u.* into v_user from public.users u
   where u.id = v_uid and u.role = 'user' and u.is_active;
  if not found then
    raise exception using errcode = '42501', message = 'Only active user accounts may book appointments.';
  end if;
  if p_appointment_date is null or p_time_slot is null or pg_catalog.btrim(p_time_slot) = '' then
    raise exception using errcode = '22023', message = 'Choose a valid appointment date and time slot.';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'queueease-schedule|' || p_appointment_date::text || '|' || pg_catalog.btrim(p_time_slot), 0));
  select s.* into v_schedule from public.schedules s
   where s.service_date = p_appointment_date and s.time_slot = pg_catalog.btrim(p_time_slot)
   for update;
  if not found or not v_schedule.is_available
     or v_schedule.service_date < private.queueease_today() then
    raise exception using errcode = 'P0002', message = 'That appointment time is unavailable.';
  end if;

  select pg_catalog.count(*) into v_count from public.appointments a
   where a.schedule_id = v_schedule.id
     and a.status in ('Pending', 'Confirmed', 'Completed');
  if v_count >= v_schedule.capacity then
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
    'appointment-requested-' || v_id::text);
  perform private.write_activity(v_uid, 'user', 'appointment_requested', 'appointment', v_id);
  return v_id;
end;
$function$;

create or replace function public.cancel_appointment(p_appointment_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_schedule_id bigint;
  v_schedule_date date;
  v_time_slot text;
  v_queue_date date;
  v_schedule public.schedules%rowtype;
  v_appointment public.appointments%rowtype;
  v_actual_queue_date date;
  v_queue_service_name text;
  v_actual_queue_service_name text;
begin
  if v_uid is null or not private.is_queueease_active_user() then
    raise exception using errcode = '42501', message = 'An active QueueEase user account is required.';
  end if;

  -- Unlocked key lookup only; all mutable rows are re-read after locks.
  select a.schedule_id, s.service_date, s.time_slot,
         coalesce(q.service_date, s.service_date), coalesce(q.service_name, 'General')
    into v_schedule_id, v_schedule_date, v_time_slot, v_queue_date, v_queue_service_name
    from public.appointments a join public.schedules s on s.id = a.schedule_id
    left join public.queue_records q on q.appointment_id = a.id
   where a.id = p_appointment_id and a.user_id = v_uid;
  if not found then
    raise exception using errcode = 'P0002', message = 'Appointment not found.';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'queueease-schedule|' || v_schedule_date::text || '|' || pg_catalog.btrim(v_time_slot), 0));
  perform private.lock_queue_day(v_queue_date, v_queue_service_name);

  select s.* into v_schedule from public.schedules s where s.id = v_schedule_id for update;
  if not found or v_schedule.service_date is distinct from v_schedule_date
     or v_schedule.time_slot is distinct from v_time_slot then
    raise exception using errcode = '40001', message = 'The appointment schedule changed; retry cancellation.';
  end if;
  select a.* into v_appointment from public.appointments a
   where a.id = p_appointment_id and a.user_id = v_uid for update;
  if not found or v_appointment.schedule_id is distinct from v_schedule_id then
    raise exception using errcode = 'P0002', message = 'Appointment not found.';
  end if;
  select q.service_date, q.service_name
    into v_actual_queue_date, v_actual_queue_service_name
    from public.queue_records q
   where q.appointment_id = p_appointment_id for update;
  if found then
    if v_actual_queue_date is distinct from v_queue_date
       or v_actual_queue_service_name is distinct from v_queue_service_name then
      raise exception using errcode = '40001', message = 'The queue date or service changed; retry cancellation.';
    end if;
    raise exception using
      errcode = '23514',
      message = 'A queue record exists for this appointment. Checked-in appointments cannot be cancelled through the patient interface.';
  end if;
  if v_appointment.status not in ('Pending', 'Confirmed') then
    raise exception using errcode = '23514', message = 'This appointment can no longer be cancelled.';
  end if;

  update public.appointments set status = 'Cancelled' where id = p_appointment_id;
  update public.queue_records set status = 'Cancelled'
   where appointment_id = p_appointment_id and status = 'Waiting';
  perform private.write_notification(
    v_uid, 'user', 'appointments', 'Appointment cancelled',
    'Your appointment for ' || v_schedule.service_date::text || ' has been cancelled.',
    'appointment-cancelled-' || p_appointment_id::text);
  perform private.write_activity(v_uid, 'user', 'appointment_cancelled', 'appointment', p_appointment_id);
end;
$function$;

-- Retains the safe Phase 0.6.2 semantics and response keys while aligning its
-- lock protocol. Approval reserves the already-counted Pending appointment;
-- it never creates a queue row or allocates a queue number.
create or replace function public.admin_decide_appointment(p_appointment_id bigint, p_status text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor_id uuid := auth.uid();
  v_schedule_id bigint;
  v_schedule_date date;
  v_time_slot text;
  v_schedule public.schedules%rowtype;
  v_appointment public.appointments%rowtype;
  v_capacity_count bigint;
begin
  if v_actor_id is null or not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_appointment_id is null or p_status is null or p_status not in ('Confirmed', 'Rejected') then
    raise exception using errcode = '22023', message = 'Choose an appointment and a Confirmed or Rejected decision.';
  end if;

  select a.schedule_id, s.service_date, s.time_slot
    into v_schedule_id, v_schedule_date, v_time_slot
    from public.appointments a join public.schedules s on s.id = a.schedule_id
   where a.id = p_appointment_id;
  if not found then
    raise exception using errcode = 'P0002', message = 'Appointment not found.';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'queueease-schedule|' || v_schedule_date::text || '|' || pg_catalog.btrim(v_time_slot), 0));
  select s.* into v_schedule from public.schedules s where s.id = v_schedule_id for update;
  if not found or v_schedule.service_date is distinct from v_schedule_date
     or v_schedule.time_slot is distinct from v_time_slot then
    raise exception using errcode = '40001', message = 'The appointment schedule changed; retry the decision.';
  end if;
  select a.* into v_appointment from public.appointments a where a.id = p_appointment_id for update;
  if not found or v_appointment.schedule_id is distinct from v_schedule_id then
    raise exception using errcode = '40001', message = 'The appointment changed; retry the decision.';
  end if;
  if v_appointment.status = p_status then
    return pg_catalog.jsonb_build_object('appointment_id', p_appointment_id, 'status', p_status,
      'queue_id', null::bigint, 'queue_number', null::text);
  end if;
  if v_appointment.status <> 'Pending' then
    raise exception using errcode = '23514', message = 'Only a Pending appointment can be approved or rejected.';
  end if;

  if p_status = 'Confirmed' then
    if not v_schedule.is_available or v_schedule.service_date < private.queueease_today() then
      raise exception using errcode = '23514', message = 'This schedule is unavailable for approval.';
    end if;
    select pg_catalog.count(*) into v_capacity_count from public.appointments a
     where a.schedule_id = v_schedule.id and a.status in ('Pending', 'Confirmed', 'Completed');
    if v_capacity_count > v_schedule.capacity then
      raise exception using errcode = '23514', message = 'Schedule capacity is below its capacity-consuming appointments.';
    end if;
  end if;

  update public.appointments set status = p_status where id = p_appointment_id;
  if v_appointment.user_id is not null then
    perform private.write_notification(
      v_appointment.user_id, 'user', 'appointments', 'Appointment update',
      case when p_status = 'Confirmed'
        then 'Your appointment for ' || v_appointment.purpose || ' on ' || v_schedule.service_date::text || ' at ' || v_schedule.time_slot || ' has been confirmed.'
        else 'Your appointment for ' || v_appointment.purpose || ' on ' || v_schedule.service_date::text || ' at ' || v_schedule.time_slot || ' was not approved.' end,
      'appointment-' || p_appointment_id::text || '-' || pg_catalog.lower(p_status));
  end if;
  perform private.write_activity(v_actor_id, 'administrator', 'appointment_' || pg_catalog.lower(p_status),
    'appointment', p_appointment_id, null::jsonb);
  return pg_catalog.jsonb_build_object('appointment_id', p_appointment_id, 'status', p_status,
    'queue_id', null::bigint, 'queue_number', null::text);
end;
$function$;

create or replace function public.admin_upsert_schedule(
  p_service_date date,
  p_time_slot text,
  p_capacity integer,
  p_is_available boolean default true
)
returns bigint
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_schedule public.schedules%rowtype;
  v_booked bigint;
  v_id bigint;
  v_changed boolean := false;
  v_message text;
  v_user record;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_service_date is null or p_service_date < private.queueease_today()
     or p_time_slot is null or pg_catalog.btrim(p_time_slot) = ''
     or pg_catalog.char_length(pg_catalog.btrim(p_time_slot)) > 80
     or p_capacity is null or p_capacity < 1 or p_capacity > 500 or p_is_available is null then
    raise exception using errcode = '22023', message = 'Provide a future/today date, valid time slot, capacity 1-500, and availability.';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'queueease-schedule|' || p_service_date::text || '|' || pg_catalog.btrim(p_time_slot), 0));
  select s.* into v_schedule from public.schedules s
   where s.service_id is null and s.service_date = p_service_date
     and s.time_slot = pg_catalog.btrim(p_time_slot) for update;
  if found then
    select pg_catalog.count(*) into v_booked from public.appointments a
     where a.schedule_id = v_schedule.id and a.status in ('Pending', 'Confirmed', 'Completed');
    if p_capacity < v_booked then
      raise exception using errcode = '23514', message = 'Capacity cannot be lower than capacity-consuming appointments.';
    end if;
    v_changed := v_schedule.capacity <> p_capacity or v_schedule.is_available <> p_is_available;
    update public.schedules set capacity = p_capacity, is_available = p_is_available
     where id = v_schedule.id and service_id is null returning id into v_id;
    if v_changed then
      v_message := case when p_is_available
        then 'The schedule for ' || p_service_date::text || ' at ' || pg_catalog.btrim(p_time_slot) || ' was updated.'
        else 'The schedule for ' || p_service_date::text || ' at ' || pg_catalog.btrim(p_time_slot) || ' is now unavailable. Contact the clinic about your appointment.' end;
      for v_user in
        select distinct a.user_id from public.appointments a
         where a.schedule_id = v_id and a.user_id is not null
           and a.status in ('Pending', 'Confirmed')
      loop
        perform private.write_notification(v_user.user_id, 'user', 'appointments', 'Schedule update', v_message,
          'schedule-update-' || v_id::text || '-' || p_capacity::text || '-' || p_is_available::text || '-' || v_user.user_id::text);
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

create or replace function public.admin_set_queue_status(p_queue_id bigint, p_status text)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_schedule_id bigint;
  v_schedule_date date;
  v_time_slot text;
  v_queue_date date;
  v_queue_service_name text;
  v_schedule public.schedules%rowtype;
  v_appointment public.appointments%rowtype;
  v_record public.queue_records%rowtype;
  v_user_id uuid;
  v_next record;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_status is null or p_status not in ('Waiting', 'Serving', 'Completed', 'Skipped', 'Cancelled') then
    raise exception using errcode = '22023', message = 'Unsupported queue status.';
  end if;

  -- Resolve lock keys without taking row locks. Revalidate after the complete
  -- lock chain to detect any relationship change or inconsistent legacy row.
  select a.schedule_id, s.service_date, s.time_slot, q.service_date, q.service_name
    into v_schedule_id, v_schedule_date, v_time_slot, v_queue_date, v_queue_service_name
    from public.queue_records q join public.appointments a on a.id = q.appointment_id
    join public.schedules s on s.id = a.schedule_id
   where q.id = p_queue_id and q.service_id is null;
  if not found then
    raise exception using errcode = 'P0002', message = 'Queue record or linked schedule not found.';
  end if;
  if v_queue_service_name <> 'General' then
    raise exception using errcode = '22023', message = 'This legacy queue operation only supports General queue records.';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'queueease-schedule|' || v_schedule_date::text || '|' || pg_catalog.btrim(v_time_slot), 0));
  perform private.lock_queue_day(v_queue_date, 'General');

  select s.* into v_schedule from public.schedules s where s.id = v_schedule_id for update;
  if not found or v_schedule.service_date is distinct from v_schedule_date
     or v_schedule.time_slot is distinct from v_time_slot then
    raise exception using errcode = '40001', message = 'The schedule changed; retry the queue operation.';
  end if;
  select a.* into v_appointment from public.appointments a
   where a.id = (select q.appointment_id from public.queue_records q where q.id = p_queue_id);
  if not found or v_appointment.schedule_id is distinct from v_schedule_id then
    raise exception using errcode = '40001', message = 'The queue appointment changed; retry the operation.';
  end if;
  select a.* into v_appointment from public.appointments a where a.id = v_appointment.id for update;
  select q.* into v_record from public.queue_records q where q.id = p_queue_id for update;
  if not found or v_record.appointment_id is distinct from v_appointment.id
     or v_record.service_date is distinct from v_schedule.service_date
     or v_record.service_name <> 'General' or v_record.service_id is not null then
    raise exception using errcode = '40001', message = 'The queue record changed or is not a legacy General queue; retry.';
  end if;
  if not coalesce(
       (v_record.status = 'Waiting' and p_status in ('Serving', 'Skipped', 'Cancelled'))
    or (v_record.status = 'Serving' and p_status in ('Completed', 'Skipped', 'Cancelled'))
    or (v_record.status = 'Skipped' and p_status = 'Waiting'),
    false
  ) then
    raise exception using errcode = '23514', message = 'This queue record cannot make that status transition.';
  end if;
  if p_status in ('Waiting', 'Serving')
     and v_appointment.status is distinct from 'Confirmed' then
    raise exception using errcode = '23514', message = 'Only a Confirmed appointment can enter the active queue.';
  end if;
  if p_status = 'Serving' and exists (
    select 1 from public.queue_records q where q.service_date = v_record.service_date
     and q.service_id is null and q.service_name = 'General'
     and q.status = 'Serving' and q.id <> v_record.id
  ) then
    raise exception using errcode = '23514', message = 'Complete or skip the current number before calling another.';
  end if;
  if p_status = 'Completed' and v_appointment.status not in ('Confirmed', 'Completed') then
    raise exception using errcode = '23514', message = 'Only a Confirmed or already Completed appointment can be completed from the queue.';
  end if;
  if p_status = 'Cancelled' and v_appointment.status <> 'Confirmed' then
    raise exception using errcode = '23514', message = 'Only a Confirmed appointment can be cancelled from the queue.';
  end if;

  update public.queue_records set status = p_status where id = p_queue_id;
  if p_status = 'Completed' then
    update public.appointments set status = 'Completed' where id = v_appointment.id;
  elsif p_status = 'Cancelled' then
    update public.appointments set status = 'Cancelled' where id = v_appointment.id;
  end if;
  v_user_id := v_appointment.user_id;
  if v_user_id is not null then
    perform private.write_notification(v_user_id, 'user', 'queue_updates', 'Queue status update',
      case when p_status = 'Completed'
        then 'Your queue number ' || v_record.queue_number || ' has been completed.'
        when p_status = 'Skipped'
        then 'Your queue number ' || v_record.queue_number || ' was skipped. Please ask staff for assistance.'
        else 'Your queue number ' || v_record.queue_number || ' is now ' || pg_catalog.lower(p_status) || '.' end,
      'queue-status-' || p_queue_id::text || '-' || pg_catalog.lower(p_status));
  end if;
  if p_status = 'Serving' then
    select q.id, q.queue_number into v_next from public.queue_records q
     where q.service_date = v_record.service_date and q.service_id is null
       and q.service_name = 'General' and q.status = 'Waiting'
     order by q.queue_number_int limit 1;
    if found then
      select a.user_id into v_user_id from public.appointments a
       join public.queue_records q on q.appointment_id = a.id where q.id = v_next.id;
      if v_user_id is not null then
        perform private.write_notification(v_user_id, 'user', 'queue_updates', 'Your turn is coming soon',
          'The clinic is serving ' || v_record.queue_number || '. Your queue number ' || v_next.queue_number || ' is next; please be ready.',
          'queue-approaching-after-' || p_queue_id::text || '-for-' || v_next.id::text);
      end if;
    end if;
  end if;
  perform private.write_activity(auth.uid(), 'administrator', 'queue_' || pg_catalog.lower(p_status), 'queue_record', p_queue_id);
end;
$function$;

-- Wrapper behavior/signature and grants remain unchanged; the delegated
-- operation now obtains schedule then queue locks and performs revalidation.

create or replace function public.admin_advance_queue()
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_today date := private.queueease_today();
  v_expected_current_id bigint;
  v_expected_current_appointment_id bigint;
  v_expected_current_schedule_id bigint;
  v_expected_current_queue_date date;
  v_expected_current_schedule_date date;
  v_expected_current_time_slot text;
  v_expected_next_id bigint;
  v_expected_next_appointment_id bigint;
  v_expected_next_schedule_id bigint;
  v_expected_next_queue_date date;
  v_expected_next_schedule_date date;
  v_expected_next_time_slot text;
  v_key record;
  v_current public.queue_records%rowtype;
  v_next public.queue_records%rowtype;
  v_locked_schedule public.schedules%rowtype;
  v_appointment public.appointments%rowtype;
  v_next_appointment public.appointments%rowtype;
  v_locked_appointment public.appointments%rowtype;
  v_following_id bigint;
  v_following_number text;
  v_user_id uuid;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;

  -- Read the current and next queue keys without row locks. Any change while
  -- locks are being acquired causes a serialization-style retry below.
  select q.id, q.appointment_id, q.service_date
    into v_expected_current_id, v_expected_current_appointment_id, v_expected_current_queue_date
    from public.queue_records q
   where q.service_date = v_today and q.service_id is null
     and q.service_name = 'General' and q.status = 'Serving'
   order by q.queue_number_int limit 1;

  if found then
    select a.schedule_id, s.service_date, s.time_slot
      into v_expected_current_schedule_id, v_expected_current_schedule_date, v_expected_current_time_slot
      from public.appointments a join public.schedules s on s.id = a.schedule_id
     where a.id = v_expected_current_appointment_id;
    if not found then
      raise exception using errcode = '23503', message = 'The current General queue has no linked appointment schedule.';
    end if;
    if v_expected_current_schedule_date is distinct from v_today
       or v_expected_current_queue_date is distinct from v_expected_current_schedule_date then
      raise exception using errcode = '23514', message = 'The current General queue date does not match its schedule date; reconcile this record before advancing.';
    end if;
  end if;

  select q.id, q.appointment_id, q.service_date
    into v_expected_next_id, v_expected_next_appointment_id, v_expected_next_queue_date
    from public.queue_records q
   where q.service_date = v_today and q.service_id is null
     and q.service_name = 'General' and q.status = 'Waiting'
   order by q.queue_number_int limit 1;
  if found then
    select a.schedule_id, s.service_date, s.time_slot
      into v_expected_next_schedule_id, v_expected_next_schedule_date, v_expected_next_time_slot
      from public.appointments a join public.schedules s on s.id = a.schedule_id
     where a.id = v_expected_next_appointment_id;
    if not found then
      raise exception using errcode = '23503', message = 'The next General queue has no linked appointment schedule.';
    end if;
    if v_expected_next_schedule_date is distinct from v_today
       or v_expected_next_queue_date is distinct from v_expected_next_schedule_date then
      raise exception using errcode = '23514', message = 'The next General queue date does not match its schedule date; reconcile this record before advancing.';
    end if;
  end if;

  -- Take every needed normalized schedule-slot lock before the queue-day lock.
  -- Sorting and lock construction use exactly the same normalized key.
  for v_key in
    select k.service_date, k.normalized_time_slot
      from (values
        (v_expected_current_schedule_date, pg_catalog.btrim(v_expected_current_time_slot)),
        (v_expected_next_schedule_date, pg_catalog.btrim(v_expected_next_time_slot))
      ) as k(service_date, normalized_time_slot)
     where k.service_date is not null
     group by k.service_date, k.normalized_time_slot
     order by k.service_date, k.normalized_time_slot
  loop
    perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
      'queueease-schedule|' || v_key.service_date::text || '|' || v_key.normalized_time_slot, 0));
  end loop;
  perform private.lock_queue_day(v_today, 'General');

  -- Lock all involved schedule rows, then appointment rows, then queue rows;
  -- each row class is acquired by stable ID to keep the global order uniform.
  for v_key in
    select ids.schedule_id
      from (values (v_expected_current_schedule_id), (v_expected_next_schedule_id)) as ids(schedule_id)
     where ids.schedule_id is not null
     group by ids.schedule_id
     order by ids.schedule_id
  loop
    select s.* into v_locked_schedule from public.schedules s
     where s.id = v_key.schedule_id for update;
    if not found then
      raise exception using errcode = '40001', message = 'A queue schedule disappeared; retry queue advancement.';
    end if;
    if v_key.schedule_id = v_expected_current_schedule_id
       and (v_locked_schedule.service_date is distinct from v_expected_current_schedule_date
         or v_locked_schedule.time_slot is distinct from v_expected_current_time_slot) then
      raise exception using errcode = '40001', message = 'The current queue schedule changed; retry queue advancement.';
    end if;
    if v_key.schedule_id = v_expected_next_schedule_id
       and (v_locked_schedule.service_date is distinct from v_expected_next_schedule_date
         or v_locked_schedule.time_slot is distinct from v_expected_next_time_slot) then
      raise exception using errcode = '40001', message = 'The next queue schedule changed; retry queue advancement.';
    end if;
  end loop;

  for v_key in
    select ids.appointment_id
      from (values (v_expected_current_appointment_id), (v_expected_next_appointment_id)) as ids(appointment_id)
     where ids.appointment_id is not null
     group by ids.appointment_id
     order by ids.appointment_id
  loop
    select a.* into v_locked_appointment from public.appointments a
     where a.id = v_key.appointment_id for update;
    if not found then
      raise exception using errcode = '40001', message = 'A queue appointment disappeared; retry queue advancement.';
    end if;
    if v_key.appointment_id = v_expected_current_appointment_id
       and v_locked_appointment.schedule_id is distinct from v_expected_current_schedule_id then
      raise exception using errcode = '40001', message = 'The current queue appointment changed; retry queue advancement.';
    end if;
    if v_key.appointment_id = v_expected_next_appointment_id
       and v_locked_appointment.schedule_id is distinct from v_expected_next_schedule_id then
      raise exception using errcode = '40001', message = 'The next queue appointment changed; retry queue advancement.';
    end if;
  end loop;

  for v_key in
    select ids.queue_id
      from (values (v_expected_current_id), (v_expected_next_id)) as ids(queue_id)
     where ids.queue_id is not null
     group by ids.queue_id
     order by ids.queue_id
  loop
    perform 1 from public.queue_records q where q.id = v_key.queue_id for update;
    if not found then
      raise exception using errcode = '40001', message = 'A queue record disappeared; retry queue advancement.';
    end if;
  end loop;

  -- Revalidate both queue selections after all locks. If a different row became
  -- current/next while waiting, abort so a retry can lock its schedule first.
  select q.* into v_current from public.queue_records q
   where q.service_date = v_today and q.service_id is null
     and q.service_name = 'General' and q.status = 'Serving'
   order by q.queue_number_int limit 1;
  if v_expected_current_id is null then
    if found then
      raise exception using errcode = '40001', message = 'A queue started concurrently; retry queue advancement.';
    end if;
  elsif not found or v_current.id is distinct from v_expected_current_id
     or v_current.appointment_id is distinct from v_expected_current_appointment_id
     or v_current.service_date is distinct from v_expected_current_queue_date
     or v_current.service_name <> 'General' or v_current.service_id is not null then
    raise exception using errcode = '40001', message = 'The current queue changed; retry queue advancement.';
  end if;

  select q.* into v_next from public.queue_records q
   where q.service_date = v_today and q.service_id is null
     and q.service_name = 'General' and q.status = 'Waiting'
   order by q.queue_number_int limit 1;
  if v_expected_next_id is null then
    if found then
      raise exception using errcode = '40001', message = 'A waiting queue appeared concurrently; retry queue advancement.';
    end if;
  elsif not found or v_next.id is distinct from v_expected_next_id
     or v_next.appointment_id is distinct from v_expected_next_appointment_id
     or v_next.service_date is distinct from v_expected_next_queue_date
     or v_next.service_name <> 'General' or v_next.service_id is not null then
    raise exception using errcode = '40001', message = 'The next queue changed; retry queue advancement.';
  end if;

  if v_expected_current_id is not null then
    select a.* into v_appointment from public.appointments a
     where a.id = v_expected_current_appointment_id;
    if not found or v_appointment.schedule_id is distinct from v_expected_current_schedule_id
       or v_appointment.status not in ('Confirmed', 'Completed') then
      raise exception using errcode = '23514', message = 'The serving queue appointment is not in a compatible status.';
    end if;
    v_user_id := v_appointment.user_id;
    update public.queue_records set status = 'Completed' where id = v_current.id;
    update public.appointments set status = 'Completed' where id = v_appointment.id;
    if v_user_id is not null then
      perform private.write_notification(v_user_id, 'user', 'queue_updates', 'Queue visit completed',
        'Your queue number ' || v_current.queue_number || ' has been completed.',
        'queue-status-' || v_current.id::text || '-completed');
    end if;
    perform private.write_activity(auth.uid(), 'administrator', 'queue_completed', 'queue_record', v_current.id);
  end if;

  if v_expected_next_id is null then
    return null;
  end if;
  select a.* into v_next_appointment from public.appointments a
   where a.id = v_expected_next_appointment_id;
  if not found or v_next_appointment.schedule_id is distinct from v_expected_next_schedule_id
     or v_next_appointment.status is distinct from 'Confirmed' then
    raise exception using errcode = '23514', message = 'Only a Confirmed appointment can be promoted to Serving.';
  end if;
  update public.queue_records set status = 'Serving' where id = v_next.id;
  v_user_id := v_next_appointment.user_id;
  if v_user_id is not null then
    perform private.write_notification(v_user_id, 'user', 'queue_updates', 'Your turn is now',
      'Your queue number ' || v_next.queue_number || ' is now being served.',
      'queue-serving-' || v_next.id::text);
  end if;
  select q.id, q.queue_number into v_following_id, v_following_number from public.queue_records q
   where q.service_date = v_today and q.service_id is null
     and q.service_name = 'General' and q.status = 'Waiting'
   order by q.queue_number_int limit 1;
  if found then
    select a.user_id into v_user_id from public.appointments a
      join public.queue_records q on q.appointment_id = a.id where q.id = v_following_id;
    if v_user_id is not null then
      perform private.write_notification(v_user_id, 'user', 'queue_updates', 'Your turn is coming soon',
        'The clinic is serving ' || v_next.queue_number || '. Your queue number ' || v_following_number || ' is next; please be ready.',
        'queue-approaching-after-' || v_next.id::text || '-for-' || v_following_id::text);
    end if;
  end if;
  perform private.write_activity(auth.uid(), 'administrator', 'queue_called', 'queue_record', v_next.id);
  return v_next.queue_number;
end;
$function$;

create or replace function public.get_available_slots(p_service_date date default null)
returns table (
  schedule_id bigint, service_date date, time_slot text, capacity integer,
  booked integer, remaining integer, is_available boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $function$
begin
  if auth.uid() is null or not private.is_queueease_active_user() then
    raise exception using errcode = '42501', message = 'An active QueueEase user account is required.';
  end if;
  if p_service_date is not null and p_service_date < private.queueease_today() then
    raise exception using errcode = '22023', message = 'Choose a date that is today or later in the QueueEase timezone.';
  end if;
  return query
  select s.id, s.service_date, s.time_slot::text, s.capacity,
    pg_catalog.count(a.id)::integer,
    greatest(s.capacity - pg_catalog.count(a.id)::integer, 0), s.is_available
  from public.schedules s
  left join public.appointments a on a.schedule_id = s.id
    and a.status in ('Pending', 'Confirmed', 'Completed')
  where s.is_available and s.service_date >= private.queueease_today()
    and (p_service_date is null or s.service_date = p_service_date)
  group by s.id, s.service_date, s.time_slot, s.capacity, s.is_available
  order by s.service_date, s.time_slot;
end;
$function$;

create or replace function public.admin_dashboard_summary()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  v_today date := private.queueease_today();
  v_stats jsonb;
  v_capacity jsonb;
  v_analytics jsonb;
  v_attention jsonb;
  v_reports jsonb;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  select pg_catalog.jsonb_build_object(
    'total_users', (select pg_catalog.count(*) from public.users u where u.role = 'user'),
    'total_appointments', (select pg_catalog.count(*) from public.appointments),
    'today_appointments', (select pg_catalog.count(*) from public.appointments a join public.schedules s on s.id = a.schedule_id where coalesce(a.appointment_date, s.service_date) = v_today),
    'pending_appointments', (select pg_catalog.count(*) from public.appointments a where a.status = 'Pending'),
    'confirmed_today', (select pg_catalog.count(*) from public.appointments a join public.schedules s on s.id = a.schedule_id where a.status = 'Confirmed' and coalesce(a.appointment_date, s.service_date) = v_today),
    'completed_today', (select pg_catalog.count(*) from public.appointments a join public.schedules s on s.id = a.schedule_id where a.status = 'Completed' and coalesce(a.appointment_date, s.service_date) = v_today),
    'cancelled_today', (select pg_catalog.count(*) from public.appointments a join public.schedules s on s.id = a.schedule_id where a.status = 'Cancelled' and coalesce(a.appointment_date, s.service_date) = v_today),
    'rejected_today', (select pg_catalog.count(*) from public.appointments a join public.schedules s on s.id = a.schedule_id where a.status = 'Rejected' and coalesce(a.appointment_date, s.service_date) = v_today),
    'waiting', (select pg_catalog.count(*) from public.queue_records q where q.service_date = v_today and q.service_id is null and q.service_name = 'General' and q.status = 'Waiting'),
    'serving', (select pg_catalog.count(*) from public.queue_records q where q.service_date = v_today and q.service_id is null and q.service_name = 'General' and q.status = 'Serving')
  ) into v_stats;

  select pg_catalog.jsonb_build_object(
    'total', coalesce(pg_catalog.sum(s.capacity), 0),
    'booked', coalesce(pg_catalog.sum(b.booked), 0),
    'available', coalesce(pg_catalog.sum(greatest(s.capacity - b.booked, 0)), 0)
  ) into v_capacity
  from public.schedules s
  cross join lateral (select pg_catalog.count(*)::integer booked from public.appointments a
    where a.schedule_id = s.id and a.status in ('Pending', 'Confirmed', 'Completed')) b
  where s.service_date >= v_today;

  select pg_catalog.jsonb_build_object(
    'Pending', pg_catalog.count(*) filter (where a.status = 'Pending'),
    'Confirmed', pg_catalog.count(*) filter (where a.status = 'Confirmed'),
    'Rejected', pg_catalog.count(*) filter (where a.status = 'Rejected'),
    'Completed', pg_catalog.count(*) filter (where a.status = 'Completed'),
    'Cancelled', pg_catalog.count(*) filter (where a.status = 'Cancelled')
  ) into v_analytics from public.appointments a
   where a.created_at >= now() - interval '30 days';

  select pg_catalog.jsonb_build_object(
    'queue_issue', (select pg_catalog.count(*) > 1 from public.queue_records q where q.service_date = v_today and q.service_id is null and q.service_name = 'General' and q.status = 'Serving'),
    'low_capacity', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id', x.id, 'service_date', x.service_date, 'time_slot', x.time_slot, 'available', x.available) order by x.service_date, x.time_slot)
        from (select s.id, s.service_date, s.time_slot, greatest(s.capacity - pg_catalog.count(a.id)::integer, 0) available
        from public.schedules s left join public.appointments a on a.schedule_id = s.id and a.status in ('Pending', 'Confirmed', 'Completed')
        where s.service_date >= v_today and s.is_available group by s.id
        having greatest(s.capacity - pg_catalog.count(a.id)::integer, 0) between 1 and 2
        order by s.service_date, s.time_slot limit 8) x
    ), '[]'::jsonb),
    'full_schedules', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id', x.id, 'service_date', x.service_date, 'time_slot', x.time_slot, 'available', 0) order by x.service_date, x.time_slot)
      from (select s.id, s.service_date, s.time_slot from public.schedules s
        left join public.appointments a on a.schedule_id = s.id and a.status in ('Pending', 'Confirmed', 'Completed')
        where s.service_date >= v_today and s.is_available group by s.id
        having pg_catalog.count(a.id) >= s.capacity order by s.service_date, s.time_slot limit 8) x
    ), '[]'::jsonb),
    'unavailable_schedules', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id', x.id, 'service_date', x.service_date, 'time_slot', x.time_slot, 'available', 0) order by x.service_date, x.time_slot)
      from (select s.id, s.service_date, s.time_slot from public.schedules s
        where s.service_date >= v_today and not s.is_available order by s.service_date, s.time_slot limit 8) x
    ), '[]'::jsonb)
  ) into v_attention;

  select pg_catalog.jsonb_build_object(
    'monthly', (select pg_catalog.count(*) from public.appointments a where a.created_at >= date_trunc('month', now() at time zone 'Asia/Manila') at time zone 'Asia/Manila'),
    'daily', (select pg_catalog.count(*) from public.appointments a join public.schedules s on s.id = a.schedule_id where coalesce(a.appointment_date, s.service_date) = v_today)
  ) into v_reports;
  return pg_catalog.jsonb_build_object('stats', v_stats, 'capacity_totals', v_capacity,
    'appointment_analytics', v_analytics, 'attention', v_attention, 'reports', v_reports);
end;
$function$;

-- Preserve appointment and queue history when deleting a user while following
-- the Phase 0.6.3 lock hierarchy. The existing BEFORE DELETE trigger remains
-- attached under its existing name/timing; CREATE OR REPLACE changes only its
-- function body. All affected queue rows are the legacy service labels already
-- stored on those rows (currently General), and their recorded date/name are
-- used to acquire the same queue-day lock namespace as queue RPCs.
-- Concurrency limitation: PostgreSQL invokes this BEFORE DELETE function only
-- after the users row is locked, so that row is necessarily acquired ahead of
-- the schedule-slot locks. A concurrent booking/cancellation/approval or
  -- concurrent booking/cancellation/approval/queue operation can hold a schedule
  -- lock and then need a foreign-key lock on this user. That can form a deadlock; PostgreSQL aborts one
-- transaction, preserving atomicity, and the caller must retry. A trigger
-- alone cannot remove this inversion. Fully eliminating it needs a reviewed
-- deletion operation that acquires these schedule/queue locks before deleting
-- the user row (or another redesign of the affected FK-writing paths).
create or replace function public.preserve_queueease_history_before_user_delete()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_key record;
begin
  if old.role = 'admin' then
    raise exception using
      errcode = '23514',
      message = 'Demote this administrator through a second active administrator before deleting the account.';
  end if;

  -- 1. Acquire every affected schedule-slot advisory lock in a deterministic
  -- global order. This covers both appointment anonymization and any status
  -- transition from Pending/Confirmed to Cancelled. The ordered normalized
  -- slot value below is also used verbatim to construct the advisory key.
  for v_key in
    select distinct s.service_date,
           pg_catalog.btrim(s.time_slot) as normalized_time_slot,
           s.id as schedule_id
      from public.appointments a
      join public.schedules s on s.id = a.schedule_id
     where a.user_id = old.id
     order by s.service_date, normalized_time_slot, s.id
  loop
    perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
      'queueease-schedule|' || v_key.service_date::text || '|' || v_key.normalized_time_slot, 0));
  end loop;

  -- 2. Lock affected queue days in deterministic order. Only queue entries
  -- that the legacy deletion behavior can change (Waiting/Serving) are needed.
  for v_key in
    select distinct q.service_date, q.service_name
      from public.queue_records q
      join public.appointments a on a.id = q.appointment_id
     where a.user_id = old.id
       and q.status in ('Waiting', 'Serving')
     order by q.service_date, q.service_name
  loop
    perform private.lock_queue_day(v_key.service_date, v_key.service_name);
  end loop;

  -- 3. Lock all referenced schedules, then 4. appointments, both by stable ID.
  -- Explicit one-row lock loops make lock acquisition order unambiguous.
  for v_key in
    select distinct a.schedule_id
      from public.appointments a
     where a.user_id = old.id
     order by a.schedule_id
  loop
    perform 1 from public.schedules s where s.id = v_key.schedule_id for update;
  end loop;

  for v_key in
    select a.id
      from public.appointments a
     where a.user_id = old.id
     order by a.id
  loop
    perform 1 from public.appointments a where a.id = v_key.id for update;
  end loop;

  -- 5. Lock only queue rows whose status this function may change, in queue ID
  -- order. Completed and Skipped queue records are never rewritten.
  for v_key in
    select q.id
      from public.queue_records q
      join public.appointments a on a.id = q.appointment_id
     where a.user_id = old.id
       and q.status in ('Waiting', 'Serving')
     order by q.id
  loop
    perform 1 from public.queue_records q where q.id = v_key.id for update;
  end loop;

  update public.queue_records q
     set status = 'Cancelled'
   where q.status in ('Waiting', 'Serving')
     and exists (
       select 1 from public.appointments a
       where a.id = q.appointment_id and a.user_id = old.id
     );

  -- Keep the historical snapshot anonymization. Completed/Rejected/Cancelled
  -- appointment statuses remain unchanged; only Pending and Confirmed release
  -- capacity by becoming Cancelled.
  update public.appointments a
     set user_id = null,
         full_name = 'Deleted account',
         contact_number = '',
         email = 'deleted-' || pg_catalog.replace(old.id::text, '-', '') || '@invalid.example',
         purpose = 'Account removed',
         notes = '',
         details = null,
         status = case when a.status in ('Pending', 'Confirmed') then 'Cancelled' else a.status end
   where a.user_id = old.id;

  delete from public.notifications n where n.user_id = old.id;
  update public.activity_logs l set actor_id = null where l.actor_id = old.id;
  return old;
end;
$function$;
revoke all on function public.preserve_queueease_history_before_user_delete()
  from public, anon, authenticated;

-- The legacy queue APIs must operate only on rows whose service remains NULL.
-- This prevents a real hospital service named "General" from being treated as
-- historical General data after service-specific queueing is introduced.
create or replace function public.admin_skip_current_queue()
returns void
language plpgsql security definer set search_path = ''
as $function$
declare
  v_id bigint;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  select q.id into v_id from public.queue_records q
   where q.service_id is null and q.service_date = private.queueease_today()
     and q.service_name = 'General' and q.status = 'Serving'
   order by q.queue_number_int limit 1;
  if v_id is null then
    raise exception using errcode = 'P0002', message = 'There is no currently serving legacy General queue number to skip.';
  end if;
  perform public.admin_set_queue_status(v_id, 'Skipped');
end;
$function$;
alter function public.admin_skip_current_queue() owner to postgres;
revoke all on function public.admin_skip_current_queue() from public, anon, authenticated;
grant execute on function public.admin_skip_current_queue() to authenticated;

-- Keep the existing anonymous queue payload format, but scope it strictly to
-- unassigned historical General rows. Service queue numbers use the separate
-- privacy-safe service snapshot RPC added in Phase 0.9.
create or replace function public.public_queue_snapshot()
returns jsonb
language plpgsql stable security definer set search_path = ''
as $function$
declare
  v_today date := private.queueease_today();
  v_uid uuid := auth.uid();
  v_serving text;
  v_waiting jsonb;
  v_your_queue jsonb := null;
  v_mine record;
  v_ahead integer;
begin
  select 'Q-' || pg_catalog.lpad(q.queue_number_int::text, 3, '0') into v_serving
    from public.queue_records q where q.service_id is null
      and q.service_date = v_today and q.service_name = 'General' and q.status = 'Serving'
   order by q.queue_number_int limit 1;
  select coalesce(pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object('queue_number', 'Q-' || pg_catalog.lpad(q.queue_number_int::text, 3, '0'))
      order by q.queue_number_int), '[]'::jsonb)
    into v_waiting from public.queue_records q
   where q.service_id is null and q.service_date = v_today
     and q.service_name = 'General' and q.status = 'Waiting';
  if v_uid is not null and private.is_queueease_active_user() then
    select q.queue_number_int, q.status into v_mine
      from public.queue_records q join public.appointments a on a.id = q.appointment_id
     where q.service_id is null and a.user_id = v_uid and q.service_date = v_today
       and q.service_name = 'General' and q.status in ('Waiting', 'Serving')
     order by q.queue_number_int limit 1;
    if found then
      select pg_catalog.count(*)::integer into v_ahead from public.queue_records q
       where q.service_id is null and q.service_date = v_today and q.service_name = 'General'
         and q.status = 'Waiting' and q.queue_number_int < v_mine.queue_number_int;
      v_your_queue := pg_catalog.jsonb_build_object(
        'queue_number', 'Q-' || pg_catalog.lpad(v_mine.queue_number_int::text, 3, '0'),
        'status', v_mine.status, 'people_ahead', v_ahead);
    end if;
  end if;
  return pg_catalog.jsonb_build_object('currently_serving', v_serving,
    'waiting', v_waiting, 'your_queue', v_your_queue, 'updated_at', pg_catalog.now());
end;
$function$;
alter function public.public_queue_snapshot() owner to postgres;
revoke all on function public.public_queue_snapshot() from public, anon, authenticated;
grant execute on function public.public_queue_snapshot() to anon, authenticated;

-- Keep the existing callable surface. CREATE OR REPLACE preserves ownership;
-- explicit grants below reproduce the locally declared authenticated grants.
revoke all on function public.book_appointment(date, text, text, text) from public, anon, authenticated;
grant execute on function public.book_appointment(date, text, text, text) to authenticated;
revoke all on function public.cancel_appointment(bigint) from public, anon, authenticated;
grant execute on function public.cancel_appointment(bigint) to authenticated;
revoke all on function public.admin_decide_appointment(bigint, text) from public, anon, authenticated;
grant execute on function public.admin_decide_appointment(bigint, text) to authenticated;
revoke all on function public.admin_upsert_schedule(date, text, integer, boolean) from public, anon, authenticated;
grant execute on function public.admin_upsert_schedule(date, text, integer, boolean) to authenticated;
revoke all on function public.admin_set_queue_status(bigint, text) from public, anon, authenticated;
grant execute on function public.admin_set_queue_status(bigint, text) to authenticated;
revoke all on function public.admin_advance_queue() from public, anon, authenticated;
grant execute on function public.admin_advance_queue() to authenticated;
revoke all on function public.get_available_slots(date) from public, anon, authenticated;
grant execute on function public.get_available_slots(date) to authenticated;
revoke all on function public.admin_dashboard_summary() from public, anon, authenticated;
grant execute on function public.admin_dashboard_summary() to authenticated;

commit;

-- No historical data DML is part of this draft. Replacing functions takes
-- effect only when an authorized caller invokes them after deployment.
