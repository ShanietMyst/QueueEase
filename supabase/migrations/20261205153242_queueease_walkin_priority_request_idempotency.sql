begin;

-- Preserve the requested category independently from the verified queue snapshot.
-- Existing walk-ins are retained and categorized as Regular (the historical default).
alter table public.walkin_registrations
  add column requested_priority_type text not null default 'Regular'
    check (requested_priority_type in ('Regular','Senior','PWD')),
  add column registration_request_id uuid not null default gen_random_uuid();
create unique index walkin_registrations_request_id_uq
  on public.walkin_registrations(registration_request_id);

-- Require the newer request identifier/category contract for all future calls.
-- The service and staff authorization checks run before idempotent replay lookup.
do $preflight$
begin
  if to_regprocedure('public.staff_register_walkin(bigint,text,text,text)') is null then
    raise exception 'Expected current staff_register_walkin(bigint,text,text,text) is missing.';
  end if;
end $preflight$;
drop function public.staff_register_walkin(bigint,text,text,text);

create function public.staff_register_walkin(
  p_service_id bigint,
  p_full_name text,
  p_contact_number text,
  p_email text default '',
  p_requested_priority_type text default 'Regular',
  p_request_id uuid default null
)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare
  v_service public.services%rowtype;
  v_department public.departments%rowtype;
  v_walkin public.walkin_registrations%rowtype;
  v_number integer;
  v_queue bigint;
  v_queue_number text;
  v_queue_status text;
  v_today date:=private.queueease_today();
  v_enabled boolean;
begin
  select setting_value='true' into v_enabled
  from public.system_settings where setting_name='queueease_checkin_enabled';
  if not coalesce(v_enabled,false) then
    raise exception using errcode='55000',message='CHECKIN_DISABLED';
  end if;

  select * into v_service from public.services where id=p_service_id and is_active for update;
  if not found then raise exception using errcode='P0002',message='ACTIVE_SERVICE_NOT_FOUND'; end if;
  if not private.queueease_can_checkin(v_service.department_id) then
    raise exception using errcode='42501',message='DEPARTMENT_CHECKIN_FORBIDDEN';
  end if;
  if coalesce(btrim(p_full_name),'')='' then
    raise exception using errcode='22023',message='PATIENT_NAME_REQUIRED';
  end if;
  if p_requested_priority_type is null or p_requested_priority_type not in ('Regular','Senior','PWD') then
    raise exception using errcode='22023',message='INVALID_REQUESTED_PRIORITY_TYPE';
  end if;
  if p_request_id is null then
    raise exception using errcode='22023',message='WALKIN_REQUEST_ID_REQUIRED';
  end if;

  -- Serialize retries that race with the original request. A key cannot be
  -- reused for a different payload or by a different staff account.
  perform pg_advisory_xact_lock(hashtextextended(p_request_id::text, 0));
  select * into v_walkin from public.walkin_registrations
  where registration_request_id=p_request_id;
  if found then
    if v_walkin.registered_by<>auth.uid()
       or v_walkin.service_id<>p_service_id
       or v_walkin.full_name<>btrim(p_full_name)
       or v_walkin.contact_number<>coalesce(btrim(p_contact_number),'')
       or v_walkin.email<>coalesce(btrim(p_email),'')
       or v_walkin.requested_priority_type<>p_requested_priority_type then
      raise exception using errcode='22023',message='WALKIN_REQUEST_ID_REUSED';
    end if;
    select id,queue_number,status into v_queue,v_queue_number,v_queue_status
    from public.queue_records where walkin_id=v_walkin.id;
    if not found then raise exception using errcode='55000',message='WALKIN_QUEUE_ENTRY_MISSING'; end if;
    return jsonb_build_object('queue_id',v_queue,'queue_number',v_queue_number,
      'status',v_queue_status,
      'priority_snapshot','Regular','requested_priority_type',v_walkin.requested_priority_type);
  end if;

  select * into v_department from public.departments where id=v_service.department_id and is_active;
  if not found then raise exception using errcode='P0002',message='ACTIVE_DEPARTMENT_REQUIRED'; end if;
  insert into public.walkin_registrations(
    department_id,service_id,full_name,contact_number,email,registered_by,
    requested_priority_type,registration_request_id
  ) values (
    v_service.department_id,v_service.id,btrim(p_full_name),coalesce(btrim(p_contact_number),''),
    coalesce(btrim(p_email),''),auth.uid(),p_requested_priority_type,p_request_id
  ) returning id into v_walkin.id;

  insert into public.queue_counters(department_id,service_date,next_number)
  values(v_service.department_id,v_today,2)
  on conflict(department_id,service_date)
  do update set next_number=public.queue_counters.next_number+1
  returning next_number-1 into v_number;

  insert into public.queue_records(
    appointment_id,walkin_id,queue_number,queue_number_int,service_date,service_name,
    queue_date,status,department_id,service_id,checked_in_at,priority_snapshot
  ) values (
    null,v_walkin.id,v_department.queue_prefix||'-'||lpad(v_number::text,3,'0'),v_number,
    v_today,v_service.name,v_today,'Waiting',v_service.department_id,v_service.id,now(),'Regular'
  ) returning id into v_queue;

  perform private.write_activity(auth.uid(),
    case when private.is_queueease_admin() then 'administrator' else 'staff' end,
    'walkin_registered_and_checked_in','queue_record',v_queue,
    jsonb_build_object('walkin_id',v_walkin.id,'department_id',v_service.department_id,
      'service_id',v_service.id,'requested_priority_type',p_requested_priority_type,
      'priority_snapshot','Regular'));

  return jsonb_build_object(
    'queue_id',v_queue,
    'queue_number',v_department.queue_prefix||'-'||lpad(v_number::text,3,'0'),
    'status','Waiting','priority_snapshot','Regular',
    'requested_priority_type',p_requested_priority_type
  );
end $$;
alter function public.staff_register_walkin(bigint,text,text,text,text,uuid) owner to postgres;
revoke all on function public.staff_register_walkin(bigint,text,text,text,text,uuid) from public,anon,authenticated;
grant execute on function public.staff_register_walkin(bigint,text,text,text,text,uuid) to authenticated;

notify pgrst, 'reload schema';
commit;
