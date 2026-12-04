-- Behavioral SQL assertions against only the isolated local Supabase Postgres DB.
do $$ declare v_id bigint; v_count integer; v_num text; v_json jsonb; begin
 if not exists(select 1 from public.queue_records q join public.appointments a on a.id=q.appointment_id join public.schedules s on s.id=a.schedule_id
  where q.queue_number_int=777 and q.service_name='General' and q.status='Completed' and q.department_id is null and q.service_id is null
   and a.status='Completed' and s.department_id is null and s.service_id is null) then raise exception 'historical General queue data changed across the additive migration'; end if;
 -- The check-in flag must fail closed before the admin explicitly enables it.
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000004',true);
 begin perform public.staff_register_walkin(901,'Walk-in Fixture','',''); raise exception 'expected disabled check-in';
 exception when sqlstate '55000' then null; end;
 insert into public.appointments(user_id,schedule_id,full_name,contact_number,email,purpose,appointment_date,time_slot,status)
 select '00000000-0000-4000-8000-000000000003',id,'Fixture Patient Beta','09170000003','qe-patient-b@test.invalid',
        'Check-in disabled assertion',service_date,time_slot,'Confirmed'
 from public.schedules where department_id=901 and time_slot='09:00';
 select id into v_id from public.appointments where purpose='Check-in disabled assertion';
 begin
  perform public.staff_check_in_appointment(v_id);
  raise exception 'expected appointment check-in to fail closed while globally disabled';
 exception when sqlstate '55000' then
  if sqlerrm<>'CHECKIN_DISABLED' then raise; end if;
 end;
 if exists(select 1 from public.queue_records where appointment_id=v_id) then
  raise exception 'disabled check-in created a queue record';
 end if;
 delete from public.system_settings where setting_name='queueease_checkin_enabled';
 begin
  perform public.staff_check_in_appointment(v_id);
  raise exception 'missing check-in setting did not fail closed';
 exception when sqlstate '55000' then
  if sqlerrm<>'CHECKIN_DISABLED' then raise; end if;
 end;
 insert into public.system_settings(setting_name,setting_value)
 values('queueease_checkin_enabled','false')
 on conflict(setting_name) do update set setting_value='false';

 -- Patient cannot self-verify priority, even though the function is executable.
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000003',true);
 begin perform public.admin_verify_patient_priority('00000000-0000-4000-8000-000000000003',901,'PWD'); raise exception 'expected permission denial';
 exception when sqlstate '42501' then null; end;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
 begin perform public.admin_verify_patient_priority('00000000-0000-4000-8000-000000000003',901,null); raise exception 'NULL priority was accepted';
 exception when sqlstate '22023' then null; end;
 begin perform public.admin_assign_department_staff('00000000-0000-4000-8000-000000000003',901,true,true,true,true); raise exception 'patient account was assigned staff permissions';
 exception when sqlstate '23514' then null; end;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000005',true);
 begin perform public.admin_verify_patient_priority('00000000-0000-4000-8000-000000000006',901,'PWD'); raise exception 'expected department-scoped priority denial';
 exception when sqlstate '42501' then null; end;

 -- Missing settings rows must fail instead of reporting a successful update.
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
 begin
  delete from public.system_settings where setting_name='queueease_checkin_enabled';
  perform public.admin_set_checkin_enabled(true);
  raise exception 'expected missing check-in setting failure';
 exception when sqlstate '55000' then null; end;
 begin
  delete from public.system_settings where setting_name='queueease_priority_proof_policy';
  perform public.admin_set_priority_proof_policy('unapproved test policy');
  raise exception 'expected missing proof-policy setting failure';
 exception when sqlstate '55000' then null; end;

 -- Approval changes status and does not create a queue row.
 insert into public.appointments(user_id,schedule_id,full_name,contact_number,email,purpose,appointment_date,time_slot,status)
 select '00000000-0000-4000-8000-000000000003',id,'Fixture Patient Beta','09170000003','qe-patient-b@test.invalid','Approval test',service_date,time_slot,'Pending'
 from public.schedules where department_id=901 and time_slot='09:00';
 select id into v_id from public.appointments where purpose='Approval test';
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
 perform public.admin_decide_appointment(v_id,'Confirmed');
 if exists(select 1 from public.queue_records where appointment_id=v_id) then raise exception 'approval created a queue row'; end if;
 if not exists(select 1 from public.activity_logs where actor_type='administrator' and actor_id='00000000-0000-4000-8000-000000000001' and entity_type='appointment' and entity_id=v_id) then raise exception 'administrator approval attribution/entity missing'; end if;
 insert into public.appointments(user_id,schedule_id,full_name,contact_number,email,purpose,appointment_date,time_slot,status)
 select '00000000-0000-4000-8000-000000000003',id,'Fixture Patient Beta','09170000003','qe-patient-b@test.invalid','Rejection test',service_date,time_slot,'Pending'
 from public.schedules where department_id=901 and time_slot='12:00';
 select id into v_id from public.appointments where purpose='Rejection test';
 perform public.admin_decide_appointment(v_id,'Rejected');
 if (select status from public.appointments where id=v_id)<>'Rejected' or exists(select 1 from public.queue_records where appointment_id=v_id) then raise exception 'rejection did not preserve appointment-only state'; end if;
 if not exists(select 1 from public.notifications where user_id='00000000-0000-4000-8000-000000000003' and category='appointments' and message ilike '%rejected%') then raise exception 'rejection did not notify the appointment owner'; end if;

 -- Capacity endpoint counts Pending/Confirmed only, and rejects the next booking.
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000002',true);
 perform public.book_department_appointment(901,901,(select id from public.schedules where department_id=901 and time_slot='10:00'),'Capacity fixture','');
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000003',true);
 begin perform public.book_department_appointment(901,901,(select id from public.schedules where department_id=901 and time_slot='10:00'),'Should be full',''); raise exception 'expected capacity rejection';
 exception when sqlstate '23514' then null; end;
 -- A Completed historical appointment does not consume future capacity.
 insert into public.appointments(user_id,schedule_id,full_name,contact_number,email,purpose,appointment_date,time_slot,status)
 select '00000000-0000-4000-8000-000000000003',id,'Fixture Patient Beta','09170000003','qe-patient-b@test.invalid','Completed fixture',service_date,time_slot,'Completed'
 from public.schedules where department_id=901 and time_slot='11:00';
 perform public.book_department_appointment(901,901,(select id from public.schedules where department_id=901 and time_slot='11:00'),'Completed does not reserve','');

 -- Enable check-in through the authorized administrator only.
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
 perform public.admin_set_checkin_enabled(true);
 -- Insert a confirmed regular appointment in B and test staff department boundary.
 insert into public.appointments(user_id,schedule_id,full_name,contact_number,email,purpose,appointment_date,time_slot,status)
 select '00000000-0000-4000-8000-000000000003',id,'Fixture Patient Beta','09170000003','qe-patient-b@test.invalid','Wrong department',service_date,time_slot,'Confirmed'
 from public.schedules where department_id=902 and time_slot='09:00';
 select id into v_id from public.appointments where purpose='Wrong department';
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000004',true);
 begin perform public.staff_check_in_appointment(v_id); raise exception 'expected cross-department denial';
 exception when sqlstate '42501' then null; end;
 begin perform public.staff_advance_department_queue(902); raise exception 'expected cross-department queue denial';
 exception when sqlstate '42501' then null; end;

 -- Check-in is duplicate-safe and stores the verified priority snapshot.
 insert into public.appointments(user_id,schedule_id,full_name,contact_number,email,purpose,appointment_date,time_slot,status)
 select '00000000-0000-4000-8000-000000000006',id,'Fixture Patient Gamma','09170000006','qe-patient-c@test.invalid','Regular FIFO fixture',service_date,time_slot,'Confirmed'
 from public.schedules where department_id=901 and time_slot='09:00';
 select id into v_id from public.appointments where purpose='Regular FIFO fixture';
 select id into v_id from public.appointments where purpose='Approval test';
 perform public.staff_check_in_appointment((select id from public.appointments where purpose='Regular FIFO fixture'));
 perform public.staff_check_in_appointment(v_id);
 begin perform public.staff_check_in_appointment(v_id); raise exception 'expected duplicate denial';
 exception when sqlstate '23505' then null; end;
 if not exists(select 1 from public.queue_records where appointment_id=v_id and priority_snapshot='PWD' and checked_in_at is not null) then raise exception 'check-in snapshot missing'; end if;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000003',true);
 begin perform public.cancel_appointment(v_id); raise exception 'legacy cancellation modified a department queue';
 exception when sqlstate '42501' then null; end;
 if (select status from public.appointments where id=v_id)<>'Confirmed' or (select status from public.queue_records where appointment_id=v_id)<>'Waiting' then raise exception 'failed legacy cancellation was not atomic'; end if;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000004',true);
 if not exists(select 1 from public.activity_logs where actor_type='staff' and actor_id='00000000-0000-4000-8000-000000000004' and entity_type='queue_record' and entity_id=(select id from public.queue_records where appointment_id=v_id) and details->>'appointment_id'=v_id::text) then raise exception 'staff check-in activity attribution/entity missing'; end if;

 -- PWD and Senior share priority and retain FIFO; both precede Regular.
 insert into public.appointments(user_id,schedule_id,full_name,contact_number,email,purpose,appointment_date,time_slot,status)
 select '00000000-0000-4000-8000-000000000002',id,'Fixture Patient Alpha','09170000002','qe-patient-a@test.invalid','Senior fixture',service_date,time_slot,'Confirmed'
 from public.schedules where department_id=901 and time_slot='09:00';
 select id into v_id from public.appointments where purpose='Senior fixture';
 perform public.staff_check_in_appointment(v_id);
 select queue_number into v_num from public.queue_records where appointment_id=(select id from public.appointments where purpose='Approval test');
 begin perform public.staff_advance_department_queue(901); raise exception 'check-in permission accidentally granted queue advancement';
 exception when sqlstate '42501' then null; end;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
 perform public.admin_advance_queue();
 if (select status from public.queue_records where appointment_id=(select id from public.appointments where purpose='Approval test'))<>'Waiting' then raise exception 'legacy advance crossed into department queue'; end if;
 begin perform public.admin_set_queue_status((select id from public.queue_records where appointment_id=(select id from public.appointments where purpose='Approval test')),'Skipped'); raise exception 'legacy queue RPC modified a department queue';
 exception when sqlstate '42501' then null; end;
 if (select status from public.queue_records where appointment_id=(select id from public.appointments where purpose='Approval test'))<>'Waiting' then raise exception 'legacy queue RPC changed department queue status'; end if;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000004',true);
 begin perform public.staff_set_department_queue_status((select id from public.queue_records where appointment_id=(select id from public.appointments where purpose='Approval test')),'Skipped'); raise exception 'check-in permission accidentally granted queue status management';
 exception when sqlstate '42501' then null; end;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
 perform public.admin_assign_department_staff('00000000-0000-4000-8000-000000000004',901,true,true,true,true);
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000004',true);
 if public.staff_advance_department_queue(901)<>v_num then raise exception 'PWD/Senior equal-priority FIFO failed'; end if;
  begin perform public.staff_advance_department_queue(901); raise exception 'expected refusal while a department queue is already serving';
  exception when sqlstate '23514' then null; end;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
 begin perform public.admin_set_queue_status((select id from public.queue_records where appointment_id=(select id from public.appointments where purpose='Approval test')),'Skipped'); raise exception 'legacy queue RPC modified a department queue';
 exception when sqlstate '42501' then null; end;
 if (select status from public.queue_records where appointment_id=(select id from public.appointments where purpose='Approval test'))<>'Serving' then raise exception 'legacy queue RPC changed department queue status'; end if;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000004',true);
 perform public.staff_set_department_queue_status((select id from public.queue_records where appointment_id=(select id from public.appointments where purpose='Approval test')),'Completed');
 select queue_number into v_num from public.queue_records where appointment_id=(select id from public.appointments where purpose='Senior fixture');
 if public.staff_advance_department_queue(901)<>v_num then raise exception 'Senior priority did not precede Regular'; end if;

 -- Walk-in can be checked in without an appointment and uses the same department snapshot.
 select (public.staff_register_walkin(901,'Fixture Patient Alpha','09170000002','qe-patient-a@test.invalid')->>'queue_id')::bigint into v_id;
 if not exists(select 1 from public.queue_records where id=v_id and appointment_id is null and priority_snapshot='Regular' and checked_in_at is not null) then raise exception 'unmatched walk-in must receive Regular snapshot'; end if;
 if exists(select 1 from information_schema.columns where table_schema='public' and table_name='walkin_registrations' and column_name='patient_user_id') then raise exception 'walk-in UUID association remains available without identity workflow'; end if;
 if to_regprocedure('public.staff_register_walkin(bigint,text,text,text,uuid)') is not null then raise exception 'walk-in RPC still accepts an unverified patient UUID'; end if;
 if not exists(select 1 from public.activity_logs where actor_type='staff' and actor_id='00000000-0000-4000-8000-000000000004' and action='walkin_registered_and_checked_in' and entity_type='queue_record' and entity_id=v_id) then raise exception 'walk-in activity attribution/entity missing'; end if;

 -- Public responses contain no patient identity fields.
 v_json:=public.public_department_queue_snapshot();
 if to_regprocedure('public.public_department_queue_snapshot()') is null then raise exception 'no-argument public department snapshot is missing from schema'; end if;
 if (select prorettype::regtype::text from pg_proc where oid=to_regprocedure('public.public_department_queue_snapshot()'))<>'jsonb' then raise exception 'public department snapshot return type changed'; end if;
 if not has_function_privilege('anon','public.public_department_queue_snapshot()','execute') or not has_function_privilege('authenticated','public.public_department_queue_snapshot()','execute') then raise exception 'public queue snapshot grants are incorrect'; end if;
 if v_json::text ilike '%Fixture Patient%' or v_json::text ilike '%0917000000%' or v_json::text ilike '%@test.invalid%' then raise exception 'public queue response contains patient data'; end if;
 -- The legacy General snapshot contains only legacy rows.
 v_json:=public.public_queue_snapshot();
 if v_json::text ilike '%Fixture Patient%' or v_json::text ilike '%0917000000%' then raise exception 'legacy public snapshot contains patient data'; end if;
 -- Published calendar is restricted to open periods and published schedules.
 insert into public.schedules(department_id,service_id,service_date,time_slot,capacity,is_available,is_published)
 values(901,901,private.queueease_today(),'13:00',4,true,false);
 if exists(select 1 from public.get_booking_calendar(901,901,date_trunc('month',private.queueease_today())::date) where time_slot='13:00') then raise exception 'calendar exposed an unpublished schedule'; end if;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
 select public.admin_upsert_department_schedule(null,901,901,private.queueease_today()+5,'17:00',3,true) into v_id;
 perform public.admin_set_schedule_published(v_id,true);
 if not exists(select 1 from public.get_booking_calendar(901,901,date_trunc('month',private.queueease_today()+5)::date) where schedule_id=v_id and is_published and capacity=3) then raise exception 'admin schedule creation/publication did not reach the patient calendar'; end if;
 if not exists(select 1 from public.get_booking_calendar(901,901,date_trunc('month',private.queueease_today())::date) where time_slot='10:00' and booked=1 and remaining=0 and is_available) then raise exception 'full published schedule state missing'; end if;
 if not exists(select 1 from public.get_booking_calendar(901,901,date_trunc('month',private.queueease_today())::date) where time_slot is null and not is_published and schedule_id is null and capacity is null) then raise exception 'unpublished date state is not distinguishable'; end if;
 insert into public.schedules(department_id,service_id,service_date,time_slot,capacity,is_available,is_published)
 values(901,901,private.queueease_today(),'14:00',2,false,true);
 if not exists(select 1 from public.get_booking_calendar(901,901,date_trunc('month',private.queueease_today())::date) where time_slot='14:00' and is_published and period_published and is_open and not is_available) then raise exception 'admin-disabled date state is not distinguishable from full capacity'; end if;
 insert into public.schedules(department_id,service_id,service_date,time_slot,capacity,is_available,is_published)
 values(901,901,private.queueease_today()-1,'15:00',2,true,true);
 if exists(select 1 from public.get_booking_calendar(901,901,date_trunc('month',private.queueease_today())::date) where time_slot='15:00') then raise exception 'calendar returned past Manila date'; end if;

 -- Legacy unscoped RPCs and direct schedule reads are no longer executable.
 if has_function_privilege('authenticated','public.book_appointment(date,text,text,text)','execute') then raise exception 'legacy booking RPC remains executable'; end if;
 if has_function_privilege('authenticated','public.get_available_slots(date)','execute') then raise exception 'legacy calendar RPC remains executable'; end if;
 if has_function_privilege('authenticated','public.admin_upsert_schedule(date,text,integer,boolean)','execute') then raise exception 'legacy schedule upsert remains executable'; end if;
 if has_function_privilege('authenticated','public.check_in_appointment(bigint)','execute') then raise exception 'legacy check-in RPC remains executable'; end if;
 if has_table_privilege('authenticated','public.schedules','select') then raise exception 'direct schedule reads remain executable'; end if;
 if has_table_privilege('authenticated','public.queue_records','delete') then raise exception 'clients can delete queue records'; end if;
 if exists(select 1 from public.schedules where service_id is null and department_id is not null) or exists(select 1 from public.schedules where service_id is not null and department_id is null) then raise exception 'schedule department/service pair invariant failed'; end if;
 if exists(select 1 from public.queue_records where service_id is null and department_id is not null) or exists(select 1 from public.queue_records where service_id is not null and department_id is null) then raise exception 'queue department/service pair invariant failed'; end if;
 begin insert into public.schedules(department_id,service_date,time_slot,capacity) values(901,private.queueease_today(),'constraint-fixture',1); raise exception 'schedule department/service pair was accepted'; exception when sqlstate '23514' then null; end;
 begin insert into public.queue_records(appointment_id,queue_number,queue_number_int,service_date,service_name,department_id) values((select id from public.appointments where purpose='Completed fixture'),'BAD-1',9901,private.queueease_today(),'Fixture',901); raise exception 'queue department/service pair was accepted'; exception when sqlstate '23514' then null; end;
 begin insert into public.walkin_registrations(department_id,service_id,full_name,registered_by) values(901,902,'Bad service pair','00000000-0000-4000-8000-000000000004'); raise exception 'walk-in mismatched service/department was accepted'; exception when sqlstate '23503' then null; end;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
 begin perform public.admin_upsert_department_schedule(null,901,902,private.queueease_today(),'16:00',1,true); raise exception 'schedule RPC accepted mismatched department/service'; exception when sqlstate '23514' then null; end;
end $$;
-- Authenticated patients need the same intentionally public-safe calendar
-- projection while signed in; the gateway must not silently fall back locally.
do $$
begin
  if not has_function_privilege('authenticated', 'public.get_booking_calendar(bigint,bigint,date)', 'EXECUTE') then
    raise exception 'authenticated calendar RPC grant missing';
  end if;
end $$;

do $$
declare v jsonb; v_queue_count_before bigint; v_queue_count_after bigint;
begin
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000004',true);
 v:=public.staff_portal_snapshot();
 if jsonb_array_length(v->'departments')<>1 or v#>>'{departments,0,id}'<>'901' then raise exception 'staff snapshot escaped assigned departments'; end if;
 if exists(select 1 from jsonb_array_elements(v->'appointments') a where a->>'department_id'='902') then raise exception 'staff snapshot exposed unassigned appointments'; end if;
 if exists(select 1 from jsonb_array_elements(v->'appointments') a where a->>'status'<>'Confirmed') then raise exception 'staff snapshot exposed an appointment not confirmed for check-in'; end if;
 if has_function_privilege('anon','public.staff_portal_snapshot()','execute') then raise exception 'anonymous staff snapshot grant present'; end if;
 if exists(select 1 from jsonb_array_elements(v->'queues') q where q->>'department_id'<>'901') then raise exception 'staff queue snapshot exposed an unassigned department'; end if;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
 v:=public.admin_portal_snapshot();
 if not exists(select 1 from jsonb_array_elements(v->'appointments') a where a->>'service_name'='Fixture Service Alpha') then raise exception 'admin appointment department/service join missing'; end if;
 if exists(select 1 from jsonb_array_elements(v->'staff') a where a->>'role'<>'staff') then raise exception 'admin staff inventory contains a non-staff role'; end if;
 if exists(select 1 from jsonb_array_elements(v->'staff') a where a->>'active'<>'true') then raise exception 'admin staff inventory contains an inactive account'; end if;
 if exists(select 1 from jsonb_array_elements(v->'staff') a where a->>'id'='00000000-0000-4000-8000-000000000003') then raise exception 'admin staff inventory contains an active patient account'; end if;
 if exists(select 1 from jsonb_array_elements(v->'staff') a where a->>'id'='00000000-0000-4000-8000-000000000008') then raise exception 'admin staff inventory contains an inactive staff account'; end if;
 if not exists(select 1 from jsonb_array_elements(v->'staff') a where a->>'id'='00000000-0000-4000-8000-000000000004' and a->>'role'='staff') then raise exception 'admin staff inventory omitted the active staff account'; end if;
 if not (v ? 'queues') or jsonb_typeof(v->'queues')<>'array' then raise exception 'admin queue snapshot missing or not an array'; end if;
 if (v->'queues')::text ilike '%Fixture Patient%' or (v->'queues')::text ilike '%@test.invalid%' then raise exception 'admin queue snapshot includes unnecessary patient information'; end if;
 if has_function_privilege('anon','public.admin_portal_snapshot()','execute') then raise exception 'anonymous admin snapshot grant present'; end if;
 select count(*) into v_queue_count_before from public.queue_records;
 v:=public.admin_hospital_queue_snapshot();
 select count(*) into v_queue_count_after from public.queue_records;
 if v_queue_count_after<>v_queue_count_before then raise exception 'hospital queue snapshot changed queue records'; end if;
 if v->>'service_date'<>private.queueease_today()::text then raise exception 'hospital queue snapshot did not use the Manila business date'; end if;
 if not exists(select 1 from jsonb_array_elements(v->'queues') q
   where q->>'queue_number'=(select qr.queue_number from public.queue_records qr join public.appointments ap on ap.id=qr.appointment_id where ap.purpose='Approval test')
     and q->>'department_name'='Fixture Department Alpha' and q->>'patient_name'='Fixture Patient Beta'
     and q->>'service_name'='Fixture Service Alpha' and q->>'priority'='PWD'
     and q->>'status'='Completed' and nullif(q->>'checked_in_at','') is not null) then
   raise exception 'hospital queue snapshot omitted queue detail fields';
 end if;
 if exists(select 1 from jsonb_array_elements(v->'queues') q where q->>'queue_number'='Q-777') then
   raise exception 'hospital queue snapshot exposed a legacy queue row with no department';
 end if;
 if exists(select 1 from jsonb_array_elements(v->'queues') q where q->>'department_name'='Inactive Fixture Department') then
   raise exception 'hospital queue snapshot exposed a row from an inactive department';
 end if;
 if v::text ilike '%@test.invalid%' or v::text ilike '%091700000%' then
   raise exception 'hospital queue snapshot exposed patient contact details';
 end if;
 if has_function_privilege('anon','public.admin_hospital_queue_snapshot()','execute') then
   raise exception 'anonymous role can execute the identity-bearing hospital queue snapshot';
 end if;
 v:=public.public_queue_snapshot();
 if jsonb_array_length(v->'departments')<>2 then raise exception 'legacy public queue snapshot did not include every active department'; end if;
 if v::text ilike '%Fixture Patient%' or v::text ilike '%@test.invalid%' then raise exception 'public queue snapshot includes patient identity'; end if;
end $$;
do $$
declare v jsonb; v_queue bigint; v_cancelled_invitation uuid; v_staff_appt bigint; v_staff_invitation uuid;
begin
 select id into v_staff_invitation from public.staff_invitation_requests where email='new-staff@test.invalid';
 if v_staff_invitation is null then raise exception 'staff invitation fixture was not persisted by setup'; end if;
 select id into v_queue from public.queue_records where appointment_id=(select id from public.appointments where purpose='Approval test');
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000003',true);
 v:=public.patient_live_queue_snapshot();
 if jsonb_array_length(v)<>1 or (v->0->>'queue_id')::bigint<>v_queue then raise exception 'patient live queue did not restrict results to the authenticated owner'; end if;
 if v::text ilike '%Fixture Patient Alpha%' or v::text ilike '%0917000000%' or v::text ilike '%@test.invalid%' then raise exception 'patient live queue response contains another patient identity'; end if;
 if not (v->0 ? 'currently_serving' and v->0 ? 'people_ahead' and v->0 ? 'department_name' and v->0 ? 'service_name' and v->0 ? 'updated_at') then raise exception 'patient live queue projection is incomplete'; end if;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000002',true);
 v:=public.patient_live_queue_snapshot();
 if jsonb_array_length(v)<>1 or (v->0->>'queue_id')::bigint=v_queue then raise exception 'patient live queue exposed a different patient queue record'; end if;
 if has_function_privilege('anon','public.patient_live_queue_snapshot()','execute') then raise exception 'anonymous patient queue snapshot grant present'; end if;
 begin perform public.admin_set_staff_account_active('00000000-0000-4000-8000-000000000004',false); raise exception 'patient deactivated a staff account';
 exception when sqlstate '42501' then null; end;
 begin perform public.admin_staff_accounts(); raise exception 'patient read the staff inventory';
 exception when sqlstate '42501' then null; end;
 begin perform public.admin_portal_snapshot(); raise exception 'patient read the administrator snapshot';
 exception when sqlstate '42501' then null; end;
 begin perform public.admin_hospital_queue_snapshot(); raise exception 'patient read the administrator hospital queue snapshot';
 exception when sqlstate '42501' then null; end;
 begin perform public.admin_stage_staff_invitation('Unauthorized Fixture','unauthorized-staff@test.invalid','09170000010',901,false,false,false); raise exception 'patient staged a staff invitation';
 exception when sqlstate '42501' then null; end;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
 if not exists(
   select 1 from pg_catalog.pg_constraint c
   join pg_catalog.pg_attribute a on a.attrelid=c.conrelid and a.attnum=c.conkey[1]
   where c.contype='f' and c.conrelid='public.staff_department_assignments'::regclass
     and c.confrelid='public.users'::regclass and pg_catalog.cardinality(c.conkey)=1
     and a.attname='user_id' and c.confdeltype='r'
 ) then raise exception 'staff assignment user foreign key is not restrictive'; end if;
 v_cancelled_invitation:=public.admin_stage_staff_invitation(
   'Cancelled Staff Fixture','cancelled-staff@test.invalid','09170000008',901,false,false,false);
 perform public.admin_cancel_staff_invitation(v_cancelled_invitation);
 if not exists(select 1 from public.staff_invitation_requests where id=v_cancelled_invitation and status='cancelled' and auth_user_id is null and invited_at is null and activated_at is null) then
   raise exception 'cancelling an unsent invitation produced an inconsistent invitation record';
 end if;
 v:=public.admin_staff_accounts();
 if not exists(select 1 from jsonb_array_elements(v) a where a->>'id'='00000000-0000-4000-8000-000000000004' and a->>'role'='staff' and a->>'is_active'='true') then raise exception 'admin staff account inventory is incomplete'; end if;
 if exists(select 1 from jsonb_array_elements(v) a where a->>'id'='00000000-0000-4000-8000-000000000002' or a->>'role'='user') then raise exception 'staff inventory exposed existing patient accounts'; end if;
 if not exists(select 1 from jsonb_array_elements(v) a where a->>'id'='00000000-0000-4000-8000-000000000007' and a->>'account_type'='staff' and a->>'account_status'='Active') then raise exception 'accepted staff account is not shown as active'; end if;
 if (select role from public.users where id='00000000-0000-4000-8000-000000000007')<>'staff'
    or not exists(select 1 from public.staff_department_assignments where user_id='00000000-0000-4000-8000-000000000007' and department_id=901 and is_active and can_check_in and can_manage_queue and not can_verify_priority) then
   raise exception 'staff invitation did not atomically provision the role and department permissions';
 end if;
 -- Reprocessing an activated invitation is idempotent and must not duplicate
 -- its department assignment or alter the preserved invitation row.
 perform set_config('request.jwt.claims','{"role":"service_role"}',true);
 perform public.admin_process_staff_invitation(
   v_staff_invitation,
   '00000000-0000-4000-8000-000000000007',
   '00000000-0000-4000-8000-000000000001');
 if (select count(*) from public.staff_department_assignments where user_id='00000000-0000-4000-8000-000000000007' and department_id=901)<>1
    or not exists(select 1 from public.staff_invitation_requests where id=v_staff_invitation and status='activated' and auth_user_id='00000000-0000-4000-8000-000000000007') then
   raise exception 'retry duplicated assignment or changed invitation history';
 end if;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
 if has_function_privilege('anon','public.admin_staff_accounts()','execute') or has_function_privilege('anon','public.admin_set_staff_account_active(uuid,boolean)','execute') then raise exception 'anonymous staff account operation is executable'; end if;
 if has_function_privilege('authenticated','public.admin_set_staff_role(uuid,boolean)','execute') then raise exception 'authenticated users can still promote existing patient accounts'; end if;
 -- Normal deactivation preserves the identity, invitation, and assignment,
 -- while disabling the assignment. A hard Auth deletion must fail atomically.
 perform public.admin_set_staff_account_active('00000000-0000-4000-8000-000000000007',false);
 if (select is_active from public.users where id='00000000-0000-4000-8000-000000000007')
    or (select is_active from public.staff_department_assignments where user_id='00000000-0000-4000-8000-000000000007' and department_id=901) then
   raise exception 'deactivation did not suspend the invited staff account and assignment';
 end if;
 begin
   delete from auth.users where id='00000000-0000-4000-8000-000000000007';
   raise exception 'hard deletion of an invitation-linked staff identity unexpectedly succeeded';
 exception when foreign_key_violation then null;
 end;
 if not exists(select 1 from auth.users where id='00000000-0000-4000-8000-000000000007')
    or not exists(select 1 from public.users where id='00000000-0000-4000-8000-000000000007' and role='staff' and not is_active)
    or not exists(select 1 from public.staff_invitation_requests where id=v_staff_invitation and status='activated' and auth_user_id='00000000-0000-4000-8000-000000000007')
    or not exists(select 1 from public.staff_department_assignments where user_id='00000000-0000-4000-8000-000000000007' and department_id=901 and not is_active) then
   raise exception 'failed hard deletion did not preserve identity, invitation, and assignment history';
 end if;
 -- Exercise the existing account-deletion trigger. A restricted deletion must
 -- roll back its attempted appointment/queue/notification/activity changes.
 insert into public.appointments(user_id,schedule_id,full_name,contact_number,email,purpose,notes,appointment_date,time_slot,status)
 select '00000000-0000-4000-8000-000000000004',s.id,'Fixture Staff A','09170000004',
        'qe-staff-a@test.invalid','Staff deletion preservation fixture','',s.service_date,s.time_slot,'Confirmed'
 from public.schedules s where s.department_id=901 order by s.id limit 1
 returning id into v_staff_appt;
 if v_staff_appt is null then raise exception 'staff deletion fixture schedule was unavailable'; end if;
 insert into public.queue_records(appointment_id,queue_number,queue_number_int,service_date,service_name,status,department_id,service_id)
 select v_staff_appt,'FIX-99999',99999,s.service_date,'Fixture Service Alpha','Waiting',901,901
 from public.schedules s where s.id=(select schedule_id from public.appointments where id=v_staff_appt);
 insert into public.notifications(user_id,recipient_role,category,title,message,event_key)
 values('00000000-0000-4000-8000-000000000004','user','system','Deletion rollback fixture','Must survive rejected account deletion','staff-delete-rollback-fixture');
 insert into public.activity_logs(actor_type,actor_id,action,entity_type,entity_id,details)
 values('user','00000000-0000-4000-8000-000000000004','staff_delete_rollback_fixture','appointment',v_staff_appt,'{}'::jsonb);
 perform public.admin_set_staff_account_active('00000000-0000-4000-8000-000000000004',false);
 if (select is_active from public.users where id='00000000-0000-4000-8000-000000000004') then raise exception 'staff deactivation did not disable the account'; end if;
 if not exists(select 1 from public.staff_department_assignments where user_id='00000000-0000-4000-8000-000000000004' and department_id=901 and not is_active) then raise exception 'staff deactivation did not preserve and suspend its assignment'; end if;
 perform public.admin_set_staff_account_active('00000000-0000-4000-8000-000000000004',true);
 if not (select is_active from public.users where id='00000000-0000-4000-8000-000000000004') or (select is_active from public.staff_department_assignments where user_id='00000000-0000-4000-8000-000000000004' and department_id=901) then raise exception 'reactivation unexpectedly restored department access'; end if;
 begin
   delete from auth.users where id='00000000-0000-4000-8000-000000000004';
   raise exception 'hard deletion of an existing assigned staff identity unexpectedly succeeded';
 exception when foreign_key_violation or insufficient_privilege then null;
 end;
 if not exists(select 1 from auth.users where id='00000000-0000-4000-8000-000000000004')
    or not exists(select 1 from public.users where id='00000000-0000-4000-8000-000000000004' and role='staff' and is_active)
    or not exists(select 1 from public.staff_department_assignments where user_id='00000000-0000-4000-8000-000000000004' and department_id=901 and not is_active)
    or not exists(select 1 from public.appointments where id=v_staff_appt and user_id='00000000-0000-4000-8000-000000000004' and full_name='Fixture Staff A' and status='Confirmed' and purpose='Staff deletion preservation fixture')
    or not exists(select 1 from public.queue_records where appointment_id=v_staff_appt and status='Waiting')
    or not exists(select 1 from public.notifications where event_key='staff-delete-rollback-fixture' and user_id='00000000-0000-4000-8000-000000000004')
    or not exists(select 1 from public.activity_logs where action='staff_delete_rollback_fixture' and actor_id='00000000-0000-4000-8000-000000000004') then
   raise exception 'assignment deletion policy did not preserve the existing staff account and assignment';
 end if;
 begin perform public.admin_set_staff_role('00000000-0000-4000-8000-000000000002',true); raise exception 'existing patient was converted to staff';
 exception when sqlstate '42501' then null; end;
 if (select role from public.users where id='00000000-0000-4000-8000-000000000002')<>'user' then raise exception 'existing patient role changed'; end if;
 begin perform public.admin_set_staff_role('00000000-0000-4000-8000-000000000005',false); raise exception 'staff role removal changed staff into a patient account';
 exception when sqlstate '23514' then null; end;
 if (select role from public.users where id='00000000-0000-4000-8000-000000000005')<>'staff' then raise exception 'staff account role changed outside invitation/deactivation workflow'; end if;
 if (select count(*) from public.activity_logs where actor_id='00000000-0000-4000-8000-000000000001' and action in ('staff_account_deactivated','staff_account_activated'))<2 then raise exception 'staff account activation/deactivation was not audited'; end if;
end $$;
do $$
declare v jsonb; v_own bigint; v_other bigint;
begin
 select id into v_own from public.appointments where user_id='00000000-0000-4000-8000-000000000003' and purpose='Wrong department';
 select id into v_other from public.appointments where user_id='00000000-0000-4000-8000-000000000002' order by id limit 1;
 if v_own is null or v_other is null then raise exception 'patient history fixtures are incomplete'; end if;
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000003',true);
 v:=public.patient_appointment_history();
 if not exists(select 1 from jsonb_array_elements(v) item where (item->>'id')::bigint=v_own) then raise exception 'patient history omitted an owned appointment'; end if;
 if exists(select 1 from jsonb_array_elements(v) item join public.appointments a on a.id=(item->>'id')::bigint where a.user_id<>'00000000-0000-4000-8000-000000000003') then raise exception 'patient history exposed another patient appointment'; end if;
 if exists(select 1 from jsonb_array_elements(v) item where (item->>'id')::bigint=v_other) then raise exception 'patient history returned a different account appointment'; end if;
 if not exists(select 1 from jsonb_array_elements(v) item where (item->>'id')::bigint=v_own and item->>'department_name'='Fixture Department Beta' and item->>'service_name'='Fixture Service Beta') then raise exception 'patient history did not preserve existing department/service relationships'; end if;
 if has_function_privilege('anon','public.patient_appointment_history()','execute') then raise exception 'anonymous patient appointment history grant present'; end if;
end $$;

-- The production column is NOT NULL. Relax it only in this disposable SQL
-- test database to verify that the RPC still fails closed if legacy data is NULL.
do $$
declare v_id bigint;
begin
 select id into v_id from public.appointments where purpose='Check-in disabled assertion';
 alter table public.system_settings alter column setting_value drop not null;
 update public.system_settings set setting_value=null where setting_name='queueease_checkin_enabled';
 begin
  perform public.staff_check_in_appointment(v_id);
  raise exception 'NULL check-in setting did not fail closed';
 exception when sqlstate '55000' then
  if sqlerrm<>'CHECKIN_DISABLED' then raise; end if;
 end;
 update public.system_settings set setting_value='false' where setting_name='queueease_checkin_enabled';
 alter table public.system_settings alter column setting_value set not null;
end $$;

do $$
declare v_assignment public.staff_department_assignments%rowtype;
begin
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
 perform public.admin_assign_department_staff('00000000-0000-4000-8000-000000000004',901,null,null,null,null);
 select * into v_assignment from public.staff_department_assignments
  where user_id='00000000-0000-4000-8000-000000000004' and department_id=901;
 if not found or v_assignment.can_check_in or v_assignment.can_verify_priority
    or v_assignment.can_manage_queue or not v_assignment.is_active then
   raise exception 'assignment null defaults no longer match production behavior';
 end if;
 if not exists(select 1 from public.activity_logs
   where actor_id='00000000-0000-4000-8000-000000000001'
     and action='staff_department_assignment_updated'
     and details->'after' @> '{"can_check_in":false,"can_verify_priority":false,"can_manage_queue":false,"active":true}'::jsonb) then
   raise exception 'assignment audit did not record the resolved backward-compatible defaults';
 end if;
end $$;

do $$
declare v_date date; v_schedule_id bigint; v_appointment_id bigint;
begin
 perform set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
 perform public.admin_set_checkin_enabled(true);
 foreach v_date in array array[private.queueease_today()-1,private.queueease_today()+1] loop
  insert into public.schedules(service_date,time_slot,capacity,is_available,department_id,service_id)
   values(v_date,'date-check-'||v_date::text,5,true,901,901) returning id into v_schedule_id;
  insert into public.appointments(user_id,schedule_id,full_name,contact_number,email,purpose,appointment_date,time_slot,status)
   values('00000000-0000-4000-8000-000000000003',v_schedule_id,'Fixture Patient Beta','09170000003',
     'qe-patient-b@test.invalid','Check-in date mismatch '||v_date::text,v_date,'date-check-'||v_date::text,'Confirmed')
   returning id into v_appointment_id;
  begin
   perform public.staff_check_in_appointment(v_appointment_id);
   raise exception 'appointment outside the Manila business date was checked in';
  exception when sqlstate '23514' then
   if sqlerrm<>'CHECKIN_DATE_MISMATCH' then raise; end if;
  end;
  if exists(select 1 from public.queue_records where appointment_id=v_appointment_id) then
   raise exception 'date-mismatched appointment created a queue record';
  end if;
 end loop;
end $$;



