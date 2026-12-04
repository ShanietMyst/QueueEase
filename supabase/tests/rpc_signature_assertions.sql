do $$
declare
  required text[] := array[
    'public.get_patient_booking_catalog()',
    'public.get_booking_calendar(bigint,bigint,date)',
    'public.book_department_appointment(bigint,bigint,bigint,text,text)',
    'public.cancel_appointment(bigint)',
    'public.admin_decide_appointment(bigint,text)',
    'public.admin_upsert_department_details(bigint,text,text,text,boolean,text)',
    'public.admin_upsert_service_details(bigint,bigint,text,text,boolean,boolean,text)',
    'public.admin_upsert_department_schedule(bigint,bigint,bigint,date,text,integer,boolean)',
    'public.admin_set_schedule_published(bigint,boolean)',
    'public.admin_set_booking_period(date,boolean,boolean)',
    'public.admin_assign_department_staff(uuid,bigint,boolean,boolean,boolean,boolean)',
    'public.admin_set_staff_role(uuid,boolean)',
    'public.admin_set_staff_account_active(uuid,boolean)',
    'public.admin_staff_accounts()',
    'public.admin_stage_staff_invitation(text,text,text,bigint,boolean,boolean,boolean)',
    'public.admin_staff_invitation_details(uuid)',
    'public.admin_cancel_staff_invitation(uuid)',
    'public.admin_claim_staff_invitation(uuid,uuid)',
    'public.admin_release_staff_invitation_claim(uuid,uuid,uuid)',
    'public.admin_process_staff_invitation(uuid,uuid,uuid)',
    'public.admin_set_checkin_enabled(boolean)',
    'public.admin_verify_patient_priority(uuid,bigint,text)',
    'public.admin_set_priority_proof_policy(text)',
    'public.admin_publish_announcement(text,text)',
    'public.admin_portal_snapshot()',
    'public.admin_hospital_queue_snapshot()',
    'public.staff_portal_snapshot()',
    'public.staff_check_in_appointment(bigint)',
    'public.staff_register_walkin(bigint,text,text,text)',
    'public.staff_advance_department_queue(bigint)',
    'public.staff_set_department_queue_status(bigint,text)',
    'public.patient_live_queue_snapshot()',
    'public.patient_appointment_history()',
    'public.public_department_queue_snapshot()',
    'public.public_queue_snapshot()'
  ];
  missing text;
begin
  select requested into missing
  from unnest(required) as requested
  where pg_catalog.to_regprocedure(requested) is null
  limit 1;
  if missing is not null then
    raise exception 'Frontend RPC signature missing from local chain: %', missing;
  end if;
  if not has_function_privilege('anon','public.public_department_queue_snapshot()','EXECUTE')
     or not has_function_privilege('anon','public.public_queue_snapshot()','EXECUTE') then
    raise exception 'Public queue RPC grants are missing.';
  end if;
  if has_function_privilege('anon','public.admin_portal_snapshot()','EXECUTE')
     or has_function_privilege('anon','public.admin_hospital_queue_snapshot()','EXECUTE')
     or has_function_privilege('anon','public.staff_portal_snapshot()','EXECUTE')
     or has_function_privilege('anon','public.patient_live_queue_snapshot()','EXECUTE')
     or has_function_privilege('anon','public.patient_appointment_history()','EXECUTE')
     or has_function_privilege('anon','public.admin_staff_accounts()','EXECUTE')
     or has_function_privilege('anon','public.admin_set_staff_account_active(uuid,boolean)','EXECUTE') then
    raise exception 'A private portal snapshot is executable by anonymous users.';
  end if;
  if not has_function_privilege('authenticated','public.admin_hospital_queue_snapshot()','EXECUTE') then
    raise exception 'Authenticated administrator queue snapshot grant is missing.';
  end if;
  if has_function_privilege('authenticated','public.admin_set_staff_role(uuid,boolean)','EXECUTE')
     or has_function_privilege('anon','public.admin_set_staff_role(uuid,boolean)','EXECUTE')
     or has_function_privilege('service_role','public.admin_set_staff_role(uuid,boolean)','EXECUTE')
     or exists (
       select 1 from pg_catalog.pg_proc p
       cross join lateral aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) acl
       where p.oid='public.admin_set_staff_role(uuid,boolean)'::regprocedure
         and acl.grantee=0 and acl.privilege_type='EXECUTE'
     )
     or has_function_privilege('service_role','public.admin_staff_accounts()','EXECUTE')
     or has_function_privilege('service_role','public.admin_stage_staff_invitation(text,text,text,bigint,boolean,boolean,boolean)','EXECUTE')
     or has_function_privilege('service_role','public.admin_staff_invitation_details(uuid)','EXECUTE')
     or has_function_privilege('service_role','public.admin_cancel_staff_invitation(uuid)','EXECUTE')
     or has_function_privilege('service_role','public.admin_assign_department_staff(uuid,bigint,boolean,boolean,boolean,boolean)','EXECUTE')
     or has_function_privilege('anon','public.admin_process_staff_invitation(uuid,uuid,uuid)','EXECUTE')
     or has_function_privilege('authenticated','public.admin_process_staff_invitation(uuid,uuid,uuid)','EXECUTE')
     or not has_function_privilege('service_role','public.admin_process_staff_invitation(uuid,uuid,uuid)','EXECUTE')
     or has_function_privilege('anon','public.admin_claim_staff_invitation(uuid,uuid)','EXECUTE')
     or has_function_privilege('authenticated','public.admin_claim_staff_invitation(uuid,uuid)','EXECUTE')
     or not has_function_privilege('service_role','public.admin_claim_staff_invitation(uuid,uuid)','EXECUTE')
     or has_function_privilege('authenticated','public.admin_release_staff_invitation_claim(uuid,uuid,uuid)','EXECUTE')
     or not has_function_privilege('service_role','public.admin_release_staff_invitation_claim(uuid,uuid,uuid)','EXECUTE')
     or has_table_privilege('anon','public.staff_invitation_requests','SELECT')
     or has_table_privilege('authenticated','public.staff_invitation_requests','SELECT')
     or has_table_privilege('anon','public.staff_invitation_requests','INSERT')
     or has_table_privilege('authenticated','public.staff_invitation_requests','INSERT')
     or has_table_privilege('service_role','public.staff_invitation_requests','SELECT') then
    raise exception 'Staff provisioning is exposed outside the protected admin/Edge Function flow.';
  end if;
end $$;
