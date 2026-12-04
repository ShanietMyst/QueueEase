-- READ ONLY post-migration verification. Run after both reviewed migrations.
-- This checks catalog/security state and production invitation lifecycle evidence.
-- It does not create invitations, claim sends, or send email.
begin;
set transaction read only;

do $verify$
declare
  v_table oid := to_regclass('public.staff_invitation_requests');
  v_fn oid;
  v_src text;
begin
  if current_setting('transaction_read_only') <> 'on' then raise exception 'STOP: transaction is not read-only.'; end if;
  if v_table is null then raise exception 'FAIL: invitation table is missing.'; end if;
  if not (select relrowsecurity from pg_class where oid=v_table) then raise exception 'FAIL: invitation RLS is disabled.'; end if;
  if has_table_privilege('anon',v_table,'SELECT,INSERT,UPDATE,DELETE')
     or has_table_privilege('authenticated',v_table,'SELECT,INSERT,UPDATE,DELETE')
     or has_table_privilege('service_role',v_table,'SELECT,INSERT,UPDATE,DELETE') then
    raise exception 'FAIL: a client/service role has direct invitation-table privileges.';
  end if;
  if (select count(*) from pg_policies where schemaname='public' and tablename='staff_invitation_requests') <> 0 then
    raise exception 'FAIL: unexpected direct-access RLS policy exists.';
  end if;

  -- RPC execution is split between signed-in admins and the server-side service role.
  if not has_function_privilege('authenticated','public.admin_stage_staff_invitation(text,text,text,bigint,boolean,boolean,boolean)','EXECUTE')
     or not has_function_privilege('authenticated','public.admin_staff_invitation_details(uuid)','EXECUTE')
     or not has_function_privilege('authenticated','public.admin_cancel_staff_invitation(uuid)','EXECUTE') then
    raise exception 'FAIL: admin invitation RPC grant missing.';
  end if;
  if has_function_privilege('anon','public.admin_stage_staff_invitation(text,text,text,bigint,boolean,boolean,boolean)','EXECUTE')
     or has_function_privilege('anon','public.admin_cancel_staff_invitation(uuid)','EXECUTE') then
    raise exception 'FAIL: anonymous invitation RPC access exists.';
  end if;
  if not has_function_privilege('service_role','public.admin_claim_staff_invitation(uuid,uuid)','EXECUTE')
     or not has_function_privilege('service_role','public.admin_release_staff_invitation_claim(uuid,uuid,uuid)','EXECUTE')
     or not has_function_privilege('service_role','public.admin_process_staff_invitation(uuid,uuid,uuid)','EXECUTE')
     or has_function_privilege('authenticated','public.admin_claim_staff_invitation(uuid,uuid)','EXECUTE')
     or has_function_privilege('anon','public.admin_claim_staff_invitation(uuid,uuid)','EXECUTE') then
    raise exception 'FAIL: service-only claim/process RPC grants differ.';
  end if;

  select p.oid,p.prosrc into v_fn,v_src from pg_proc p join pg_namespace n on n.oid=p.pronamespace
   where n.nspname='public' and p.proname='handle_queueease_auth_user_created' and p.pronargs=0;
  if v_fn is null or position('new.is_anonymous' in lower(v_src))=0
     or position('queueease_staff_invitation_id' in lower(v_src))=0
     or position('insert into public.users' in lower(v_src))=0 then
    raise exception 'FAIL: Auth signup trigger function lacks anonymous/normal/invitation handling.';
  end if;
  if not exists(select 1 from pg_trigger where tgrelid='auth.users'::regclass and tgname='queueease_staff_invitation_acceptance'
      and not tgisinternal and pg_get_triggerdef(oid,true) ilike '%after update of email_confirmed_at, encrypted_password%') then
    raise exception 'FAIL: acceptance trigger missing or has unexpected event.';
  end if;
  if not exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace join pg_roles r on r.oid=p.proowner
      where n.nspname='public' and p.proname='handle_queueease_staff_invitation_acceptance'
      and p.prosecdef and r.rolname='postgres'
      and exists(select 1 from unnest(coalesce(p.proconfig,array[]::text[])) c where c='search_path=""')) then
    raise exception 'FAIL: acceptance trigger function security configuration differs.';
  end if;

  if exists(select 1 from public.staff_invitation_requests r
      left join auth.users a on a.id=r.auth_user_id
      where r.status in ('invited','activated') and a.id is null) then
    raise exception 'FAIL: invited/activated request is missing its Auth identity.';
  end if;
  if exists(select 1 from public.staff_invitation_requests r join public.users u on u.id=r.auth_user_id
      where r.status='invited' and (u.role='staff' or u.is_active)) then
    raise exception 'FAIL: unaccepted invitation has an active staff profile.';
  end if;
  if exists(select 1 from public.staff_invitation_requests r
      left join auth.users a on a.id=r.auth_user_id
      left join public.users u on u.id=r.auth_user_id
      left join public.staff_department_assignments s on s.user_id=r.auth_user_id and s.department_id=r.department_id and s.is_active
      where r.status='activated' and (a.email_confirmed_at is null or coalesce(a.encrypted_password,'')=''
          or u.id is null or u.role<>'staff' or not u.is_active or s.user_id is null)) then
    raise exception 'FAIL: activated invitation lacks confirmed/password identity, active staff profile, or active department assignment.';
  end if;
  if exists(select 1 from public.staff_invitation_requests r where r.status='cancelled'
      and (r.claim_token is not null or r.claim_expires_at is not null)) then
    raise exception 'FAIL: cancelled invitation retains an active claim.';
  end if;
  if exists(select 1 from public.staff_invitation_requests r where r.status='sending'
      and (r.claim_token is null or r.claim_expires_at is null)) then
    raise exception 'FAIL: sending invitation lacks a claim lease.';
  end if;
  if exists(select 1 from public.staff_invitation_requests r where r.status='pending'
      and (r.claim_token is not null or r.claim_expires_at is not null)) then
    raise exception 'FAIL: pending invitation retains a claim.';
  end if;

  -- Each persisted transition below must have its corresponding audit record.
  if exists(select 1 from public.staff_invitation_requests r where r.status in ('pending','sending','invited','activated','cancelled')
      and not exists(select 1 from public.activity_logs l where l.action='staff_invitation_staged'
        and l.details->>'invitation_id'=r.id::text)) then
    raise exception 'FAIL: an invitation has no staging audit event.';
  end if;
  if exists(select 1 from public.staff_invitation_requests r where r.status in ('invited','activated')
      and not exists(select 1 from public.activity_logs l where l.action='staff_invitation_identity_created'
        and l.details->>'invitation_id'=r.id::text)) then
    raise exception 'FAIL: an invited identity has no identity-created audit event.';
  end if;
  if exists(select 1 from public.staff_invitation_requests r where r.status='activated'
      and not exists(select 1 from public.activity_logs l where l.action='staff_invitation_accepted'
        and l.details->>'invitation_id'=r.id::text)) then
    raise exception 'FAIL: activated invitation has no acceptance audit event.';
  end if;
  if exists(select 1 from public.staff_invitation_requests r where r.status='cancelled'
      and not exists(select 1 from public.activity_logs l where l.action='staff_invitation_cancelled'
        and l.details->>'invitation_id'=r.id::text)) then
    raise exception 'FAIL: cancelled invitation has no cancellation audit event.';
  end if;
end
$verify$;

select status,count(*) as invitations from public.staff_invitation_requests group by status order by status;
select r.id,r.status,r.department_id,
       (a.id is not null) as auth_identity_exists,
       (a.email_confirmed_at is not null) as email_confirmed,
       (coalesce(a.encrypted_password,'')<>'') as password_set,
       (u.role='staff' and u.is_active) as active_staff,
       coalesce(s.is_active,false) as active_department_assignment,
       exists(select 1 from public.activity_logs l where l.action='staff_invitation_staged' and l.details->>'invitation_id'=r.id::text) as staged_audited,
       exists(select 1 from public.activity_logs l where l.action='staff_invitation_identity_created' and l.details->>'invitation_id'=r.id::text) as identity_audited,
       exists(select 1 from public.activity_logs l where l.action='staff_invitation_accepted' and l.details->>'invitation_id'=r.id::text) as accepted_audited,
       exists(select 1 from public.activity_logs l where l.action='staff_invitation_cancelled' and l.details->>'invitation_id'=r.id::text) as cancelled_audited
from public.staff_invitation_requests r
left join auth.users a on a.id=r.auth_user_id
left join public.users u on u.id=r.auth_user_id
left join public.staff_department_assignments s on s.user_id=r.auth_user_id and s.department_id=r.department_id
order by r.created_at desc;

rollback;
