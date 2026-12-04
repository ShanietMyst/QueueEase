begin;

-- Forward-only source-parity correction for admin_portal_snapshot.staff.
-- This is NOT the unrecovered remote migration 20261203051949. The verified
-- hosted function already applies the active-staff-only filter, so this is a
-- no-op there; on a fresh local chain it changes only the staff-array predicate.
do $staff_inventory_filter$
declare
  v_oid oid;
  v_source text;
  v_definition text;
  v_owner name;
  v_security_definer boolean;
  v_settings text[];
  v_acl aclitem[];
  v_after_acl aclitem[];
  v_owner_oid oid;
begin
  select p.oid,p.prosrc,r.rolname,p.prosecdef,p.proconfig,p.proacl,r.oid
    into v_oid,v_source,v_owner,v_security_definer,v_settings,v_acl,v_owner_oid
  from pg_catalog.pg_proc p
  join pg_catalog.pg_namespace n on n.oid=p.pronamespace
  join pg_catalog.pg_roles r on r.oid=p.proowner
  where n.nspname='public' and p.proname='admin_portal_snapshot'
    and p.pronargs=0 and p.prorettype='pg_catalog.jsonb'::regtype;

  if v_oid is null then
    raise exception 'Expected public.admin_portal_snapshot() returning jsonb.';
  end if;
  if v_owner<>'postgres' or not v_security_definer
     or not exists(select 1 from pg_catalog.unnest(coalesce(v_settings,array[]::text[])) as settings(setting) where setting='search_path=""')
     or position('private.is_queueease_admin()' in v_source)=0 then
    raise exception 'admin_portal_snapshot authorization/owner/search_path differs from the reviewed contract.';
  end if;
  if not has_function_privilege('authenticated',v_oid,'EXECUTE')
     or has_function_privilege('anon',v_oid,'EXECUTE')
     or exists(
       select 1 from pg_catalog.aclexplode(coalesce(v_acl,pg_catalog.acldefault('f',v_owner_oid))) acl
       where acl.grantee=0 and acl.privilege_type='EXECUTE'
     ) then
    raise exception 'admin_portal_snapshot effective grants expose anon/PUBLIC or omit authenticated access.';
  end if;

  if position('where u.role in (''user'',''staff'') and u.is_active' in v_source)>0 then
    v_definition:=pg_catalog.pg_get_functiondef(v_oid);
    v_definition:=replace(v_definition,
      'where u.role in (''user'',''staff'') and u.is_active',
      'where u.role=''staff'' and u.is_active');
    if v_definition=pg_catalog.pg_get_functiondef(v_oid) then
      raise exception 'Could not isolate the legacy staff inventory predicate safely.';
    end if;
    execute v_definition;
  elsif v_source ~* 'where\s+u\.role\s*=\s*''staff''\s+and\s+u\.is_active' then
    -- Already corrected (including the verified hosted state): preserve it.
    null;
  else
    raise exception 'Unrecognized admin_portal_snapshot staff predicate; stop for manual review.';
  end if;

  select p.prosrc into v_source from pg_catalog.pg_proc p where p.oid=v_oid;
  select p.proacl into v_after_acl from pg_catalog.pg_proc p where p.oid=v_oid;
  if v_source !~* 'where\s+u\.role\s*=\s*''staff''\s+and\s+u\.is_active'
     or v_source ~* 'where\s+u\.role\s+in\s*\(\s*''user'''
     or v_after_acl is distinct from v_acl then
    raise exception 'admin_portal_snapshot filter or ACL verification failed.';
  end if;
end
$staff_inventory_filter$;

commit;
notify pgrst,'reload schema';
