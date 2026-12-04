begin;

create function public.patient_live_queue_snapshot()
returns jsonb
language plpgsql
stable
security definer
set search_path=''
as $$
declare
 v_uid uuid:=auth.uid();
 v_result jsonb;
begin
 if v_uid is null or not exists(select 1 from public.users where id=v_uid and role='user' and is_active) then
  raise exception using errcode='42501',message='ACTIVE_PATIENT_REQUIRED';
 end if;
 select coalesce(jsonb_agg(jsonb_build_object(
   'queue_id',q.id,
   'queue_number',q.queue_number,
   'department_name',d.name,
   'service_name',sv.name,
   'status',q.status,
   'currently_serving',(select serving.queue_number from public.queue_records serving
      where serving.department_id=q.department_id and serving.service_date=q.service_date and serving.status='Serving'
      order by serving.queue_number_int limit 1),
   'people_ahead',case when q.status='Waiting' then (
     select count(*)::integer from public.queue_records ahead
     where ahead.department_id=q.department_id and ahead.service_date=q.service_date and ahead.status='Waiting'
       and (case when ahead.priority_snapshot in ('Senior','PWD') then 0 else 1 end,
            coalesce(ahead.checked_in_at,'infinity'::timestamptz),ahead.queue_number_int)
           < (case when q.priority_snapshot in ('Senior','PWD') then 0 else 1 end,
              coalesce(q.checked_in_at,'infinity'::timestamptz),q.queue_number_int)
   ) else 0 end,
   'updated_at',now()
 ) order by q.service_date desc,q.checked_in_at desc nulls last,q.queue_number_int desc),'[]'::jsonb)
 into v_result
 from public.queue_records q
 join public.appointments a on a.id=q.appointment_id and a.user_id=v_uid
 join public.departments d on d.id=q.department_id
 join public.services sv on sv.id=q.service_id and sv.department_id=q.department_id
 where q.department_id is not null;
 return v_result;
end $$;
alter function public.patient_live_queue_snapshot() owner to postgres;
revoke all on function public.patient_live_queue_snapshot() from public,anon,authenticated;
grant execute on function public.patient_live_queue_snapshot() to authenticated;

commit;
