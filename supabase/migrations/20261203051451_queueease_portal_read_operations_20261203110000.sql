begin;

create function public.staff_portal_snapshot()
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
 left join public.queue_records q on q.appointment_id=ap.id where ap.status in ('Confirmed','Pending');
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

create function public.admin_portal_snapshot()
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare v_departments jsonb; v_services jsonb; v_schedules jsonb; v_periods jsonb; v_staff jsonb; v_appointments jsonb; v_assignments jsonb;
begin
 if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',id,'code',code,'name',name,'prefix',queue_prefix,'active',is_active) order by name),'[]'::jsonb) into v_departments from public.departments;
 select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'department_id',s.department_id,'department_name',d.name,'code',s.code,'name',s.name,'active',s.is_active,'bookable',s.is_bookable) order by d.name,s.name),'[]'::jsonb) into v_services from public.services s join public.departments d on d.id=s.department_id;
 select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'department_id',s.department_id,'department_name',d.name,'service_id',s.service_id,'service_name',sv.name,'date',s.service_date,'time_slot',s.time_slot,'capacity',s.capacity,'enabled',s.is_available,'published',s.is_published,'period_published',coalesce(bp.is_published,false),'period_open',coalesce(bp.is_open,false)) order by s.service_date,s.time_slot),'[]'::jsonb) into v_schedules from public.schedules s join public.departments d on d.id=s.department_id join public.services sv on sv.id=s.service_id left join public.booking_periods bp on bp.period_month=date_trunc('month',s.service_date)::date;
 select coalesce(jsonb_agg(jsonb_build_object('period_month',period_month,'published',is_published,'open',is_open) order by period_month desc),'[]'::jsonb) into v_periods from public.booking_periods;
 select coalesce(jsonb_agg(jsonb_build_object('id',u.id,'full_name',u.full_name,'email',u.email,'active',u.is_active,'role',u.role) order by u.full_name),'[]'::jsonb) into v_staff from public.users u where u.role in ('user','staff') and u.is_active;
 select coalesce(jsonb_agg(jsonb_build_object('user_id',a.user_id,'department_id',a.department_id,'department_name',d.name,'can_check_in',a.can_check_in,'can_verify_priority',a.can_verify_priority,'can_manage_queue',a.can_manage_queue,'active',a.is_active) order by d.name,u.full_name),'[]'::jsonb) into v_assignments from public.staff_department_assignments a join public.departments d on d.id=a.department_id join public.users u on u.id=a.user_id;
 select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'full_name',a.full_name,'email',a.email,'purpose',a.purpose,'appointment_date',a.appointment_date,'time_slot',a.time_slot,'status',a.status,'department_name',d.name,'service_name',sv.name) order by a.created_at desc),'[]'::jsonb) into v_appointments from public.appointments a left join public.schedules s on s.id=a.schedule_id left join public.departments d on d.id=s.department_id left join public.services sv on sv.id=s.service_id;
 return jsonb_build_object('departments',v_departments,'services',v_services,'schedules',v_schedules,'booking_periods',v_periods,'staff',v_staff,'assignments',v_assignments,'appointments',v_appointments);
end $$;
alter function public.admin_portal_snapshot() owner to postgres;
revoke all on function public.admin_portal_snapshot() from public,anon,authenticated;
grant execute on function public.admin_portal_snapshot() to authenticated;

commit;

