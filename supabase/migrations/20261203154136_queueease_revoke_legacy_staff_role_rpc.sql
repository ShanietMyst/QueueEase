begin;

-- Local follow-up hotfix for databases where the legacy role RPC still has an
-- API grant. Keep the function and its history; remove every runtime API grant.
do $preflight$
begin
  if pg_catalog.to_regprocedure('public.admin_set_staff_role(uuid,boolean)') is null then
    raise exception 'Expected public.admin_set_staff_role(uuid,boolean) before applying the grant hotfix.';
  end if;
end
$preflight$;

revoke all on function public.admin_set_staff_role(uuid,boolean)
  from public, anon, authenticated, service_role;

commit;
notify pgrst, 'reload schema';
