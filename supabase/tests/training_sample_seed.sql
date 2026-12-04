-- Fictional TRAINING / SAMPLE records for the network-disabled disposable database used by run_local_workflow_tests.ps1.
-- Never run this against a hosted project. The caller must explicitly enable the transaction-local guard.
do $$ begin
 if current_setting('queueease.allow_training_seed',true) is distinct from 'on' then
  raise exception 'Training seed requires the explicit local-only queueease.allow_training_seed=on guard';
 end if;
end $$;
begin;

insert into public.departments(code,name,queue_prefix,description,is_active)
values
 ('training-general-medicine','General Medicine','GEN','TRAINING SAMPLE - fictional general outpatient visits.',true),
 ('training-pediatrics','Pediatrics','PED','TRAINING SAMPLE - fictional child health services.',true),
 ('training-obgyn','Obstetrics and Gynecology','OBG','TRAINING SAMPLE - fictional womens health services.',true),
 ('training-dental','Dental Services','DEN','TRAINING SAMPLE - fictional dental outpatient services.',true),
 ('training-laboratory','Laboratory Services','LAB','TRAINING SAMPLE - fictional diagnostic laboratory services.',true),
 ('training-radiology','Radiology and Imaging','RAD','TRAINING SAMPLE - fictional imaging services.',true),
 ('training-ophthalmology','Ophthalmology','OPH','TRAINING SAMPLE - fictional eye care services.',true),
 ('training-minor-surgery','Minor Surgery','SUR','TRAINING SAMPLE - fictional minor surgery outpatient services.',true),
 ('training-pharmacy','Pharmacy','PHA','TRAINING SAMPLE - fictional outpatient pharmacy services.',true)
on conflict(code) do update set name=excluded.name,queue_prefix=excluded.queue_prefix,description=excluded.description,is_active=true,updated_at=now();

with service_seed(department_code,code,name,description) as (values
 ('training-general-medicine','training-gen-consult','General Consultation','TRAINING SAMPLE - fictional general consultation.'),
 ('training-general-medicine','training-gen-followup','Follow-up Consultation','TRAINING SAMPLE - fictional follow-up consultation.'),
 ('training-general-medicine','training-gen-bp','Blood Pressure Assessment','TRAINING SAMPLE - fictional blood pressure check.'),
 ('training-pediatrics','training-ped-consult','Pediatric Consultation','TRAINING SAMPLE - fictional pediatric consultation.'),
 ('training-pediatrics','training-ped-followup','Child Health Follow-up','TRAINING SAMPLE - fictional child health follow-up.'),
 ('training-pediatrics','training-ped-growth','Growth Monitoring','TRAINING SAMPLE - fictional growth monitoring.'),
 ('training-obgyn','training-obg-prenatal','Prenatal Consultation','TRAINING SAMPLE - fictional prenatal consultation.'),
 ('training-obgyn','training-obg-womens','Womens Health Consultation','TRAINING SAMPLE - fictional womens health consultation.'),
 ('training-obgyn','training-obg-followup','OB Follow-up','TRAINING SAMPLE - fictional OB follow-up.'),
 ('training-dental','training-dental-consult','Dental Consultation','TRAINING SAMPLE - fictional dental consultation.'),
 ('training-dental','training-dental-oral','Oral Examination','TRAINING SAMPLE - fictional oral examination.'),
 ('training-dental','training-dental-extraction','Tooth Extraction Assessment','TRAINING SAMPLE - fictional dental assessment.'),
 ('training-laboratory','training-lab-cbc','Complete Blood Count','TRAINING SAMPLE - fictional CBC collection.'),
 ('training-laboratory','training-lab-urinalysis','Urinalysis','TRAINING SAMPLE - fictional urinalysis.'),
 ('training-laboratory','training-lab-chemistry','Blood Chemistry','TRAINING SAMPLE - fictional blood chemistry panel.'),
 ('training-radiology','training-radio-xray','X-ray Request','TRAINING SAMPLE - fictional radiology request.'),
 ('training-radiology','training-radio-ultrasound','Ultrasound Request','TRAINING SAMPLE - fictional ultrasound request.'),
 ('training-ophthalmology','training-eye-exam','Eye Examination','TRAINING SAMPLE - fictional eye examination.'),
 ('training-ophthalmology','training-vision','Vision Assessment','TRAINING SAMPLE - fictional vision assessment.'),
 ('training-minor-surgery','training-surgery-consult','Surgical Consultation','TRAINING SAMPLE - fictional outpatient surgical consultation.'),
 ('training-minor-surgery','training-wound','Wound Assessment','TRAINING SAMPLE - fictional wound assessment.'),
 ('training-minor-surgery','training-postop','Postoperative Follow-up','TRAINING SAMPLE - fictional postoperative follow-up.'),
 ('training-pharmacy','training-pharmacy-review','Medication Review','TRAINING SAMPLE - fictional medication review.'),
 ('training-pharmacy','training-pharmacy-refill','Prescription Refill','TRAINING SAMPLE - fictional prescription refill.'),
 ('training-pharmacy','training-pharmacy-counsel','Medication Counseling','TRAINING SAMPLE - fictional medication counseling.')
)
insert into public.services(department_id,code,name,description,is_active,is_bookable)
select d.id,s.code,s.name,s.description,true,true from service_seed s join public.departments d on d.code=s.department_code
on conflict(code) do update set department_id=excluded.department_id,name=excluded.name,description=excluded.description,is_active=true,is_bookable=true,updated_at=now();

insert into public.booking_periods(period_month,is_published,is_open)
values
 (date_trunc('month',private.queueease_today())::date,true,true),
 ((date_trunc('month',private.queueease_today())+interval '1 month')::date,true,true),
 ((date_trunc('month',private.queueease_today())+interval '2 months')::date,false,false)
on conflict(period_month) do update set is_published=excluded.is_published,is_open=excluded.is_open,updated_at=now();

with service_order as (
 select s.id,s.department_id,row_number() over(partition by s.department_id order by s.code)::integer as n
 from public.services s join public.departments d on d.id=s.department_id where d.code like 'training-%'
), days as (select generate_series(0,14)::integer as offset_day), slots as (
 select time '09:00' + ((so.n-1)*interval '1 hour') as slot,so.*,days.offset_day,false as afternoon from service_order so cross join days
 union all
 select time '13:00' + ((so.n-1)*interval '1 hour'),so.*,days.offset_day,true from service_order so cross join days
)
insert into public.schedules(department_id,service_id,service_date,time_slot,capacity,is_available,is_published)
select department_id,id,private.queueease_today()+offset_day,to_char(slot,'HH24:MI'),
 case when offset_day=0 and not afternoon and n=1 then 1 else 8 end,
 case when offset_day=9 then false else true end,
 case when offset_day=8 then false else true end
from slots
on conflict(department_id,service_date,time_slot) where department_id is not null
 do update set service_id=excluded.service_id,capacity=excluded.capacity,is_available=excluded.is_available,is_published=excluded.is_published;

with service_order as (
 select s.id,s.department_id,row_number() over(partition by s.department_id order by s.code)::integer as n
 from public.services s join public.departments d on d.id=s.department_id where d.code like 'training-%'
)
insert into public.schedules(department_id,service_id,service_date,time_slot,capacity,is_available,is_published)
select department_id,id,(date_trunc('month',private.queueease_today())+interval '2 months')::date,
 to_char(time '09:00'+((n-1)*interval '1 hour'),'HH24:MI'),8,true,true from service_order
on conflict(department_id,service_date,time_slot) where department_id is not null
 do update set service_id=excluded.service_id,capacity=excluded.capacity,is_available=true,is_published=true;

-- These rows use the authenticated fixture identities already created by the local SQL setup.
-- They are labelled and stay inside the disposable database.
insert into public.appointments(user_id,schedule_id,full_name,contact_number,email,purpose,appointment_date,time_slot,status)
select u.id,sc.id,u.full_name,u.contact_number,u.email,'TRAINING SAMPLE - '||d.code||'-'||sv.code,sc.service_date,sc.time_slot,'Confirmed'
from (values
 ('training-general-medicine','training-gen-consult','00000000-0000-4000-8000-000000000003'::uuid),
 ('training-general-medicine','training-gen-followup','00000000-0000-4000-8000-000000000006'::uuid),
 ('training-general-medicine','training-gen-bp','00000000-0000-4000-8000-000000000002'::uuid),
 ('training-laboratory','training-lab-cbc','00000000-0000-4000-8000-000000000002'::uuid),
 ('training-dental','training-dental-consult','00000000-0000-4000-8000-000000000006'::uuid)
) sample(department_code,service_code,user_id)
join public.departments d on d.code=sample.department_code join public.services sv on sv.code=sample.service_code
join lateral (select s.id,s.service_date,s.time_slot from public.schedules s where s.department_id=d.id and s.service_id=sv.id and s.service_date=private.queueease_today() order by s.time_slot limit 1) sc on true
join public.users u on u.id=sample.user_id
where not exists(select 1 from public.appointments a where a.purpose='TRAINING SAMPLE - '||d.code||'-'||sv.code and a.user_id=u.id);

-- Distinct statuses make the training calendar and appointment history useful
-- without creating queues for requests that have not been checked in.
with examples(department_code,service_code,user_id,status,purpose_suffix) as (values
 ('training-pediatrics','training-ped-followup','00000000-0000-4000-8000-000000000002'::uuid,'Pending','pending'),
 ('training-obgyn','training-obg-followup','00000000-0000-4000-8000-000000000003'::uuid,'Rejected','rejected'),
 ('training-dental','training-dental-oral','00000000-0000-4000-8000-000000000006'::uuid,'Cancelled','cancelled')
)
insert into public.appointments(user_id,schedule_id,full_name,contact_number,email,purpose,appointment_date,time_slot,status)
select u.id,sc.id,u.full_name,u.contact_number,u.email,'TRAINING SAMPLE - appointment-'||e.purpose_suffix,sc.service_date,sc.time_slot,e.status
from examples e
join public.departments d on d.code=e.department_code
join public.services sv on sv.code=e.service_code
join public.users u on u.id=e.user_id
join lateral (select s.id,s.service_date,s.time_slot from public.schedules s where s.department_id=d.id and s.service_id=sv.id and s.service_date=private.queueease_today() order by s.time_slot limit 1) sc on true
where not exists(select 1 from public.appointments a where a.purpose='TRAINING SAMPLE - appointment-'||e.purpose_suffix and a.user_id=u.id);

select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
select public.admin_set_checkin_enabled(true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
select public.admin_assign_department_staff('00000000-0000-4000-8000-000000000004',id,true,false,true,true) from public.departments where code like 'training-%';
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000004',true);
do $$ declare a record; begin
 for a in select id from public.appointments where purpose like 'TRAINING SAMPLE - training-%' and status='Confirmed' order by case when purpose like '%training-gen-consult' then 1 when purpose like '%training-gen-followup' then 2 when purpose like '%training-gen-bp' then 3 else 4 end loop
  if not exists(select 1 from public.queue_records q where q.appointment_id=a.id) then perform public.staff_check_in_appointment(a.id); end if;
 end loop;
end $$;
do $$ declare d record; begin
 for d in select id from public.departments where code in ('training-general-medicine','training-laboratory','training-dental') loop
  if not exists(select 1 from public.queue_records q where q.department_id=d.id and q.service_date=private.queueease_today() and q.status='Serving') then perform public.staff_advance_department_queue(d.id); end if;
 end loop;
end $$;

-- A repeatable example for the supported completed-queue state.
do $$ declare v_queue bigint; begin
 select q.id into v_queue from public.queue_records q join public.appointments a on a.id=q.appointment_id
 where a.purpose='TRAINING SAMPLE - training-dental-training-dental-consult' and q.status='Serving' limit 1;
 if v_queue is not null then perform public.staff_set_department_queue_status(v_queue,'Completed'); end if;
end $$;

-- Add one fictional announcement per training patient and one corresponding
-- idempotent audit event. Event keys prevent duplicate notifications on reruns.
select private.write_notification(u.id,'user','announcements','TRAINING SAMPLE - Clinic update',
 'Fictional training announcement: the outpatient training service is open.',
 'training-sample-announcement-'||u.id::text)
from public.users u where u.id in ('00000000-0000-4000-8000-000000000002','00000000-0000-4000-8000-000000000003','00000000-0000-4000-8000-000000000006');
insert into public.activity_logs(actor_id,actor_type,action,entity_type,details)
select '00000000-0000-4000-8000-000000000001','administrator','training_sample_announcement_published','announcement',
 jsonb_build_object('training_sample',true,'title','TRAINING SAMPLE - Clinic update')
where not exists(select 1 from public.activity_logs where actor_type='administrator' and actor_id='00000000-0000-4000-8000-000000000001' and action='training_sample_announcement_published' and details->>'training_sample'='true');

commit;

