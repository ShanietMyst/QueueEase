begin;

-- Staff receive only appointments ready for check-in. Department assignments
-- still scope the snapshot, and queue data remains assignment-scoped.
create or replace function public.staff_portal_snapshot()
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare v_uid uuid:=auth.uid(); v_assignments jsonb; v_departments jsonb; v_appointments jsonb; v_queues jsonb; v_services jsonb;
begin
 if v_uid is null or not exists(select 1 from public.users where id=v_uid and role='staff' and is_active) then
  raise exception using errcode='42501',message='ACTIVE_STAFF_REQUIRED'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('department_id',a.department_id,'department_name',d.name,'code',d.code,'prefix',d.queue_prefix,'active',a.is_active,'can_check_in',a.can_check_in,'can_verify_priority',a.can_verify_priority,'can_manage_queue',a.can_manage_queue) order by d.name),'[]'::jsonb)
 into v_assignments from public.staff_department_assignments a join public.departments d on d.id=a.department_id where a.user_id=v_uid and a.is_active and d.is_active;
 select coalesce(jsonb_agg(jsonb_build_object('id',d.id,'name',d.name,'code',d.code,'prefix',d.queue_prefix,'can_check_in',a.can_check_in,'can_verify_priority',a.can_verify_priority,'can_manage_queue',a.can_manage_queue) order by d.name),'[]'::jsonb)
 into v_departments from public.staff_department_assignments a join public.departments d on d.id=a.department_id where a.user_id=v_uid and a.is_active and d.is_active;
 select coalesce(jsonb_agg(jsonb_build_object('id',ap.id,'user_id',ap.user_id,'full_name',ap.full_name,'contact_number',ap.contact_number,'email',ap.email,'purpose',ap.purpose,'appointment_date',ap.appointment_date,'time_slot',ap.time_slot,'status',ap.status,'department_id',s.department_id,'department_name',d.name,'service_id',s.service_id,'service_name',sv.name,'queue_id',q.id) order by ap.appointment_date,ap.time_slot),'[]'::jsonb)
 into v_appointments from public.appointments ap join public.schedules s on s.id=ap.schedule_id join public.departments d on d.id=s.department_id join public.services sv on sv.id=s.service_id
 join public.staff_department_assignments a on a.department_id=s.department_id and a.user_id=v_uid and a.is_active
 left join public.queue_records q on q.appointment_id=ap.id where ap.status='Confirmed';
 select coalesce(jsonb_agg(jsonb_build_object('id',q.id,'appointment_id',q.appointment_id,'walkin_id',q.walkin_id,'queue_number',q.queue_number,'queue_number_int',q.queue_number_int,'service_date',q.service_date,'status',q.status,'checked_in_at',q.checked_in_at,'priority',q.priority_snapshot,'department_id',q.department_id,'department_name',d.name,'service_id',q.service_id,'service_name',q.service_name,'patient_name',coalesce(ap.full_name,w.full_name)) order by q.service_date desc,q.checked_in_at,q.queue_number_int),'[]'::jsonb)
 into v_queues from public.queue_records q join public.departments d on d.id=q.department_id
 join public.staff_department_assignments a on a.department_id=q.department_id and a.user_id=v_uid and a.is_active
 left join public.appointments ap on ap.id=q.appointment_id left join public.walkin_registrations w on w.id=q.walkin_id;
 select coalesce(jsonb_agg(jsonb_build_object('id',sv.id,'department_id',sv.department_id,'name',sv.name,'active',sv.is_active,'bookable',sv.is_bookable) order by d.name,sv.name),'[]'::jsonb)
 into v_services from public.services sv join public.departments d on d.id=sv.department_id join public.staff_department_assignments a on a.department_id=sv.department_id and a.user_id=v_uid and a.is_active where d.is_active;
 return jsonb_build_object('assignments',v_assignments,'departments',v_departments,'services',v_services,'appointments',v_appointments,'queues',v_queues);
end $$;
alter function public.staff_portal_snapshot() owner to postgres;
revoke all on function public.staff_portal_snapshot() from public,anon,authenticated;
grant execute on function public.staff_portal_snapshot() to authenticated;

-- Reject a NULL priority as a validation error instead of relying on a later
-- NOT NULL constraint failure. No proof rule is introduced by this correction.
create or replace function public.admin_verify_patient_priority(p_user_id uuid,p_department_id bigint,p_priority text)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_policy text; v_department_id bigint;
begin
 if p_priority is null or p_priority not in ('Senior','PWD') then raise exception using errcode='22023',message='PRIORITY_MUST_BE_SENIOR_OR_PWD'; end if;
 v_department_id:=p_department_id;
 if not exists(select 1 from public.departments where id=v_department_id and is_active) then
  raise exception using errcode='P0002',message='ACTIVE_DEPARTMENT_REQUIRED'; end if;
 if not private.is_queueease_admin() and not exists(select 1 from public.staff_department_assignments x join public.users staff on staff.id=x.user_id
  where x.user_id=auth.uid() and staff.role='staff' and staff.is_active and x.is_active and x.can_verify_priority and x.department_id=v_department_id) then
  raise exception using errcode='42501',message='PRIORITY_VERIFIER_REQUIRED'; end if;
 select setting_value into v_policy from public.system_settings where setting_name='queueease_priority_proof_policy';
 if coalesce(btrim(v_policy),'')='' then raise exception using errcode='55000',message='PRIORITY_PROOF_POLICY_UNCONFIRMED'; end if;
 if not exists(select 1 from public.users where id=p_user_id and is_active and role='user') then raise exception using errcode='P0002',message='ACTIVE_PATIENT_NOT_FOUND'; end if;
 insert into public.patient_priority_verifications(user_id,department_id,priority_type,verified_at,verified_by)
 values(p_user_id,v_department_id,p_priority,now(),auth.uid())
 on conflict(user_id,department_id) do update set priority_type=excluded.priority_type,verified_at=excluded.verified_at,verified_by=excluded.verified_by;
 perform private.write_activity(auth.uid(),case when private.is_queueease_admin() then 'administrator' else 'staff' end,
  'patient_priority_verified','user',null,jsonb_build_object('patient_user_id',p_user_id,'department_id',v_department_id,'priority',p_priority));
 return jsonb_build_object('user_id',p_user_id,'department_id',v_department_id,'priority',p_priority,'verified_at',now());
end $$;
alter function public.admin_verify_patient_priority(uuid,bigint,text) owner to postgres;
revoke all on function public.admin_verify_patient_priority(uuid,bigint,text) from public,anon,authenticated;
grant execute on function public.admin_verify_patient_priority(uuid,bigint,text) to authenticated;

-- Keep the legacy General-queue fields for older callers while adding the
-- current privacy-safe department snapshot used by all-department displays.
create or replace function public.public_queue_snapshot()
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare v_today date:=private.queueease_today(); v_waiting jsonb; v_serving text; v_mine jsonb:=null; v_uid uuid:=auth.uid();
begin
 select 'Q-'||lpad(q.queue_number_int::text,3,'0') into v_serving from public.queue_records q
 where q.department_id is null and q.service_date=v_today and q.service_name='General' and q.status='Serving'
 order by q.queue_number_int limit 1;
 select coalesce(jsonb_agg(jsonb_build_object('queue_number','Q-'||lpad(q.queue_number_int::text,3,'0')) order by q.queue_number_int),'[]'::jsonb)
 into v_waiting from public.queue_records q where q.department_id is null and q.service_date=v_today and q.service_name='General' and q.status='Waiting';
 if v_uid is not null and private.is_queueease_active_user() then
  select jsonb_build_object('queue_number','Q-'||lpad(q.queue_number_int::text,3,'0'),'status',q.status,
   'people_ahead',(select count(*) from public.queue_records x where x.department_id is null and x.service_date=v_today and x.service_name='General' and x.status='Waiting' and x.queue_number_int<q.queue_number_int))
  into v_mine from public.queue_records q join public.appointments a on a.id=q.appointment_id
  where q.department_id is null and a.user_id=v_uid and q.service_date=v_today and q.service_name='General' and q.status in ('Waiting','Serving')
  order by q.queue_number_int limit 1;
 end if;
 return jsonb_build_object('currently_serving',v_serving,'waiting',v_waiting,'your_queue',v_mine,'updated_at',now(),
   'departments',public.public_department_queue_snapshot());
end $$;
alter function public.public_queue_snapshot() owner to postgres;
revoke all on function public.public_queue_snapshot() from public,anon,authenticated;
grant execute on function public.public_queue_snapshot() to anon,authenticated;

notify pgrst, 'reload schema';
commit;
