-- Fixtures for the local-only workflow assertions. IDs are test constants.
begin;
insert into auth.users(id,aud,role,email,raw_user_meta_data,created_at,updated_at)
values
 ('00000000-0000-4000-8000-000000000001','authenticated','authenticated','qe-admin@test.invalid','{"full_name":"Test Administrator","contact_number":"09170000001"}',now(),now()),
 ('00000000-0000-4000-8000-000000000002','authenticated','authenticated','qe-patient-a@test.invalid','{"full_name":"Fixture Patient Alpha","contact_number":"09170000002"}',now(),now()),
 ('00000000-0000-4000-8000-000000000003','authenticated','authenticated','qe-patient-b@test.invalid','{"full_name":"Fixture Patient Beta","contact_number":"09170000003"}',now(),now()),
 ('00000000-0000-4000-8000-000000000004','authenticated','authenticated','qe-staff-a@test.invalid','{"full_name":"Fixture Staff A","contact_number":"09170000004"}',now(),now()),
 ('00000000-0000-4000-8000-000000000005','authenticated','authenticated','qe-staff-b@test.invalid','{"full_name":"Fixture Staff B","contact_number":"09170000005"}',now(),now()),
 ('00000000-0000-4000-8000-000000000006','authenticated','authenticated','qe-patient-c@test.invalid','{"full_name":"Fixture Patient Gamma","contact_number":"09170000006"}',now(),now()),
 ('00000000-0000-4000-8000-000000000008','authenticated','authenticated','qe-inactive-staff@test.invalid','{"full_name":"Inactive Staff Fixture","contact_number":"09170000008"}',now(),now());
update public.users set role='admin' where id='00000000-0000-4000-8000-000000000001';
insert into public.administrators(id,is_active) values('00000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
-- Test-only staff fixtures; production provisioning uses the invitation RPCs.
update public.users set role='staff' where id in
 ('00000000-0000-4000-8000-000000000004','00000000-0000-4000-8000-000000000005','00000000-0000-4000-8000-000000000008');
update public.users set is_active=false where id='00000000-0000-4000-8000-000000000008';
insert into public.departments(id,code,name,queue_prefix,is_active)
overriding system value values
 (901,'test-a','Fixture Department Alpha','A',true),
 (902,'test-b','Fixture Department Beta','B',true),
 (903,'test-c','Inactive Fixture Department','C',false);
select set_config('queueease.test_staff_invitation_id',public.admin_stage_staff_invitation(
 'New Staff Fixture','new-staff@test.invalid','09170000007',901,true,false,true)::text,true);
select set_config('request.jwt.claims','{"role":"service_role"}',true);
select set_config('queueease.test_staff_claim',public.admin_claim_staff_invitation(
 current_setting('queueease.test_staff_invitation_id')::uuid,'00000000-0000-4000-8000-000000000001')->>'claim_token',true);
insert into auth.users(id,aud,role,email,raw_user_meta_data,invited_at,created_at,updated_at)
values('00000000-0000-4000-8000-000000000007','authenticated','authenticated','new-staff@test.invalid',
 jsonb_build_object('full_name','New Staff Fixture','contact_number','09170000007',
   'queueease_staff_invitation_id',current_setting('queueease.test_staff_invitation_id'),
   'queueease_staff_claim_token',current_setting('queueease.test_staff_claim')),
 now(),now(),now());
-- The Auth user-created trigger atomically records the invited identity and
-- leaves its profile inactive; no separate status-mark RPC is needed.
do $$ begin
 if not exists(select 1 from public.staff_invitation_requests where id=current_setting('queueease.test_staff_invitation_id')::uuid and status='invited' and auth_user_id='00000000-0000-4000-8000-000000000007' and invited_at is not null and activated_at is null)
    or not exists(select 1 from public.users where id='00000000-0000-4000-8000-000000000007' and role='user' and not is_active)
    or exists(select 1 from public.staff_department_assignments where user_id='00000000-0000-4000-8000-000000000007') then
   raise exception 'pending staff invitation was partially activated before processing';
 end if;
end $$;
select public.admin_process_staff_invitation(current_setting('queueease.test_staff_invitation_id')::uuid,
 '00000000-0000-4000-8000-000000000007','00000000-0000-4000-8000-000000000001');
do $$ begin
 if not exists(select 1 from public.users where id='00000000-0000-4000-8000-000000000007' and role='user' and not is_active)
    or exists(select 1 from public.staff_department_assignments where user_id='00000000-0000-4000-8000-000000000007') then
   raise exception 'invited account gained access before acceptance';
 end if;
end $$;
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000007',true);
do $$ begin
 begin perform public.patient_live_queue_snapshot(); raise exception 'pending identity accessed patient queue';
 exception when sqlstate '42501' then null; end;
 begin perform public.staff_portal_snapshot(); raise exception 'pending identity accessed staff portal';
 exception when sqlstate '42501' then null; end;
end $$;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
-- Confirming email alone is insufficient; the Auth password update completes
-- the acceptance predicate and activates role + assignment in the same tx.
update auth.users set email_confirmed_at=now() where id='00000000-0000-4000-8000-000000000007';
do $$ begin
 if exists(select 1 from public.users where id='00000000-0000-4000-8000-000000000007' and (role<>'user' or is_active))
    or exists(select 1 from public.staff_department_assignments where user_id='00000000-0000-4000-8000-000000000007') then
   raise exception 'email confirmation without password activated staff';
 end if;
end $$;
update auth.users set encrypted_password='local-test-password-hash' where id='00000000-0000-4000-8000-000000000007';
-- State-level send/cancel race assertions: an active claim blocks cancellation;
-- releasing the claim returns the row to pending for a fresh safe retry.
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000000001"}',true);
select set_config('queueease.cancel_race_invitation',public.admin_stage_staff_invitation(
 'Race Fixture','race-staff@test.invalid','09170000008',901,false,false,false)::text,true);
select set_config('request.jwt.claims','{"role":"service_role"}',true);
select set_config('queueease.cancel_race_token',public.admin_claim_staff_invitation(
 current_setting('queueease.cancel_race_invitation')::uuid,'00000000-0000-4000-8000-000000000001')->>'claim_token',true);
select set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000000001"}',true);
do $$ begin
 begin perform public.admin_cancel_staff_invitation(current_setting('queueease.cancel_race_invitation')::uuid); raise exception 'cancelled a claimed send';
 exception when sqlstate '23514' then null; end;
end $$;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
select public.admin_release_staff_invitation_claim(current_setting('queueease.cancel_race_invitation')::uuid,
 current_setting('queueease.cancel_race_token')::uuid,'00000000-0000-4000-8000-000000000001');
select set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000000001"}',true);
select public.admin_cancel_staff_invitation(current_setting('queueease.cancel_race_invitation')::uuid);
select set_config('request.jwt.claims','{"role":"service_role"}',true);
do $$ begin
 begin perform public.admin_claim_staff_invitation(current_setting('queueease.cancel_race_invitation')::uuid,'00000000-0000-4000-8000-000000000001'); raise exception 'claimed a cancelled invitation';
 exception when sqlstate '23514' then null; end;
end $$;
-- A separate pending request is used by the runner's two-session PostgreSQL
-- claim/cancel race test. It resolves the fixture by this unique test email.
select set_config('request.jwt.claim.sub','00000000-0000-4000-8000-000000000001',true);
select set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000000001"}',true);
select public.admin_stage_staff_invitation(
 'Concurrent Race Fixture','simultaneous-race-staff@test.invalid','09170000009',901,false,false,false);
insert into public.services(id,department_id,code,name,is_active,is_bookable)
overriding system value values
 (901,901,'test-service-a','Fixture Service Alpha',true,true),
 (902,902,'test-service-b','Fixture Service Beta',true,true),
 (903,903,'test-service-c','Inactive Fixture Service',true,false);
insert into public.walkin_registrations(id,department_id,service_id,full_name,contact_number,email,registered_by)
overriding system value values
 (903,903,903,'Inactive Department Queue Fixture','','','00000000-0000-4000-8000-000000000001');
insert into public.queue_records(appointment_id,walkin_id,queue_number,queue_number_int,service_date,service_name,status,
 department_id,service_id,checked_in_at,priority_snapshot)
values(null,903,'C-001',1,private.queueease_today(),'Inactive Fixture Service','Waiting',903,903,now(),'Regular');
select public.admin_assign_department_staff('00000000-0000-4000-8000-000000000004',901,true,true,false,true);
select public.admin_assign_department_staff('00000000-0000-4000-8000-000000000005',902,true,true,false,true);
select public.admin_set_priority_proof_policy('LOCAL TEST ONLY; NOT A HOSPITAL POLICY');
select public.admin_verify_patient_priority('00000000-0000-4000-8000-000000000002',901,'Senior');
select public.admin_verify_patient_priority('00000000-0000-4000-8000-000000000003',901,'PWD');
insert into public.booking_periods(period_month,is_published,is_open)
values(date_trunc('month',private.queueease_today())::date,true,true)
on conflict(period_month) do update set is_published=true,is_open=true;
insert into public.schedules(department_id,service_id,service_date,time_slot,capacity,is_available,is_published)
values
 (901,901,private.queueease_today(),'09:00',2,true,true),
 (901,901,private.queueease_today(),'10:00',1,true,true),
 (901,901,private.queueease_today(),'11:00',1,true,true),
 (901,901,private.queueease_today(),'12:00',1,true,true),
 (902,902,private.queueease_today(),'09:00',2,true,true);
insert into public.schedules(service_date,time_slot,capacity,is_available,is_published)
values(private.queueease_today(),'08:00',1,true,true);
commit;
