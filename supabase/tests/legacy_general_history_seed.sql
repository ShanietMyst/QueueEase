-- Seed one historical General appointment/queue between migration 6 and the
-- new department migration to prove additive preservation across that boundary.
with s as (
  insert into public.schedules(service_date,time_slot,capacity,is_available,is_published)
  values(private.queueease_today(),'07:00',1,true,false)
  returning id,service_date,time_slot
), a as (
  insert into public.appointments(user_id,schedule_id,full_name,contact_number,email,purpose,appointment_date,time_slot,status)
  select null,s.id,'Legacy History Fixture','', 'legacy-history@test.invalid','Historical General fixture',s.service_date,s.time_slot,'Completed'
  from s returning id,schedule_id
)
insert into public.queue_records(appointment_id,queue_number,queue_number_int,service_date,service_name,queue_date,status)
select a.id,'Q-777',777,s.service_date,'General',s.service_date,'Completed'
from a join s on s.id=a.schedule_id;

