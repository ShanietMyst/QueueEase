-- READ ONLY production preflight. Run against the intended project with catalog access.
-- Save the DATA BASELINE output; compare it after the migration before smoke tests.
begin;
set transaction read only;

do $preflight$
declare
  v_user_att smallint;
  v_users_id_att smallint;
  v_dept_att smallint;
  v_depts_id_att smallint;
  v_fk_count integer;
  v_del "char";
  v_upd "char";
  v_match "char";
  v_validated boolean;
  v_deferrable boolean;
  v_deferred boolean;
  v_fn oid;
  v_src text;
begin
  if current_setting('transaction_read_only') <> 'on' then raise exception 'STOP: transaction is not read-only.'; end if;
  if to_regclass('supabase_migrations.schema_migrations') is null
     or not exists(select 1 from supabase_migrations.schema_migrations where version='20261203051949')
     or exists(select 1 from supabase_migrations.schema_migrations where version in ('20261203180000','20261204100000')) then
    raise exception 'STOP: migration journal differs from the reviewed state; reconcile history before deployment.';
  end if;
  if to_regclass('public.staff_invitation_requests') is not null
     or to_regprocedure('public.admin_stage_staff_invitation(text,text,text,bigint,boolean,boolean,boolean)') is not null
     or exists(select 1 from pg_trigger where tgrelid='auth.users'::regclass and tgname='queueease_staff_invitation_acceptance' and not tgisinternal) then
    raise exception 'STOP: invitation objects already exist; inspect provenance before proceeding.';
  end if;
  if to_regclass('public.users') is null or to_regclass('public.administrators') is null
     or to_regclass('public.departments') is null or to_regclass('public.staff_department_assignments') is null
     or to_regclass('public.activity_logs') is null or to_regclass('auth.users') is null
     or to_regprocedure('private.is_queueease_admin()') is null
     or to_regprocedure('private.write_activity(uuid,text,text,text,bigint,jsonb)') is null
     or to_regprocedure('public.admin_staff_accounts()') is null
     or to_regprocedure('public.admin_assign_department_staff(uuid,bigint,boolean,boolean,boolean,boolean)') is null
     or to_regprocedure('public.admin_set_staff_role(uuid,boolean)') is null then
    raise exception 'STOP: required pre-existing QueueEase tables or RPCs are missing.';
  end if;
  if not exists(select 1 from public.users u join public.administrators a on a.id=u.id where u.role='admin' and u.is_active and a.is_active)
     or not exists(select 1 from public.departments where is_active) then
    raise exception 'STOP: an active administrator and active department are required.';
  end if;

  -- Required Auth, profile, assignment and audit columns/types.
  if not exists(select 1 from pg_attribute where attrelid='auth.users'::regclass and attname='is_anonymous' and atttypid='bool'::regtype)
     or not exists(select 1 from pg_attribute where attrelid='auth.users'::regclass and attname='invited_at')
     or not exists(select 1 from pg_attribute where attrelid='auth.users'::regclass and attname='email_confirmed_at')
     or not exists(select 1 from pg_attribute where attrelid='auth.users'::regclass and attname='encrypted_password')
     or not exists(select 1 from pg_attribute where attrelid='auth.users'::regclass and attname='raw_user_meta_data')
     or not exists(select 1 from pg_attribute where attrelid='public.users'::regclass and attname='id' and atttypid='uuid'::regtype and attnotnull)
     or not exists(select 1 from pg_attribute where attrelid='public.users'::regclass and attname='role')
     or not exists(select 1 from pg_attribute where attrelid='public.users'::regclass and attname='is_active' and atttypid='bool'::regtype)
     or not exists(select 1 from pg_attribute where attrelid='public.users'::regclass and attname='email')
     or not exists(select 1 from pg_attribute where attrelid='public.users'::regclass and attname='full_name')
     or not exists(select 1 from pg_attribute where attrelid='public.users'::regclass and attname='contact_number')
     or not exists(select 1 from pg_attribute where attrelid='public.users'::regclass and attname='updated_at')
     or not exists(select 1 from pg_attribute where attrelid='public.staff_department_assignments'::regclass and attname='user_id' and atttypid='uuid'::regtype and attnotnull)
     or not exists(select 1 from pg_attribute where attrelid='public.staff_department_assignments'::regclass and attname='department_id' and attnotnull)
     or not exists(select 1 from pg_attribute where attrelid='public.staff_department_assignments'::regclass and attname='can_check_in' and atttypid='bool'::regtype)
     or not exists(select 1 from pg_attribute where attrelid='public.staff_department_assignments'::regclass and attname='can_verify_priority' and atttypid='bool'::regtype)
     or not exists(select 1 from pg_attribute where attrelid='public.staff_department_assignments'::regclass and attname='can_manage_queue' and atttypid='bool'::regtype)
     or not exists(select 1 from pg_attribute where attrelid='public.staff_department_assignments'::regclass and attname='is_active' and atttypid='bool'::regtype)
     or not exists(select 1 from pg_attribute where attrelid='public.activity_logs'::regclass and attname='actor_id')
     or not exists(select 1 from pg_attribute where attrelid='public.activity_logs'::regclass and attname='action')
     or not exists(select 1 from pg_attribute where attrelid='public.activity_logs'::regclass and attname='details' and atttypid='jsonb'::regtype) then
    raise exception 'STOP: a required table column/type is missing or differs.';
  end if;

  -- Require exactly the reported, validated user_id CASCADE FK; verify the
  -- department FK remains validated RESTRICT and check existing rows are not orphaned.
  select attnum into v_user_att from pg_attribute where attrelid='public.staff_department_assignments'::regclass and attname='user_id' and not attisdropped;
  select attnum into v_users_id_att from pg_attribute where attrelid='public.users'::regclass and attname='id' and not attisdropped;
  select count(*) into v_fk_count from pg_constraint where contype='f'
    and conrelid='public.staff_department_assignments'::regclass and v_user_att=any(conkey);
  if v_fk_count<>1 then raise exception 'STOP: expected exactly one FK involving assignment.user_id; found %.',v_fk_count; end if;
  select confdeltype,confupdtype,confmatchtype,convalidated,condeferrable,condeferred
    into v_del,v_upd,v_match,v_validated,v_deferrable,v_deferred
    from pg_constraint where contype='f' and conrelid='public.staff_department_assignments'::regclass
     and confrelid='public.users'::regclass and cardinality(conkey)=1 and conkey[1]=v_user_att
     and cardinality(confkey)=1 and confkey[1]=v_users_id_att;
  if not found or v_del<>'c' or v_upd<>'a' or v_match<>'s' or not v_validated or v_deferrable or v_deferred then
    raise exception 'STOP: assignment user FK does not match validated CASCADE/NO ACTION/MATCH SIMPLE contract.';
  end if;
  select attnum into v_dept_att from pg_attribute where attrelid='public.staff_department_assignments'::regclass and attname='department_id' and not attisdropped;
  select attnum into v_depts_id_att from pg_attribute where attrelid='public.departments'::regclass and attname='id' and not attisdropped;
  if not exists(select 1 from pg_constraint where contype='f' and conrelid='public.staff_department_assignments'::regclass
     and confrelid='public.departments'::regclass and cardinality(conkey)=1 and conkey[1]=v_dept_att
     and cardinality(confkey)=1 and confkey[1]=v_depts_id_att and confdeltype='r' and convalidated) then
    raise exception 'STOP: validated department_id RESTRICT FK is missing.';
  end if;
  if exists(select 1 from public.staff_department_assignments a left join public.users u on u.id=a.user_id where u.id is null)
     or exists(select 1 from public.staff_department_assignments a left join public.departments d on d.id=a.department_id where d.id is null) then
    raise exception 'STOP: orphaned staff assignment found.';
  end if;
  if exists(select 1 from public.users group by lower(email) having count(*)>1) then
    raise exception 'STOP: case-insensitive duplicate account email found.';
  end if;

  -- Confirm the Auth profile trigger's security and expected existing behavior.
  select p.oid,p.prosrc into v_fn,v_src from pg_proc p join pg_namespace n on n.oid=p.pronamespace
    join pg_roles r on r.oid=p.proowner
    where n.nspname='public' and p.proname='handle_queueease_auth_user_created' and p.pronargs=0
      and r.rolname='postgres' and p.prosecdef
      and exists(select 1 from unnest(coalesce(p.proconfig,array[]::text[])) c where c='search_path=""');
  if v_fn is null or position('new.is_anonymous' in lower(v_src))=0
     or position('raw_user_meta_data' in lower(v_src))=0 or position('full_name' in lower(v_src))=0
     or position('contact_number' in lower(v_src))=0 or position('insert into public.users' in lower(v_src))=0 then
    raise exception 'STOP: live Auth signup function does not match expected secure profile/anonymous behavior.';
  end if;
  if not exists(select 1 from pg_trigger t where t.tgrelid='auth.users'::regclass
       and t.tgname='on_auth_user_created_queueease' and not t.tgisinternal and t.tgfoid=v_fn
       and pg_get_triggerdef(t.oid,true) ilike '%after insert%')
     or not exists(select 1 from pg_trigger t join pg_proc p on p.oid=t.tgfoid
       where t.tgrelid='auth.users'::regclass and t.tgname='queueease_auth_email_required_insert'
         and not t.tgisinternal and p.proname='validate_queueease_auth_email' and pg_get_triggerdef(t.oid,true) ilike '%before insert%')
     or not exists(select 1 from pg_trigger t join pg_proc p on p.oid=t.tgfoid
       where t.tgrelid='auth.users'::regclass and t.tgname='queueease_auth_email_required_update'
         and not t.tgisinternal and p.proname='validate_queueease_auth_email' and pg_get_triggerdef(t.oid,true) ilike '%before update of email%')
     or not exists(select 1 from pg_trigger t join pg_proc p on p.oid=t.tgfoid
       where t.tgrelid='auth.users'::regclass and t.tgname='on_auth_email_updated_queueease'
         and not t.tgisinternal and p.proname='sync_queueease_auth_email' and pg_get_triggerdef(t.oid,true) ilike '%after update of email%') then
    raise exception 'STOP: existing Auth trigger names, timing, or targets differ.';
  end if;

  -- Production snapshot must already have the correct filter; pending forward
  -- migration will recognize it and leave its definition/ACL unchanged.
  if not exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
       join pg_roles r on r.oid=p.proowner where n.nspname='public' and p.proname='admin_portal_snapshot'
       and p.pronargs=0 and p.prorettype='jsonb'::regtype and r.rolname='postgres' and p.prosecdef
       and exists(select 1 from unnest(coalesce(p.proconfig,array[]::text[])) c where c='search_path=""')
       and position('private.is_queueease_admin()' in p.prosrc)>0
       and p.prosrc ~* 'where\s+u\.role\s*=\s*''staff''\s+and\s+u\.is_active'
       and has_function_privilege('authenticated',p.oid,'EXECUTE')
       and not has_function_privilege('anon',p.oid,'EXECUTE')) then
    raise exception 'STOP: production admin snapshot is not the expected active-staff/admin-guarded function.';
  end if;
  if has_function_privilege('anon','public.admin_set_staff_role(uuid,boolean)','EXECUTE')
     or has_function_privilege('authenticated','public.admin_set_staff_role(uuid,boolean)','EXECUTE')
     or has_function_privilege('service_role','public.admin_set_staff_role(uuid,boolean)','EXECUTE') then
    raise exception 'STOP: legacy staff promotion RPC is executable.';
  end if;
end
$preflight$;

-- Fingerprints contain only primary keys (plus assignment permission bits), not PII.
select 'public.users' relation,count(*) rows,md5(coalesce(string_agg(id::text,',' order by id),'')) fingerprint from public.users
union all select 'auth.users',count(*),md5(coalesce(string_agg(id::text,',' order by id),'')) from auth.users
union all select 'public.administrators',count(*),md5(coalesce(string_agg(id::text,',' order by id),'')) from public.administrators
union all select 'public.appointments',count(*),md5(coalesce(string_agg(id::text,',' order by id),'')) from public.appointments
union all select 'public.queue_records',count(*),md5(coalesce(string_agg(id::text,',' order by id),'')) from public.queue_records
union all select 'public.schedules',count(*),md5(coalesce(string_agg(id::text,',' order by id),'')) from public.schedules
union all select 'public.departments',count(*),md5(coalesce(string_agg(id::text,',' order by id),'')) from public.departments
union all select 'public.services',count(*),md5(coalesce(string_agg(id::text,',' order by id),'')) from public.services
union all select 'public.activity_logs',count(*),md5(coalesce(string_agg(id::text,',' order by id),'')) from public.activity_logs
union all select 'public.notifications',count(*),md5(coalesce(string_agg(id::text,',' order by id),'')) from public.notifications
union all select 'public.staff_department_assignments',count(*),md5(coalesce(string_agg(concat_ws('|',user_id::text,department_id::text,can_check_in::text,can_verify_priority::text,can_manage_queue::text,is_active::text),E'\n' order by user_id,department_id),'')) from public.staff_department_assignments
order by relation;
rollback;

