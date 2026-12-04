begin;

-- Keep the public display contract stable and reassert its exact no-argument
-- signature in the complete migration chain. This projection contains queue
-- numbers and department labels only; it never returns patient identity data.
create or replace function public.public_department_queue_snapshot()
returns jsonb
language sql
stable
security definer
set search_path=''
as $$
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'department_id', d.id,
        'department_name', d.name,
        'currently_serving', (
          select q.queue_number
          from public.queue_records q
          where q.department_id = d.id
            and q.service_date = private.queueease_today()
            and q.status = 'Serving'
          order by q.queue_number_int
          limit 1
        ),
        'waiting', (
          select coalesce(
            jsonb_agg(
              x.queue_number
              order by case when x.priority_snapshot in ('Senior', 'PWD') then 0 else 1 end,
                x.checked_in_at,
                x.queue_number_int
            ),
            '[]'::jsonb
          )
          from public.queue_records x
          where x.department_id = d.id
            and x.service_date = private.queueease_today()
            and x.status = 'Waiting'
        ),
        'services', (
          select coalesce(
            jsonb_agg(
              jsonb_build_object(
                'service_id', sv.id,
                'service_name', sv.name,
                'currently_serving', (
                  select q.queue_number
                  from public.queue_records q
                  where q.department_id = d.id
                    and q.service_id = sv.id
                    and q.service_date = private.queueease_today()
                    and q.status = 'Serving'
                  order by q.queue_number_int
                  limit 1
                ),
                'waiting', (
                  select coalesce(
                    jsonb_agg(x.queue_number order by case when x.priority_snapshot in ('Senior', 'PWD') then 0 else 1 end,x.checked_in_at,x.queue_number_int),
                    '[]'::jsonb
                  )
                  from public.queue_records x
                  where x.department_id = d.id
                    and x.service_id = sv.id
                    and x.service_date = private.queueease_today()
                    and x.status = 'Waiting'
                )
              ) order by sv.name
            ),
            '[]'::jsonb
          )
          from public.services sv
          where sv.department_id = d.id
            and sv.is_active
            and exists (
              select 1 from public.queue_records q
              where q.department_id = d.id
                and q.service_id = sv.id
                and q.service_date = private.queueease_today()
                and q.status in ('Waiting', 'Serving')
            )
        )
      ) order by d.name
    ),
    '[]'::jsonb
  )
  from public.departments d
  where d.is_active;
$$;
alter function public.public_department_queue_snapshot() owner to postgres;
revoke all on function public.public_department_queue_snapshot() from public, authenticated;
grant execute on function public.public_department_queue_snapshot() to anon, authenticated;

-- The authenticated admin dashboard gets its own role-checked queue projection
-- through admin_portal_snapshot. Staff continue to use staff_portal_snapshot,
-- which filters queues by active department assignment.
create or replace function public.admin_portal_snapshot()
returns jsonb
language plpgsql
stable
security definer
set search_path=''
as $$
declare
  v_departments jsonb;
  v_services jsonb;
  v_schedules jsonb;
  v_periods jsonb;
  v_staff jsonb;
  v_appointments jsonb;
  v_assignments jsonb;
  v_queues jsonb;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode='42501', message='ADMIN_REQUIRED';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object('id',id,'code',code,'name',name,'prefix',queue_prefix,'description',description,'active',is_active) order by name),'[]'::jsonb)
    into v_departments from public.departments;
  select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'department_id',s.department_id,'department_name',d.name,'code',s.code,'name',s.name,'description',s.description,'active',s.is_active,'bookable',s.is_bookable) order by d.name,s.name),'[]'::jsonb)
    into v_services from public.services s join public.departments d on d.id=s.department_id;
  select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'department_id',s.department_id,'department_name',d.name,'service_id',s.service_id,'service_name',sv.name,'date',s.service_date,'time_slot',s.time_slot,'capacity',s.capacity,'enabled',s.is_available,'published',s.is_published,'period_published',coalesce(bp.is_published,false),'period_open',coalesce(bp.is_open,false)) order by s.service_date,s.time_slot),'[]'::jsonb)
    into v_schedules from public.schedules s join public.departments d on d.id=s.department_id join public.services sv on sv.id=s.service_id left join public.booking_periods bp on bp.period_month=date_trunc('month',s.service_date)::date;
  select coalesce(jsonb_agg(jsonb_build_object('period_month',period_month,'published',is_published,'open',is_open) order by period_month desc),'[]'::jsonb)
    into v_periods from public.booking_periods;
  select coalesce(jsonb_agg(jsonb_build_object('id',u.id,'full_name',u.full_name,'email',u.email,'active',u.is_active,'role',u.role) order by u.full_name),'[]'::jsonb)
    into v_staff from public.users u where u.role in ('user','staff') and u.is_active;
  select coalesce(jsonb_agg(jsonb_build_object('user_id',a.user_id,'department_id',a.department_id,'department_name',d.name,'can_check_in',a.can_check_in,'can_verify_priority',a.can_verify_priority,'can_manage_queue',a.can_manage_queue,'active',a.is_active) order by d.name,u.full_name),'[]'::jsonb)
    into v_assignments from public.staff_department_assignments a join public.departments d on d.id=a.department_id join public.users u on u.id=a.user_id;
  select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'full_name',a.full_name,'email',a.email,'purpose',a.purpose,'appointment_date',a.appointment_date,'time_slot',a.time_slot,'status',a.status,'department_name',d.name,'service_name',sv.name) order by a.created_at desc),'[]'::jsonb)
    into v_appointments from public.appointments a left join public.schedules s on s.id=a.schedule_id left join public.departments d on d.id=s.department_id left join public.services sv on sv.id=s.service_id;
  select coalesce(jsonb_agg(jsonb_build_object(
      'department_id',d.id,
      'department_name',d.name,
      'currently_serving',(select q.queue_number from public.queue_records q where q.department_id=d.id and q.service_date=private.queueease_today() and q.status='Serving' order by q.queue_number_int limit 1),
      'waiting',(select coalesce(jsonb_agg(x.queue_number order by case when x.priority_snapshot in ('Senior','PWD') then 0 else 1 end,x.checked_in_at,x.queue_number_int),'[]'::jsonb) from public.queue_records x where x.department_id=d.id and x.service_date=private.queueease_today() and x.status='Waiting')
    ) order by d.name),'[]'::jsonb)
    into v_queues from public.departments d where d.is_active;

  return jsonb_build_object('departments',v_departments,'services',v_services,'schedules',v_schedules,'booking_periods',v_periods,'staff',v_staff,'assignments',v_assignments,'appointments',v_appointments,'queues',v_queues);
end;
$$;
alter function public.admin_portal_snapshot() owner to postgres;
revoke all on function public.admin_portal_snapshot() from public, anon, authenticated;
grant execute on function public.admin_portal_snapshot() to authenticated;

commit;

-- Ensure PostgREST sees the no-argument public RPC and updated admin snapshot.
notify pgrst, 'reload schema';
