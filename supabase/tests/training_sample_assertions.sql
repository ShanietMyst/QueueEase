do $$
declare v jsonb;
begin
 if (select count(*) from public.departments where code like 'training-%')<>9 then raise exception 'TRAINING SAMPLE department count is incorrect'; end if;
 if (select count(*) from public.services where code like 'training-%')<>25 then raise exception 'TRAINING SAMPLE service count is incorrect'; end if;
 if (select count(*) from public.schedules s join public.departments d on d.id=s.department_id where d.code like 'training-%')<>775 then raise exception 'TRAINING SAMPLE schedules were duplicated or missing'; end if;
 if (select count(*) from public.appointments where purpose like 'TRAINING SAMPLE - training-%' or purpose like 'TRAINING SAMPLE - appointment-%')<>8 then raise exception 'TRAINING SAMPLE appointments were duplicated or missing'; end if;
 if not exists(select 1 from public.appointments where purpose='TRAINING SAMPLE - appointment-pending' and status='Pending') then raise exception 'TRAINING SAMPLE pending appointment missing'; end if;
 if not exists(select 1 from public.appointments where purpose='TRAINING SAMPLE - appointment-rejected' and status='Rejected') then raise exception 'TRAINING SAMPLE rejected appointment missing'; end if;
 if not exists(select 1 from public.appointments where purpose='TRAINING SAMPLE - appointment-cancelled' and status='Cancelled') then raise exception 'TRAINING SAMPLE cancelled appointment missing'; end if;
 if (select count(*) from public.queue_records q join public.appointments a on a.id=q.appointment_id where a.purpose like 'TRAINING SAMPLE - training-%')<>5 then raise exception 'TRAINING SAMPLE queues were duplicated or missing'; end if;
 if not exists(select 1 from public.queue_records q join public.appointments a on a.id=q.appointment_id where a.purpose like 'TRAINING SAMPLE - training-%' and q.status='Completed') then raise exception 'TRAINING SAMPLE completed queue is missing'; end if;
 if (select count(*) from public.notifications where event_key like 'training-sample-announcement-%')<>3 then raise exception 'TRAINING SAMPLE announcements/notifications were duplicated or missing'; end if;
 if not exists(select 1 from public.activity_logs where action='training_sample_announcement_published' and details->>'training_sample'='true') then raise exception 'TRAINING SAMPLE announcement activity is missing'; end if;
 if not exists(select 1 from public.get_booking_calendar((select id from public.departments where code='training-laboratory'),(select id from public.services where code='training-lab-cbc'),date_trunc('month',private.queueease_today())::date) where service_date=private.queueease_today() and time_slot='09:00' and remaining=0 and booked=1) then raise exception 'TRAINING SAMPLE full published slot is missing'; end if;
 if not exists(select 1 from public.get_booking_calendar((select id from public.departments where code='training-laboratory'),(select id from public.services where code='training-lab-cbc'),date_trunc('month',private.queueease_today())::date) where service_date=private.queueease_today()+8 and time_slot is null and not is_published) then raise exception 'TRAINING SAMPLE unpublished schedule is missing'; end if;
 if not exists(select 1 from public.get_booking_calendar((select id from public.departments where code='training-laboratory'),(select id from public.services where code='training-lab-cbc'),date_trunc('month',private.queueease_today())::date) where service_date=private.queueease_today()+9 and time_slot='09:00' and is_published and not is_available) then raise exception 'TRAINING SAMPLE disabled schedule is missing'; end if;
 if not exists(select 1 from public.get_booking_calendar((select id from public.departments where code='training-laboratory'),(select id from public.services where code='training-lab-cbc'),(date_trunc('month',private.queueease_today())+interval '2 months')::date) where service_date=(date_trunc('month',private.queueease_today())+interval '2 months')::date and time_slot is null and is_published and not period_published and not is_open) then raise exception 'TRAINING SAMPLE closed booking period is missing'; end if;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000002',true);
 v:=public.patient_live_queue_snapshot();
 if (select count(*) from jsonb_array_elements(v) q where q->>'department_name' in ('General Medicine','Laboratory Services'))<>2 then raise exception 'Patient with multiple TRAINING SAMPLE queues did not receive separate cards'; end if;
 if not exists(select 1 from jsonb_array_elements(v) q where q->>'department_name'='General Medicine' and (q->>'people_ahead')::integer=1 and q->>'status'='Waiting') then raise exception 'Patient-specific queue position did not reflect FIFO'; end if;
 if not exists(select 1 from jsonb_array_elements(v) q where q->>'department_name'='Laboratory Services' and q->>'status'='Serving' and q->>'currently_serving'=q->>'queue_number') then raise exception 'Department-specific serving queue was not reflected'; end if;
 if v::text ilike '%TRAINING SAMPLE - training-gen-followup%' or v::text ilike '%TRAINING SAMPLE - training-gen-consult%' then raise exception 'Patient queue response exposed appointment purpose'; end if;
 v:=public.public_department_queue_snapshot();
 if not exists(select 1 from jsonb_array_elements(v) d,jsonb_array_elements(d->'services') s where d->>'department_name'='Laboratory Services' and s->>'service_name'='Complete Blood Count' and (s ? 'waiting') and (s ? 'currently_serving')) then raise exception 'Public queue snapshot omitted safe department/service grouping'; end if;
 if v::text ilike '%Fixture Patient%' or v::text ilike '%TRAINING SAMPLE - training-%' or v::text ilike '%@test.invalid%' then raise exception 'Public queue service grouping exposed patient information'; end if;
end $$;




do $$ declare v jsonb; begin
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
 v:=public.admin_portal_snapshot();
 if not exists(select 1 from jsonb_array_elements(v->'departments') d where d->>'code'='training-laboratory' and d->>'description' like 'TRAINING SAMPLE%') then raise exception 'TRAINING SAMPLE department description missing from admin catalog'; end if;
 if not exists(select 1 from jsonb_array_elements(v->'services') s where s->>'code'='training-lab-cbc' and s->>'description' like 'TRAINING SAMPLE%') then raise exception 'TRAINING SAMPLE service description missing from admin catalog'; end if;
 v:=public.get_patient_booking_catalog();
 if not exists(select 1 from jsonb_array_elements(v->'departments') d where d->>'name'='Laboratory Services' and d->>'description' like 'TRAINING SAMPLE%') then raise exception 'TRAINING SAMPLE patient department catalog missing'; end if;
end $$;

