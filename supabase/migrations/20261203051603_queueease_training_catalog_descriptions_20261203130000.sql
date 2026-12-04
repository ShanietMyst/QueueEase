begin;
alter table public.departments add column description text not null default '';
alter table public.services add column description text not null default '';

create function public.admin_upsert_department_details(p_id bigint,p_code text,p_name text,p_prefix text,p_active boolean,p_description text)
returns bigint language plpgsql security definer set search_path=''
as $$ declare v_id bigint; begin
 if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
 if p_code is null or p_name is null or p_prefix is null or p_active is null or p_description is null then raise exception using errcode='22023',message='DEPARTMENT_FIELDS_REQUIRED'; end if;
 if p_id is null then insert into public.departments(code,name,queue_prefix,is_active,description) values(p_code,btrim(p_name),p_prefix,p_active,btrim(p_description)) returning id into v_id;
 else update public.departments set code=p_code,name=btrim(p_name),queue_prefix=p_prefix,is_active=p_active,description=btrim(p_description),updated_at=now() where id=p_id returning id into v_id; end if;
 if v_id is null then raise exception using errcode='P0002',message='DEPARTMENT_NOT_FOUND'; end if;
 return v_id;
end $$;
alter function public.admin_upsert_department_details(bigint,text,text,text,boolean,text) owner to postgres;
revoke all on function public.admin_upsert_department_details(bigint,text,text,text,boolean,text) from public,anon,authenticated;
grant execute on function public.admin_upsert_department_details(bigint,text,text,text,boolean,text) to authenticated;

create function public.admin_upsert_service_details(p_id bigint,p_department_id bigint,p_code text,p_name text,p_active boolean,p_bookable boolean,p_description text)
returns bigint language plpgsql security definer set search_path=''
as $$ declare v_id bigint; begin
 if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
 if p_department_id is null or p_code is null or p_name is null or p_active is null or p_bookable is null or p_description is null then raise exception using errcode='22023',message='SERVICE_FIELDS_REQUIRED'; end if;
 if p_id is null then insert into public.services(department_id,code,name,is_active,is_bookable,description) values(p_department_id,p_code,btrim(p_name),p_active,p_bookable,btrim(p_description)) returning id into v_id;
 else update public.services set department_id=p_department_id,code=p_code,name=btrim(p_name),is_active=p_active,is_bookable=p_bookable,description=btrim(p_description),updated_at=now() where id=p_id returning id into v_id; end if;
 if v_id is null then raise exception using errcode='P0002',message='SERVICE_NOT_FOUND'; end if;
 return v_id;
end $$;
alter function public.admin_upsert_service_details(bigint,bigint,text,text,boolean,boolean,text) owner to postgres;
revoke all on function public.admin_upsert_service_details(bigint,bigint,text,text,boolean,boolean,text) from public,anon,authenticated;
grant execute on function public.admin_upsert_service_details(bigint,bigint,text,text,boolean,boolean,text) to authenticated;

create or replace function public.get_patient_booking_catalog()
returns jsonb language sql stable security definer set search_path=''
as $$ select jsonb_build_object(
 'departments',coalesce((select jsonb_agg(jsonb_build_object('id',d.id,'code',d.code,'name',d.name,'description',d.description) order by d.name) from public.departments d where d.is_active),'[]'::jsonb),
 'services',coalesce((select jsonb_agg(jsonb_build_object('id',s.id,'department_id',s.department_id,'code',s.code,'name',s.name,'description',s.description) order by s.name) from public.services s join public.departments d on d.id=s.department_id where s.is_active and s.is_bookable and d.is_active),'[]'::jsonb)) $$;
alter function public.get_patient_booking_catalog() owner to postgres;
revoke all on function public.get_patient_booking_catalog() from public,authenticated;
grant execute on function public.get_patient_booking_catalog() to anon,authenticated;

create or replace function public.admin_portal_snapshot()
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare v_departments jsonb; v_services jsonb; v_schedules jsonb; v_periods jsonb; v_staff jsonb; v_appointments jsonb; v_assignments jsonb;
begin
 if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',id,'code',code,'name',name,'prefix',queue_prefix,'description',description,'active',is_active) order by name),'[]'::jsonb) into v_departments from public.departments;
 select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'department_id',s.department_id,'department_name',d.name,'code',s.code,'name',s.name,'description',s.description,'active',s.is_active,'bookable',s.is_bookable) order by d.name,s.name),'[]'::jsonb) into v_services from public.services s join public.departments d on d.id=s.department_id;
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
