begin;

-- Patient history is scoped to auth.uid() and enriched through existing links.
-- This adds no columns and does not infer relationships for historical rows.
do $preflight$
begin
  if pg_catalog.to_regclass('public.appointments') is null
     or pg_catalog.to_regclass('public.schedules') is null
     or pg_catalog.to_regclass('public.departments') is null
     or pg_catalog.to_regclass('public.services') is null
     or pg_catalog.to_regclass('public.queue_records') is null
     or pg_catalog.to_regprocedure('private.is_queueease_active_user()') is null then
    raise exception 'QueueEase patient history prerequisites are missing.';
  end if;
  if not exists(select 1 from pg_catalog.pg_attribute where attrelid='public.appointments'::regclass and attname='user_id' and atttypid='uuid'::regtype and not attisdropped)
     or not exists(select 1 from pg_catalog.pg_attribute where attrelid='public.appointments'::regclass and attname='schedule_id' and atttypid='bigint'::regtype and not attisdropped)
     or not exists(select 1 from pg_catalog.pg_attribute where attrelid='public.schedules'::regclass and attname='service_id' and atttypid='bigint'::regtype and not attisdropped)
     or not exists(select 1 from pg_catalog.pg_attribute where attrelid='public.schedules'::regclass and attname='department_id' and atttypid='bigint'::regtype and not attisdropped) then
    raise exception 'QueueEase patient history relationship columns differ from the canonical local schema.';
  end if;
end
$preflight$;

create function public.patient_appointment_history()
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare v_uid uuid:=auth.uid(); v_history jsonb;
begin
  if v_uid is null or not private.is_queueease_active_user() then
    raise exception using errcode='42501',message='ACTIVE_PATIENT_REQUIRED';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'id',a.id,'purpose',a.purpose,'notes',a.notes,
    'appointment_date',a.appointment_date,'time_slot',a.time_slot,
    'status',a.status,'created_at',a.created_at,
    'department_name',d.name,'service_name',sv.name,
    'queue_number',q.queue_number,'queue_status',q.status
  ) order by a.appointment_date desc,a.created_at desc),'[]'::jsonb)
  into v_history
  from public.appointments a
  left join public.schedules s on s.id=a.schedule_id
  left join public.departments d on d.id=s.department_id
  left join public.services sv on sv.id=s.service_id and sv.department_id=s.department_id
  left join lateral (
    select qr.queue_number,qr.status from public.queue_records qr
    where qr.appointment_id=a.id order by qr.created_at desc,qr.id desc limit 1
  ) q on true
  where a.user_id=v_uid;
  return v_history;
end
$$;
alter function public.patient_appointment_history() owner to postgres;
revoke all on function public.patient_appointment_history() from public,anon,authenticated;
grant execute on function public.patient_appointment_history() to authenticated;

commit;
notify pgrst,'reload schema';
