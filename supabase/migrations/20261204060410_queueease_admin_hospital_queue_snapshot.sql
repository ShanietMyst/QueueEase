begin;

-- Private, read-only hospital-wide queue detail for administrators.
-- Public queue snapshots remain number-only and never expose patient names.
create function public.admin_hospital_queue_snapshot()
returns jsonb
language plpgsql
stable
security definer
set search_path=''
as $$
declare
  v_today date := private.queueease_today();
  v_queues jsonb;
begin
  if auth.uid() is null or not private.is_queueease_admin() then
    raise exception using errcode='42501', message='ADMIN_REQUIRED';
  end if;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'queue_id', q.id,
        'department_id', d.id,
        'department_name', d.name,
        'queue_number', q.queue_number,
        'patient_name', coalesce(ap.full_name, w.full_name, 'Name unavailable'),
        'service_id', q.service_id,
        'service_name', q.service_name,
        'priority', q.priority_snapshot,
        'status', q.status,
        'checked_in_at', q.checked_in_at
      )
      order by d.name,
        case q.status when 'Serving' then 0 when 'Waiting' then 1 else 2 end,
        case when q.status='Waiting' and q.priority_snapshot in ('Senior','PWD') then 0 else 1 end,
        q.checked_in_at asc nulls last,
        q.queue_number_int,
        q.id
    ),
    '[]'::jsonb
  )
  into v_queues
  from public.queue_records q
  join public.departments d on d.id=q.department_id and d.is_active
  left join public.appointments ap on ap.id=q.appointment_id
  left join public.walkin_registrations w on w.id=q.walkin_id
  where q.department_id is not null
    and q.service_date=v_today;

  return jsonb_build_object('service_date',v_today,'queues',v_queues);
end;
$$;

alter function public.admin_hospital_queue_snapshot() owner to postgres;
revoke all on function public.admin_hospital_queue_snapshot() from public,anon,authenticated,service_role;
grant execute on function public.admin_hospital_queue_snapshot() to authenticated;

commit;
notify pgrst,'reload schema';
