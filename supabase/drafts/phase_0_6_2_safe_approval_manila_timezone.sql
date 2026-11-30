-- QueueEase Phase 0.6.2: safe appointment decisions and Manila business date.
-- NOT APPLIED. Review-only draft; do not execute against Supabase.
--
-- This is a prerequisite to service-aware booking. It changes function
-- definitions and function ACLs only; it does not modify existing rows,
-- statuses, queue records, queue numbers, tables, or constraints.
-- It intentionally does not add service, appointment-reference, check-in,
-- priority, or counter structures.
--
-- The live Phase 0.5.9.1 findings report that the current approval RPC creates
-- a General queue row and that queueease_today() uses Asia/Taipei. Local
-- migration definitions are the source for the current signatures, return
-- types, helper bodies, and local ACL statements. Confirm live owners, paths,
-- dependencies, and effective ACLs before deployment.

begin;

-- Fail closed if the live function signatures/dependencies differ from the
-- local migration definitions used to prepare this replacement.
do $phase_0_6_2_preflight$
declare
  v_decide_oid oid;
  v_today_oid oid;
  v_decide_owner oid;
  v_decide_owner_name name;
begin
  v_decide_oid := pg_catalog.to_regprocedure(
    'public.admin_decide_appointment(bigint,text)'
  )::oid;
  v_today_oid := pg_catalog.to_regprocedure(
    'private.queueease_today()'
  )::oid;

  if v_decide_oid is null then
    raise exception
      'public.admin_decide_appointment(bigint,text) is missing; inspect the live signature before proceeding.';
  end if;
  if not exists (
    select 1 from pg_catalog.pg_proc p
     where p.oid = v_decide_oid
       and p.prorettype = 'jsonb'::regtype
  ) then
    raise exception
      'public.admin_decide_appointment(bigint,text) does not return the locally defined jsonb type.';
  end if;

  if v_today_oid is null then
    raise exception
      'private.queueease_today() is missing; inspect live callers before proceeding.';
  end if;
  if not exists (
    select 1 from pg_catalog.pg_proc p
     where p.oid = v_today_oid
       and p.prorettype = 'date'::regtype
  ) then
    raise exception
      'private.queueease_today() does not return the locally defined date type.';
  end if;

  if pg_catalog.to_regprocedure('private.is_queueease_admin()') is null
     or pg_catalog.to_regprocedure(
       'private.write_notification(uuid,text,text,text,text,text)'
     ) is null
     or pg_catalog.to_regprocedure(
       'private.write_activity(uuid,text,text,text,bigint,jsonb)'
     ) is null then
    raise exception
      'A required private authorization, notification, or activity helper is missing or has a different signature.';
  end if;

  if not exists (
       select 1 from pg_catalog.pg_proc p
        where p.oid = pg_catalog.to_regprocedure(
          'private.is_queueease_admin()'
        )::oid
          and p.prorettype = 'boolean'::regtype
          and p.prosecdef
     ) then
    raise exception
      'private.is_queueease_admin() must retain its locally defined SECURITY DEFINER boolean behavior.';
  end if;

  if not exists (
       select 1 from pg_catalog.pg_proc p
        where p.oid = pg_catalog.to_regprocedure(
          'private.write_notification(uuid,text,text,text,text,text)'
        )::oid
          and p.prorettype = 'void'::regtype
          and not p.prosecdef
     )
     or not exists (
       select 1 from pg_catalog.pg_proc p
        where p.oid = pg_catalog.to_regprocedure(
          'private.write_activity(uuid,text,text,text,bigint,jsonb)'
        )::oid
          and p.prorettype = 'void'::regtype
          and not p.prosecdef
     ) then
    raise exception
      'Notification/activity helpers must retain their locally defined SECURITY INVOKER void behavior.';
  end if;

  select p.proowner
    into v_decide_owner
    from pg_catalog.pg_proc p
   where p.oid = v_decide_oid;

  select r.rolname into v_decide_owner_name
    from pg_catalog.pg_roles r where r.oid = v_decide_owner;
  if v_decide_owner_name <> 'postgres' then
    raise exception
      'The existing SECURITY DEFINER approval RPC is not owned by postgres; inspect its trust boundary before replacement.';
  end if;

  if not pg_catalog.has_function_privilege(
       v_decide_owner, v_today_oid, 'EXECUTE'
     )
     or not pg_catalog.has_function_privilege(
       v_decide_owner,
       pg_catalog.to_regprocedure('private.is_queueease_admin()')::oid,
       'EXECUTE'
     )
     or not pg_catalog.has_function_privilege(
       v_decide_owner,
       pg_catalog.to_regprocedure(
         'private.write_notification(uuid,text,text,text,text,text)'
       )::oid,
       'EXECUTE'
     )
     or not pg_catalog.has_function_privilege(
       v_decide_owner,
       pg_catalog.to_regprocedure(
         'private.write_activity(uuid,text,text,text,bigint,jsonb)'
       )::oid,
       'EXECUTE'
     ) then
    raise exception
      'The existing approval-function owner lacks EXECUTE on a required private helper.';
  end if;

  if not pg_catalog.has_schema_privilege(v_decide_owner, 'auth', 'USAGE')
     or not pg_catalog.has_schema_privilege(v_decide_owner, 'private', 'USAGE')
     or not pg_catalog.has_schema_privilege(v_decide_owner, 'public', 'USAGE') then
    raise exception
      'The existing approval-function owner lacks USAGE on a required schema.';
  end if;
end;
$phase_0_6_2_preflight$;

-- Use an explicit Manila conversion from timestamptz to local timestamp and
-- then date. This does not depend on the database session TimeZone setting.
-- CREATE OR REPLACE preserves the existing function owner and ACL; the revoke
-- below reasserts the local non-client-executable policy.
create or replace function private.queueease_today()
returns date
language sql
stable
security invoker
set search_path = pg_catalog
as $function$
  select pg_catalog.timezone('Asia/Manila', pg_catalog.now())::date;
$function$;

-- Reassert the trusted owner after replacement. The body is SECURITY DEFINER
-- and must not inherit an unexpected owner from the hosted function.
alter function public.admin_decide_appointment(bigint, text) owner to postgres;

revoke all on function private.queueease_today()
  from public, anon, authenticated;

-- Replace approval behavior while preserving the live signature and jsonb
-- return type. The schedule row is locked before the appointment row. Approval
-- does not touch queue_records, queue counters, or any queue-number helper.
create or replace function public.admin_decide_appointment(
  p_appointment_id bigint,
  p_status text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog
as $function$
declare
  v_actor_id uuid := auth.uid();
  v_schedule_id bigint;
  v_schedule public.schedules%rowtype;
  v_appointment public.appointments%rowtype;
  v_capacity_count bigint;
begin
  if v_actor_id is null or not private.is_queueease_admin() then
    raise exception using
      errcode = '42501',
      message = 'Administrator access is required.';
  end if;

  if p_appointment_id is null
     or p_status is null
     or p_status not in ('Confirmed', 'Rejected') then
    raise exception using
      errcode = '22023',
      message = 'Choose an appointment and a Confirmed or Rejected decision.';
  end if;

  -- Read the schedule key first, then lock schedule before appointment. The
  -- local booking and patient-cancellation RPCs also lock the schedule before
  -- changing appointment rows. Schedule upsert takes its date/time advisory
  -- lock before locking an existing schedule row; this RPC does not take that
  -- advisory lock. Reconcile all capacity and queue-status writers in the
  -- later service-aware RPC migration.
  select a.schedule_id
    into v_schedule_id
    from public.appointments a
   where a.id = p_appointment_id;

  if not found then
    raise exception using
      errcode = 'P0002',
      message = 'Appointment not found.';
  end if;

  select s.*
    into v_schedule
    from public.schedules s
   where s.id = v_schedule_id
   for update;

  if not found then
    raise exception using
      errcode = 'P0002',
      message = 'The appointment schedule was not found.';
  end if;

  select a.*
    into v_appointment
    from public.appointments a
   where a.id = p_appointment_id
   for update;

  if not found then
    raise exception using
      errcode = 'P0002',
      message = 'Appointment not found.';
  end if;

  if v_appointment.schedule_id is distinct from v_schedule_id then
    raise exception using
      errcode = '40001',
      message = 'The appointment schedule changed; retry the decision.';
  end if;

  -- A retry of the same committed decision is a no-op. A conflicting decision
  -- or any other non-Pending state fails below. This avoids duplicate activity
  -- entries and notifications on client retries.
  if v_appointment.status = p_status then
    return pg_catalog.jsonb_build_object(
      'appointment_id', p_appointment_id,
      'status', p_status,
      'queue_id', null::bigint,
      'queue_number', null::text
    );
  end if;

  if v_appointment.status <> 'Pending' then
    raise exception using
      errcode = '23514',
      message = 'Only a Pending appointment can be approved or rejected.';
  end if;

  if p_status = 'Confirmed' then
    if not v_schedule.is_available then
      raise exception using
        errcode = '23514',
        message = 'This schedule is unavailable for approval.';
    end if;

    if v_schedule.service_date < private.queueease_today() then
      raise exception using
        errcode = '23514',
        message = 'A past appointment schedule cannot be approved.';
    end if;

    -- Under the currently verified live status constraint, Checked-in is not
    -- yet allowed. Completed remains capacity-consuming per the approved
    -- business rule; Pending already reserves the slot before this decision.
    select pg_catalog.count(*)
      into v_capacity_count
      from public.appointments a
     where a.schedule_id = v_schedule.id
       and a.status in ('Pending', 'Confirmed', 'Completed');

    if v_capacity_count > v_schedule.capacity then
      raise exception using
        errcode = '23514',
        message = 'Schedule capacity is below its capacity-consuming appointments.';
    end if;
  end if;

  update public.appointments a
     set status = p_status
   where a.id = p_appointment_id;

  -- Account-backed appointments receive the existing notification behavior.
  -- Accountless walk-ins have no user_id and cannot satisfy the notifications
  -- recipient constraint, so they receive no patient notification here.
  if v_appointment.user_id is not null then
    perform private.write_notification(
      v_appointment.user_id,
      'user',
      'appointments',
      'Appointment update',
      case when p_status = 'Confirmed'
        then 'Your appointment for ' || v_appointment.purpose || ' on '
          || v_schedule.service_date::text || ' at ' || v_schedule.time_slot
          || ' has been confirmed.'
        else 'Your appointment for ' || v_appointment.purpose || ' on '
          || v_schedule.service_date::text || ' at ' || v_schedule.time_slot
          || ' was not approved.'
      end,
      'appointment-' || p_appointment_id::text || '-' || pg_catalog.lower(p_status)
    );
  end if;

  perform private.write_activity(
    v_actor_id,
    'administrator',
    'appointment_' || pg_catalog.lower(p_status),
    'appointment',
    p_appointment_id,
    null::jsonb
  );

  -- Keep the existing response keys for frontend compatibility. Queue fields
  -- are always NULL because approval never generates a queue entry.
  return pg_catalog.jsonb_build_object(
    'appointment_id', p_appointment_id,
    'status', p_status,
    'queue_id', null::bigint,
    'queue_number', null::text
  );
end;
$function$;

-- Public RPC access is limited to authenticated callers; the function performs
-- the active-admin check itself. CREATE OR REPLACE preserves owner, then these
-- statements remove default/client grants and restore the intended grant.
revoke all on function public.admin_decide_appointment(bigint, text)
  from public, anon, authenticated;
grant execute on function public.admin_decide_appointment(bigint, text)
  to authenticated;

commit;

-- NOT APPLIED. Review-only draft. Deployment still requires a read-only check
-- of the live owner, helper ACLs, dependencies, and effective function grants.
