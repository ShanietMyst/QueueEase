do $$
begin
  if pg_catalog.to_regprocedure('public.admin_set_staff_role(uuid,boolean)') is null then
    raise exception 'Legacy staff role RPC must remain present; this hotfix only revokes execution.';
  end if;
  if has_function_privilege('anon','public.admin_set_staff_role(uuid,boolean)','EXECUTE')
     or has_function_privilege('authenticated','public.admin_set_staff_role(uuid,boolean)','EXECUTE')
     or has_function_privilege('service_role','public.admin_set_staff_role(uuid,boolean)','EXECUTE')
     or exists (
       select 1 from pg_catalog.pg_proc p
       cross join lateral aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) acl
       where p.oid='public.admin_set_staff_role(uuid,boolean)'::regprocedure
         and acl.grantee=0 and acl.privilege_type='EXECUTE'
     ) then
    raise exception 'Legacy staff role RPC is still executable through an API role or PUBLIC.';
  end if;
  if not has_function_privilege('authenticated','public.admin_set_staff_account_active(uuid,boolean)','EXECUTE') then
    raise exception 'The separate staff account deactivation RPC must remain available to authenticated callers (with its own backend admin check).';
  end if;
end $$;
