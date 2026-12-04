-- QueueEase Phase 1.1: pre-deployment safety corrections
-- LOCAL REVIEW DRAFT ONLY. DO NOT APPLY TO LIVE SUPABASE.
--
-- Dependencies: tracked initial schema/admin operations; selected 0.6.2,
-- 0.6, 0.6.3, 0.7, 0.8, 0.9, and 1.0 sequence. This is a follow-up to the
-- selected design, not a replacement for it. Compare live function signatures,
-- schema, grants, policies, owners, and service/queue data before deployment.
-- No appointment, schedule, queue, reference, priority, or announcement row
-- is rewritten by this draft.

begin;

-- Stop direct anon/patient PostgREST schedule reads. Patient calendars must use
-- get_published_service_calendar(); admin schedule reads remain available via
-- the existing authenticated grant plus this admin-only RLS policy.
do $phase_1_1_schedule_policy_preflight$
declare
  v_anon oid := pg_catalog.to_regrole('anon');
begin
  if not coalesce((select relrowsecurity from pg_catalog.pg_class
       where oid = 'public.schedules'::regclass), false) then
    raise exception 'Phase 1.1 preflight: RLS must already be enabled on public.schedules.';
  end if;
  if exists (
    select 1 from pg_catalog.pg_policy p
    where p.polrelid = 'public.schedules'::regclass
      and p.polname not in ('schedules_read_available_anon',
        'schedules_read_available_authenticated', 'schedules_read_admin_only')
  ) then
    raise exception 'Phase 1.1 preflight: unrecognized schedules RLS policy exists; inspect it before replacing schedule reads.';
  end if;
  if exists (
    select 1 from pg_catalog.pg_attribute a
    cross join lateral pg_catalog.aclexplode(a.attacl) x
    where a.attrelid = 'public.schedules'::regclass and a.attnum > 0
      and not a.attisdropped and x.privilege_type = 'SELECT'
      and x.grantee in (0, v_anon)
  ) then
    raise exception 'Phase 1.1 preflight: column-level public/anon SELECT grant exists on schedules; inspect before proceeding.';
  end if;
end;
$phase_1_1_schedule_policy_preflight$;

-- Tighten the callable SECURITY DEFINER surface without removing authenticated
-- application RPC access. Only the three reviewed public read APIs remain
-- callable by anon; their bodies return queue/public-hospital information only.
do $phase_1_1_definer_acl_preflight$
declare
  v_proc record;
  v_rls_oid oid;
  v_rls_owner name;
  v_rls_return oid;
begin
  if pg_catalog.to_regprocedure('public.public_queue_snapshot()') is null
     or pg_catalog.to_regprocedure('public.public_service_queue_snapshot(bigint)') is null
     or pg_catalog.to_regprocedure('public.get_public_hospital_information()') is null then
    raise exception
      'Phase 1.1 preflight: one of the reviewed privacy-safe public read RPCs is missing or has a different signature.';
  end if;

  for v_proc in
    select p.oid
      from pg_catalog.pg_proc p
      join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.prosecdef
  loop
    if v_proc.oid in (
      pg_catalog.to_regprocedure('public.public_queue_snapshot()')::oid,
      pg_catalog.to_regprocedure('public.public_service_queue_snapshot(bigint)')::oid,
      pg_catalog.to_regprocedure('public.get_public_hospital_information()')::oid
    ) then
      continue;
    end if;
    execute pg_catalog.format(
      'revoke execute on function %s from public, anon',
      v_proc.oid::pg_catalog.regprocedure
    );
  end loop;

  -- rls_auto_enable is an event-trigger helper, not a client RPC. Retain its
  -- existing event trigger and function body, but remove all client EXECUTE.
  v_rls_oid := pg_catalog.to_regprocedure('public.rls_auto_enable()')::oid;
  if v_rls_oid is null then
    raise exception
      'Phase 1.1 preflight: expected public.rls_auto_enable() was not found; inspect the hosted signature before deployment.';
  end if;
  select p.prorettype, r.rolname
    into v_rls_return, v_rls_owner
    from pg_catalog.pg_proc p
    join pg_catalog.pg_roles r on r.oid = p.proowner
   where p.oid = v_rls_oid and p.prosecdef;
  if not found or v_rls_return <> 'event_trigger'::pg_catalog.regtype
     or v_rls_owner <> 'postgres' then
    raise exception
      'Phase 1.1 preflight: public.rls_auto_enable() must be the expected postgres-owned SECURITY DEFINER event trigger; inspect before changing its ACL.';
  end if;
  execute pg_catalog.format(
    'revoke all on function %s from public, anon, authenticated',
    v_rls_oid::pg_catalog.regprocedure
  );
end;
$phase_1_1_definer_acl_preflight$;

-- Reassert the narrow intended public access on privacy-safe read RPCs after
-- removing any inherited/default PUBLIC grants above.
revoke all on function public.public_queue_snapshot() from public, anon, authenticated;
grant execute on function public.public_queue_snapshot() to anon, authenticated;
revoke all on function public.public_service_queue_snapshot(bigint) from public, anon, authenticated;
grant execute on function public.public_service_queue_snapshot(bigint) to anon, authenticated;
revoke all on function public.get_public_hospital_information() from public, anon, authenticated;
grant execute on function public.get_public_hospital_information() to anon, authenticated;

drop policy if exists schedules_read_available_anon on public.schedules;
drop policy if exists schedules_read_available_authenticated on public.schedules;
drop policy if exists schedules_read_admin_only on public.schedules;
create policy schedules_read_admin_only on public.schedules
  for select to authenticated using ((select private.is_queueease_admin()));
revoke select on table public.schedules from public, anon;
grant select on table public.schedules to authenticated;

-- Keep the legacy date/time API available only for genuinely unassigned
-- schedules. It cannot select or mutate a service-specific schedule after
-- service-scoped date/time uniqueness is enabled.
create or replace function public.admin_upsert_schedule(
  p_service_date date, p_time_slot text, p_capacity integer,
  p_is_available boolean default true
) returns bigint language plpgsql security definer set search_path = '' as $function$
declare
  v_schedule public.schedules%rowtype;
  v_booked bigint;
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
      for v_user in select distinct a.user_id from public.appointments a
        where a.schedule_id = v_id and a.user_id is not null
          and a.status in ('Pending', 'Confirmed')
      loop
        perform private.write_notification(v_user.user_id, 'user', 'appointments',
          'Schedule update', v_message,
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
alter function public.admin_upsert_schedule(date,text,integer,boolean) owner to postgres;
revoke all on function public.admin_upsert_schedule(date,text,integer,boolean) from public, anon, authenticated;
grant execute on function public.admin_upsert_schedule(date,text,integer,boolean) to authenticated;

-- Replace the patient calendar RPC with an equivalent signature and only
-- return available rows from a published/open period. Full available schedules
-- remain visible as full (red); unavailable/closed rows are omitted (gray).
create or replace function public.get_published_service_calendar(
  p_service_id bigint, p_period_month date
) returns table (
  schedule_id bigint, service_id bigint, service_date date, time_slot text,
  capacity integer, booked bigint, remaining integer, is_available boolean
) language plpgsql stable security definer set search_path = '' as $function$
begin
  if auth.uid() is null or not private.is_queueease_active_user() then
    raise exception using errcode = '42501', message = 'An active patient account is required.';
  end if;
  if p_service_id is null or p_period_month is null
     or p_period_month <> pg_catalog.date_trunc('month', p_period_month::timestamp)::date then
    raise exception using errcode = '22023', message = 'Choose a service and calendar month.';
  end if;
  return query
  select s.id, s.service_id, s.service_date, s.time_slot::text, s.capacity,
    cap.booked, greatest(s.capacity - cap.booked::integer, 0), s.is_available
  from public.hospital_services hs
  join public.booking_periods bp on bp.service_id = hs.id
  join public.schedules s on s.service_id = hs.id
    and s.service_date >= bp.period_month
    and s.service_date < (bp.period_month + interval '1 month')::date
  cross join lateral (
    select count(*)::bigint as booked from public.appointments a
    where a.schedule_id = s.id and a.status in ('Pending', 'Confirmed', 'Completed')
  ) cap
  where hs.id = p_service_id and hs.is_active and hs.is_bookable and hs.is_published
    and bp.period_month = p_period_month and bp.is_published and bp.is_open
    and s.is_available and s.service_date >= private.queueease_today()
  order by s.service_date, s.time_slot;
end;
$function$;
alter function public.get_published_service_calendar(bigint,date) owner to postgres;
revoke all on function public.get_published_service_calendar(bigint,date) from public, anon, authenticated;
grant execute on function public.get_published_service_calendar(bigint,date) to authenticated;

-- Walk-in registration is strictly for today's Manila business date. It still
-- reserves the shared schedule capacity and remains separate from check-in.
create or replace function public.admin_register_walk_in(
  p_service_id bigint, p_schedule_id bigint, p_full_name text,
  p_contact_number text, p_purpose text, p_priority_type text default null
) returns table (appointment_id bigint, appointment_reference text)
language plpgsql security definer set search_path = '' as $function$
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
  if not found then raise exception using errcode = 'P0002', message = 'Choose an active hospital service.'; end if;
  select s.* into v_schedule from public.schedules s
   where s.id = p_schedule_id and s.service_id = p_service_id for update;
  if not found or not v_schedule.is_available
     or v_schedule.service_date <> private.queueease_today()
     or v_schedule.start_time is null or v_schedule.end_time is null
     or v_schedule.end_time <= v_schedule.start_time then
    raise exception using errcode = 'P0002', message = 'Walk-ins can be registered only for a valid available schedule today (Asia/Manila).';
  end if;
  select pg_catalog.count(*) into v_count from public.appointments a
   where a.schedule_id = v_schedule.id and a.status in ('Pending', 'Confirmed', 'Completed');
  if v_count >= v_schedule.capacity then
    raise exception using errcode = '23514', message = 'This schedule has reached its shared appointment and walk-in capacity.';
  end if;
  v_reference := 'APT-' || pg_catalog.to_char(v_schedule.service_date, 'YYYY') || '-'
    || pg_catalog.lpad(pg_catalog.nextval('public.appointment_reference_seq')::text, 6, '0');
  insert into public.appointments (
    user_id, schedule_id, full_name, contact_number, email, purpose, notes,
    appointment_date, time_slot, details, status, appointment_reference,
    appointment_source, walk_in_priority_type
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
alter function public.admin_register_walk_in(bigint,bigint,text,text,text,text) owner to postgres;
revoke all on function public.admin_register_walk_in(bigint,bigint,text,text,text,text) from public, anon, authenticated;
grant execute on function public.admin_register_walk_in(bigint,bigint,text,text,text,text) to authenticated;

-- The public service snapshot contains queue numbers and counts only. It works
-- for a service with existing queue history even if the catalog entry is now
-- inactive, so account holders can still view their already-created queue.
create or replace function public.public_service_queue_snapshot(p_service_id bigint)
returns jsonb language plpgsql stable security definer set search_path = '' as $function$
declare
  v_today date := private.queueease_today();
  v_uid uuid := auth.uid();
  v_service_name text;
  v_serving text;
  v_waiting jsonb;
  v_mine record;
  v_your_queue jsonb := null;
begin
  select hs.service_name::text into v_service_name from public.hospital_services hs where hs.id = p_service_id;
  if not found then raise exception using errcode = 'P0002', message = 'Queue service is unavailable.'; end if;
  select q.queue_number::text into v_serving from public.queue_records q
   where q.service_id = p_service_id and q.service_date = v_today and q.status = 'Serving' limit 1;
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('queue_number', ranked.queue_number)
    order by ranked.priority_verified desc nulls last, ranked.checked_in_at asc nulls last, ranked.queue_number_int),'[]'::jsonb)
    into v_waiting from public.queue_records ranked
   where ranked.service_id = p_service_id and ranked.service_date = v_today and ranked.status = 'Waiting';
  if v_uid is not null and private.is_queueease_active_user() then
    with ordered_waiting as (
      select q.id, q.queue_number, q.checked_in_at, q.priority_verified, q.queue_number_int,
        pg_catalog.row_number() over (order by q.priority_verified desc nulls last,
          q.checked_in_at asc nulls last, q.queue_number_int) as waiting_position
      from public.queue_records q where q.service_id = p_service_id
        and q.service_date = v_today and q.status = 'Waiting'
    )
    select q.id, q.queue_number, q.status, coalesce(w.waiting_position,0) waiting_position
      into v_mine from public.queue_records q
      join public.appointments a on a.id = q.appointment_id
      left join ordered_waiting w on w.id = q.id
     where q.service_id = p_service_id and q.service_date = v_today
       and q.status in ('Waiting','Serving') and a.user_id = v_uid
     order by q.checked_in_at desc nulls last limit 1;
    if found then v_your_queue := pg_catalog.jsonb_build_object(
      'queue_number',v_mine.queue_number,'status',v_mine.status,
      'people_ahead',greatest(v_mine.waiting_position-1,0),
      'service_id',p_service_id,'service_name',v_service_name); end if;
  end if;
  return pg_catalog.jsonb_build_object('service_id',p_service_id,'service_name',v_service_name,
    'currently_serving',v_serving,'waiting',v_waiting,'waiting_count',pg_catalog.jsonb_array_length(v_waiting),
    'your_queue',v_your_queue,'updated_at',pg_catalog.now());
end;
$function$;
alter function public.public_service_queue_snapshot(bigint) owner to postgres;
revoke all on function public.public_service_queue_snapshot(bigint) from public, anon, authenticated;
grant execute on function public.public_service_queue_snapshot(bigint) to anon, authenticated;

-- Return every service that has the caller's active queue today. There is no
-- arbitrary SELECT INTO of one service ID. Include the privacy-safe legacy
-- General snapshot separately without assigning it to a hospital service.
create or replace function public.get_my_service_queue_snapshot()
returns jsonb language plpgsql stable security definer set search_path = '' as $function$
declare
  v_uid uuid := auth.uid();
  v_queues jsonb;
begin
  if v_uid is null or not private.is_queueease_active_user() then
    raise exception using errcode = '42501', message = 'An active patient account is required.';
  end if;
  select coalesce(pg_catalog.jsonb_agg(public.public_service_queue_snapshot(active.service_id)
    order by active.service_id),'[]'::jsonb) into v_queues
  from (select distinct q.service_id from public.queue_records q
    join public.appointments a on a.id = q.appointment_id
    where a.user_id = v_uid and q.service_id is not null
      and q.service_date = private.queueease_today()
      and q.status in ('Waiting','Serving')) active;
  return pg_catalog.jsonb_build_object('service_queues',v_queues,
    'legacy_queue',public.public_queue_snapshot(),'updated_at',pg_catalog.now());
end;
$function$;
alter function public.get_my_service_queue_snapshot() owner to postgres;
revoke all on function public.get_my_service_queue_snapshot() from public, anon, authenticated;
grant execute on function public.get_my_service_queue_snapshot() to authenticated;

commit;

-- No cancellation cutoff, priority evidence rule, or generic system-setting
-- allowlist is introduced here. Phase 0.9's check-in policy remains typed,
-- administrator-only, and fail-closed. Verify all effective permissions and
-- schedule/queue behavior against the hosted database before deployment.
