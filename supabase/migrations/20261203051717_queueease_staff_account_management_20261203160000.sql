begin;

-- This migration extends the verified local department workflow. It does not
-- create catalog data or alter existing patient, appointment, or queue rows.
do $preflight$
begin
  if pg_catalog.to_regclass('public.users') is null
     or pg_catalog.to_regclass('public.administrators') is null
     or pg_catalog.to_regclass('public.staff_department_assignments') is null
     or pg_catalog.to_regclass('public.activity_logs') is null
     or pg_catalog.to_regprocedure('private.is_queueease_admin()') is null
     or pg_catalog.to_regprocedure('private.write_activity(uuid,text,text,text,bigint,jsonb)') is null then
    raise exception 'QueueEase staff-management prerequisites are missing.';
  end if;
  if not exists (select 1 from pg_catalog.pg_attribute where attrelid='public.users'::regclass and attname='role' and atttypid='text'::regtype and not attisdropped)
     or not exists (select 1 from pg_catalog.pg_attribute where attrelid='public.users'::regclass and attname='is_active' and atttypid='boolean'::regtype and not attisdropped)
     or not exists (select 1 from pg_catalog.pg_attribute where attrelid='public.staff_department_assignments'::regclass and attname='is_active' and atttypid='boolean'::regtype and not attisdropped) then
    raise exception 'QueueEase account or assignment columns differ from the expected local schema.';
  end if;
end
$preflight$;

-- Admin-only account inventory. Include inactive users so they can be restored
-- deliberately; this projection contains no authentication secrets.
create function public.admin_staff_accounts()
returns jsonb
language plpgsql stable security definer set search_path=''
as $$
declare v_accounts jsonb;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode='42501',message='ADMIN_REQUIRED';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'id',u.id,'full_name',u.full_name,'email',u.email,'role',u.role,'is_active',u.is_active
  ) order by u.full_name,u.email),'[]'::jsonb)
  into v_accounts
  from public.users u
  where u.role in ('user','staff');
  return v_accounts;
end
$$;
alter function public.admin_staff_accounts() owner to postgres;
revoke all on function public.admin_staff_accounts() from public,anon,authenticated;
grant execute on function public.admin_staff_accounts() to authenticated;

-- Account suspension keeps staff identity and assignment history. Assignment
-- access is turned off on suspension and is never silently restored on reactivation.
create function public.admin_set_staff_account_active(p_user_id uuid,p_active boolean)
returns void
language plpgsql security definer set search_path=''
as $$
declare v_was_active boolean;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode='42501',message='ADMIN_REQUIRED';
  end if;
  if p_user_id is null or p_active is null or p_user_id=auth.uid() then
    raise exception using errcode='22023',message='INVALID_STAFF_ACCOUNT_CHANGE';
  end if;
  select u.is_active into v_was_active from public.users u
    where u.id=p_user_id and u.role='staff' for update;
  if not found then
    raise exception using errcode='P0002',message='STAFF_ACCOUNT_NOT_FOUND';
  end if;
  update public.users set is_active=p_active,updated_at=now() where id=p_user_id;
  if not p_active then
    update public.staff_department_assignments set is_active=false where user_id=p_user_id;
  end if;
  if v_was_active is distinct from p_active then
    perform private.write_activity(auth.uid(),'administrator',
      case when p_active then 'staff_account_activated' else 'staff_account_deactivated' end,
      'user',null,
      jsonb_build_object('user_id',p_user_id,'active',p_active));
  end if;
end
$$;
alter function public.admin_set_staff_account_active(uuid,boolean) owner to postgres;
revoke all on function public.admin_set_staff_account_active(uuid,boolean) from public,anon,authenticated;
grant execute on function public.admin_set_staff_account_active(uuid,boolean) to authenticated;

-- Preserve assignment history when removing a staff role. Role promotion still
-- applies only to an active patient account and never grants a department.
create or replace function public.admin_set_staff_role(p_user_id uuid,p_enabled boolean)
returns void language plpgsql security definer set search_path=''
as $$
declare v_old_role text;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode='42501',message='ADMIN_REQUIRED';
  end if;
  if p_user_id is null or p_enabled is null or p_user_id=auth.uid() then
    raise exception using errcode='22023',message='INVALID_STAFF_ROLE_CHANGE';
  end if;
  select role into v_old_role from public.users where id=p_user_id for update;
  if not found then raise exception using errcode='P0002',message='ACCOUNT_NOT_FOUND'; end if;
  if p_enabled then
    if v_old_role<>'user' or not exists(select 1 from public.users where id=p_user_id and is_active) then
      raise exception using errcode='23514',message='ACTIVE_PATIENT_ACCOUNT_REQUIRED';
    end if;
    update public.users set role='staff',updated_at=now() where id=p_user_id;
  else
    if v_old_role<>'staff' then raise exception using errcode='23514',message='STAFF_ROLE_REQUIRED'; end if;
    update public.staff_department_assignments set is_active=false where user_id=p_user_id;
    update public.users set role='user',updated_at=now() where id=p_user_id;
  end if;
  perform private.write_activity(auth.uid(),'administrator',
    case when p_enabled then 'staff_role_enabled' else 'staff_role_removed' end,
    'user',null,jsonb_build_object('user_id',p_user_id));
end
$$;
alter function public.admin_set_staff_role(uuid,boolean) owner to postgres;
revoke all on function public.admin_set_staff_role(uuid,boolean) from public,anon,authenticated;
grant execute on function public.admin_set_staff_role(uuid,boolean) to authenticated;

commit;
notify pgrst,'reload schema';
