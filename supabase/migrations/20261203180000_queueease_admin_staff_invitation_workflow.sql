begin;

-- Forward-only staff provisioning: the administrator stages a request first,
-- Supabase Auth creates/invites a fresh identity, then a service-only RPC
-- activates the role and department assignment in one database transaction.
do $preflight$
begin
  if pg_catalog.to_regclass('public.users') is null
     or pg_catalog.to_regclass('public.departments') is null
     or pg_catalog.to_regclass('public.staff_department_assignments') is null
     or pg_catalog.to_regclass('public.activity_logs') is null
     or pg_catalog.to_regprocedure('private.is_queueease_admin()') is null
     or pg_catalog.to_regprocedure('private.write_activity(uuid,text,text,text,bigint,jsonb)') is null
     or pg_catalog.to_regprocedure('public.admin_staff_accounts()') is null
     or pg_catalog.to_regprocedure('public.admin_assign_department_staff(uuid,bigint,boolean,boolean,boolean,boolean)') is null
     or pg_catalog.to_regprocedure('public.admin_set_staff_role(uuid,boolean)') is null then
    raise exception 'QueueEase staff invitation prerequisites are missing.';
  end if;
  if pg_catalog.to_regclass('public.staff_invitation_requests') is not null then
    raise exception 'staff_invitation_requests already exists; review it before applying this migration.';
  end if;
end
$preflight$;

-- Preserve existing staff assignment history on account deletion. The current
-- local department migration uses CASCADE; production may have a differently
-- named FK, so identify it by its columns and referenced table. Do not silently
-- accept another delete action or multiple competing user_id foreign keys.
do $assignment_user_fk$
declare
  v_fk_count integer;
  v_fk_name name;
  v_delete_action "char";
  v_update_action "char";
  v_match_type "char";
  v_deferrable boolean;
  v_deferred boolean;
  v_validated boolean;
  v_user_att smallint;
  v_users_id_att smallint;
begin
  select a.attnum into v_user_att
    from pg_catalog.pg_attribute a
   where a.attrelid='public.staff_department_assignments'::regclass
     and a.attname='user_id' and a.atttypid='pg_catalog.uuid'::regtype
     and a.attnotnull and not a.attisdropped;
  if v_user_att is null then
    raise exception 'staff_department_assignments.user_id must exist as NOT NULL uuid.';
  end if;

  select a.attnum into v_users_id_att
    from pg_catalog.pg_attribute a
   where a.attrelid='public.users'::regclass and a.attname='id'
     and a.atttypid='pg_catalog.uuid'::regtype and a.attnotnull and not a.attisdropped;
  if v_users_id_att is null then
    raise exception 'public.users.id must exist as NOT NULL uuid.';
  end if;

  select count(*) into v_fk_count
    from pg_catalog.pg_constraint c
   where c.contype='f'
     and c.conrelid='public.staff_department_assignments'::regclass
     and v_user_att=any(c.conkey);
  if v_fk_count<>1 then
    raise exception 'Expected exactly one foreign key involving staff_department_assignments.user_id; found %.',v_fk_count;
  end if;

  select count(*) into v_fk_count
    from pg_catalog.pg_constraint c
   where c.contype='f'
     and c.conrelid='public.staff_department_assignments'::regclass
     and c.confrelid='public.users'::regclass
     and pg_catalog.cardinality(c.conkey)=1
     and c.conkey[1]=v_user_att
     and pg_catalog.cardinality(c.confkey)=1
     and c.confkey[1]=v_users_id_att;
  if v_fk_count<>1 then
    raise exception 'Expected exactly one staff_department_assignments.user_id -> public.users.id foreign key; found %.',v_fk_count;
  end if;

  select c.conname,c.confdeltype,c.confupdtype,c.confmatchtype,
         c.condeferrable,c.condeferred,c.convalidated
    into v_fk_name,v_delete_action,v_update_action,v_match_type,
         v_deferrable,v_deferred,v_validated
    from pg_catalog.pg_constraint c
   where c.contype='f'
     and c.conrelid='public.staff_department_assignments'::regclass
     and c.confrelid='public.users'::regclass
     and pg_catalog.cardinality(c.conkey)=1
     and c.conkey[1]=v_user_att
     and pg_catalog.cardinality(c.confkey)=1
     and c.confkey[1]=v_users_id_att;

  if v_update_action<>'a' or v_match_type<>'s' or v_deferrable or v_deferred or not v_validated then
    raise exception 'Unexpected staff assignment user FK options; expected validated, non-deferrable MATCH SIMPLE with ON UPDATE NO ACTION.';
  end if;

  if v_delete_action='c' then
    execute pg_catalog.format('alter table public.staff_department_assignments drop constraint %I',v_fk_name);
    alter table public.staff_department_assignments
      add constraint staff_department_assignments_user_history_fk
      foreign key(user_id) references public.users(id) on delete restrict not valid;
    alter table public.staff_department_assignments
      validate constraint staff_department_assignments_user_history_fk;
  elsif v_delete_action<>'r' then
    raise exception 'Unexpected staff assignment user FK delete action: %; expected CASCADE or RESTRICT.',v_delete_action;
  end if;
end
$assignment_user_fk$;

create table public.staff_invitation_requests (
  id uuid primary key default gen_random_uuid(),
  full_name text not null check (char_length(full_name) between 2 and 120),
  email text not null check (char_length(email) between 3 and 190),
  contact_number text not null check (char_length(contact_number) between 7 and 30),
  department_id bigint not null references public.departments(id) on delete restrict,
  can_check_in boolean not null default false,
  can_verify_priority boolean not null default false,
  can_manage_queue boolean not null default false,
  status text not null default 'pending' check (status in ('pending','sending','invited','activated','cancelled')),
  claim_token uuid,
  claim_expires_at timestamptz,
  -- Staff identities are deactivated, not hard-deleted. Restrict deletion so
  -- invitation history and its non-null invited/activated identity stay linked.
  auth_user_id uuid references public.users(id) on delete restrict,
  created_by uuid not null references public.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  invited_at timestamptz,
  activated_at timestamptz,
  updated_at timestamptz not null default now(),
  check (email = lower(btrim(email))),
  check (contact_number ~ '^[+0-9() .-]+$'),
  check ((status = 'pending' and auth_user_id is null and invited_at is null and activated_at is null and claim_token is null and claim_expires_at is null)
      or (status = 'sending' and auth_user_id is null and invited_at is null and activated_at is null and claim_token is not null and claim_expires_at is not null)
      or (status = 'invited' and auth_user_id is not null and invited_at is not null and activated_at is null)
      or (status = 'activated' and auth_user_id is not null and invited_at is not null and activated_at is not null)
      or status = 'cancelled')
);
create unique index staff_invitation_requests_open_email_uidx
  on public.staff_invitation_requests (lower(email)) where status in ('pending','sending','invited','activated');
create unique index staff_invitation_requests_auth_user_uidx
  on public.staff_invitation_requests (auth_user_id) where auth_user_id is not null;
create index staff_invitation_requests_department_status_idx
  on public.staff_invitation_requests (department_id,status,created_at desc);
create unique index staff_invitation_requests_claim_token_uidx
  on public.staff_invitation_requests (claim_token) where claim_token is not null;

alter table public.staff_invitation_requests enable row level security;
revoke all on public.staff_invitation_requests from public,anon,authenticated,service_role;

-- Patients and staff are no longer returned by this staff-only inventory.
create or replace function public.admin_staff_accounts()
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare v_rows jsonb;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode='42501',message='ADMIN_REQUIRED';
  end if;
  select coalesce(jsonb_agg(x.item order by x.sort_name,x.sort_email,x.sort_type),'[]'::jsonb)
    into v_rows
  from (
    select jsonb_build_object(
      'id',u.id,'user_id',u.id,'full_name',u.full_name,'email',u.email,'role','staff',
      'account_type','staff','is_active',u.is_active,'invitation_status',
      coalesce(r.status,'activated'),'account_status',
      case when not u.is_active then 'Inactive'
           when r.status='activated' and au.email_confirmed_at is null then 'Awaiting email acceptance'
           else 'Active' end,'department_name',null
    ) item,u.full_name sort_name,u.email sort_email,'staff'::text sort_type
    from public.users u
    left join public.staff_invitation_requests r on r.auth_user_id=u.id and r.status='activated'
    left join auth.users au on au.id=u.id
    where u.role='staff'
    union all
    select jsonb_build_object(
      'id',r.id,'user_id',r.auth_user_id,'full_name',r.full_name,'email',r.email,'role','invitation',
      'account_type','invitation','is_active',false,'invitation_status',r.status,
      'account_status',case when r.status='pending' then 'Ready to send' when r.status='sending' then 'Invitation being sent' else 'Invitation sent; awaiting acceptance' end,
      'department_name',d.name
    ),r.full_name,r.email,'invitation'::text
    from public.staff_invitation_requests r
    join public.departments d on d.id=r.department_id
    where r.status in ('pending','sending','invited')
  ) x;
  return v_rows;
end
$$;
alter function public.admin_staff_accounts() owner to postgres;
revoke all on function public.admin_staff_accounts() from public,anon,authenticated,service_role;
grant execute on function public.admin_staff_accounts() to authenticated;

create function public.admin_stage_staff_invitation(
  p_full_name text,p_email text,p_contact_number text,p_department_id bigint,
  p_can_check_in boolean default false,p_can_verify_priority boolean default false,p_can_manage_queue boolean default false
)
returns uuid language plpgsql security definer set search_path=''
as $$
declare v_name text:=regexp_replace(btrim(coalesce(p_full_name,'')),'[[:space:]]+',' ','g');
        v_email text:=lower(btrim(coalesce(p_email,'')));
        v_phone text:=btrim(coalesce(p_contact_number,''));
        v_id uuid;
begin
  if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
  if char_length(v_name)<2 or char_length(v_name)>120 or v_name ~ '[[:cntrl:]]'
     or char_length(v_email)>190 or v_email !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'
     or char_length(v_phone)<7 or char_length(v_phone)>30 or v_phone !~ '^[+0-9() .-]+$'
     or p_department_id is null
     or p_can_check_in is null or p_can_verify_priority is null or p_can_manage_queue is null then
    raise exception using errcode='22023',message='INVALID_STAFF_INVITATION_DETAILS';
  end if;
  if not exists(select 1 from public.departments d where d.id=p_department_id and d.is_active) then
    raise exception using errcode='23503',message='ACTIVE_DEPARTMENT_REQUIRED';
  end if;
  if exists(select 1 from public.users u where lower(u.email)=v_email) then
    raise exception using errcode='23505',message='EMAIL_ALREADY_HAS_A_QUEUEEASE_ACCOUNT';
  end if;
  insert into public.staff_invitation_requests(
    full_name,email,contact_number,department_id,can_check_in,can_verify_priority,can_manage_queue,created_by
  ) values(v_name,v_email,v_phone,p_department_id,p_can_check_in,p_can_verify_priority,p_can_manage_queue,auth.uid())
  returning id into v_id;
  perform private.write_activity(auth.uid(),'administrator','staff_invitation_staged',
    'staff_invitation',null,jsonb_build_object('invitation_id',v_id,'department_id',p_department_id));
  return v_id;
end
$$;
alter function public.admin_stage_staff_invitation(text,text,text,bigint,boolean,boolean,boolean) owner to postgres;
revoke all on function public.admin_stage_staff_invitation(text,text,text,bigint,boolean,boolean,boolean) from public,anon,authenticated,service_role;
grant execute on function public.admin_stage_staff_invitation(text,text,text,bigint,boolean,boolean,boolean) to authenticated;

create function public.admin_staff_invitation_details(p_invitation_id uuid)
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare v_request jsonb;
begin
  if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
  select jsonb_build_object(
    'id',r.id,'full_name',r.full_name,'email',r.email,'contact_number',r.contact_number,
    'department_id',r.department_id,'can_check_in',r.can_check_in,
    'can_verify_priority',r.can_verify_priority,'can_manage_queue',r.can_manage_queue,
    'status',r.status,'auth_user_id',r.auth_user_id,'created_at',r.created_at
  ) into v_request
  from public.staff_invitation_requests r where r.id=p_invitation_id;
  if v_request is null then raise exception using errcode='P0002',message='STAFF_INVITATION_NOT_FOUND'; end if;
  return v_request;
end
$$;
alter function public.admin_staff_invitation_details(uuid) owner to postgres;
revoke all on function public.admin_staff_invitation_details(uuid) from public,anon,authenticated,service_role;
grant execute on function public.admin_staff_invitation_details(uuid) to authenticated;

create function public.admin_cancel_staff_invitation(p_invitation_id uuid)
returns void language plpgsql security definer set search_path=''
as $$
declare v_department_id bigint;
begin
  if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
  update public.staff_invitation_requests set status='cancelled',claim_token=null,claim_expires_at=null,updated_at=now()
   where id=p_invitation_id and status='pending' and auth_user_id is null
   returning department_id into v_department_id;
  if not found then raise exception using errcode='23514',message='ONLY_UNSENT_INVITATIONS_CAN_BE_CANCELLED'; end if;
  perform private.write_activity(auth.uid(),'administrator','staff_invitation_cancelled',
    'staff_invitation',null,jsonb_build_object('invitation_id',p_invitation_id,'department_id',v_department_id));
end
$$;
alter function public.admin_cancel_staff_invitation(uuid) owner to postgres;
revoke all on function public.admin_cancel_staff_invitation(uuid) from public,anon,authenticated,service_role;
grant execute on function public.admin_cancel_staff_invitation(uuid) to authenticated;

-- A lease claim serializes invitation sends against cancellation. Auth is only
-- contacted after this row-locked claim succeeds; expired claims can be retried.
create function public.admin_claim_staff_invitation(p_invitation_id uuid,p_admin_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare r public.staff_invitation_requests%rowtype; v_token uuid:=gen_random_uuid();
begin
  if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='SERVICE_ROLE_REQUIRED'; end if;
  if not exists(select 1 from public.users u join public.administrators a on a.id=u.id where u.id=p_admin_id and u.role='admin' and u.is_active and a.is_active) then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
  select * into r from public.staff_invitation_requests where id=p_invitation_id for update;
  if not found then raise exception using errcode='P0002',message='STAFF_INVITATION_NOT_FOUND'; end if;
  if r.status in ('invited','activated') then return jsonb_build_object('status',r.status,'auth_user_id',r.auth_user_id); end if;
  if r.status='cancelled' then raise exception using errcode='23514',message='STAFF_INVITATION_CANCELLED'; end if;
  if r.status='sending' and r.claim_expires_at>now() then return jsonb_build_object('status','sending','in_progress',true); end if;
  if r.status not in ('pending','sending') then raise exception using errcode='23514',message='STAFF_INVITATION_STATE_CONFLICT'; end if;
  update public.staff_invitation_requests set status='sending',claim_token=v_token,claim_expires_at=now()+interval '5 minutes',updated_at=now() where id=r.id;
  return jsonb_build_object('status','sending','claim_token',v_token,'email',r.email,'full_name',r.full_name,'contact_number',r.contact_number,'invitation_id',r.id);
end $$;
alter function public.admin_claim_staff_invitation(uuid,uuid) owner to postgres;
revoke all on function public.admin_claim_staff_invitation(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.admin_claim_staff_invitation(uuid,uuid) to service_role;

create function public.admin_release_staff_invitation_claim(p_invitation_id uuid,p_claim_token uuid,p_admin_id uuid)
returns boolean language plpgsql security definer set search_path=''
as $$
begin
  if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='SERVICE_ROLE_REQUIRED'; end if;
  if not exists(select 1 from public.users u join public.administrators a on a.id=u.id where u.id=p_admin_id and u.role='admin' and u.is_active and a.is_active) then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
  update public.staff_invitation_requests set status='pending',claim_token=null,claim_expires_at=null,updated_at=now()
   where id=p_invitation_id and status='sending' and claim_token=p_claim_token;
  return found;
end $$;
alter function public.admin_release_staff_invitation_claim(uuid,uuid,uuid) owner to postgres;
revoke all on function public.admin_release_staff_invitation_claim(uuid,uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.admin_release_staff_invitation_claim(uuid,uuid,uuid) to service_role;

-- Auth insert and invitation ledger linkage are one transaction. A staff
-- marker without a live claim is rejected; ordinary patient signup is intact.
create or replace function public.handle_queueease_auth_user_created()
returns trigger language plpgsql security definer set search_path=''
as $$
declare v_name text; v_contact text; v_invitation_id uuid; v_claim uuid; r public.staff_invitation_requests%rowtype;
begin
  if new.is_anonymous then return new; end if;
  v_name:=regexp_replace(btrim(coalesce(new.raw_user_meta_data->>'full_name','')),'[[:space:]]+',' ','g');
  v_contact:=regexp_replace(btrim(coalesce(new.raw_user_meta_data->>'contact_number','')),'[[:space:]]+',' ','g');
  if v_name='' or char_length(v_name)>120 or v_name ~ '[[:cntrl:]]' or v_contact='' or char_length(v_contact)>30 or v_contact !~ '^[+0-9() .-]+$' then
    raise exception using errcode='22023',message='QueueEase registration requires a valid full name and mobile number.';
  end if;
  if new.invited_at is not null and new.raw_user_meta_data ? 'queueease_staff_invitation_id' then
    begin v_invitation_id:=(new.raw_user_meta_data->>'queueease_staff_invitation_id')::uuid; v_claim:=(new.raw_user_meta_data->>'queueease_staff_claim_token')::uuid;
    exception when others then raise exception using errcode='22023',message='INVALID_STAFF_INVITATION_MARKER'; end;
    select * into r from public.staff_invitation_requests where id=v_invitation_id and status='sending' and claim_token=v_claim and claim_expires_at>now() and email=lower(new.email) for update;
    if not found then raise exception using errcode='23514',message='STAFF_INVITATION_CLAIM_NOT_VALID'; end if;
    insert into public.users(id,full_name,email,contact_number,role,is_active) values(new.id,r.full_name,new.email,r.contact_number,'user',false);
    update public.staff_invitation_requests set status='invited',auth_user_id=new.id,invited_at=coalesce(new.invited_at,now()),claim_token=null,claim_expires_at=null,updated_at=now() where id=r.id;
    perform private.write_activity(r.created_by,'administrator','staff_invitation_identity_created','staff_invitation',null,jsonb_build_object('invitation_id',r.id,'auth_user_id',new.id));
  else
    if new.invited_at is not null then raise exception using errcode='42501',message='INVITED_IDENTITY_REQUIRES_STAFF_WORKFLOW'; end if;
    insert into public.users(id,full_name,email,contact_number) values(new.id,v_name,new.email,v_contact);
  end if;
  return new;
end $$;
revoke all on function public.handle_queueease_auth_user_created() from public,anon,authenticated;

create function private.activate_accepted_staff_invitation(p_auth_user_id uuid)
returns void language plpgsql security definer set search_path=''
as $$
declare r public.staff_invitation_requests%rowtype;
begin
  select * into r from public.staff_invitation_requests where auth_user_id=p_auth_user_id and status='invited' for update;
  if not found then return; end if;
  if not exists(select 1 from auth.users au where au.id=p_auth_user_id and au.email_confirmed_at is not null and coalesce(au.encrypted_password,'')<>'') then return; end if;
  if not exists(select 1 from public.users u where u.id=p_auth_user_id and u.role='user' and not u.is_active and lower(u.email)=r.email) then raise exception using errcode='23514',message='PENDING_STAFF_PROFILE_MISMATCH'; end if;
  if not exists(select 1 from public.departments d where d.id=r.department_id and d.is_active) then raise exception using errcode='23514',message='ACTIVE_DEPARTMENT_REQUIRED'; end if;
  update public.users set role='staff',is_active=true,full_name=r.full_name,contact_number=r.contact_number,updated_at=now() where id=p_auth_user_id;
  insert into public.staff_department_assignments(user_id,department_id,can_check_in,can_verify_priority,can_manage_queue,is_active)
   values(p_auth_user_id,r.department_id,r.can_check_in,r.can_verify_priority,r.can_manage_queue,true)
   on conflict(user_id,department_id) do update set can_check_in=excluded.can_check_in,can_verify_priority=excluded.can_verify_priority,can_manage_queue=excluded.can_manage_queue,is_active=true;
  update public.staff_invitation_requests set status='activated',activated_at=now(),updated_at=now() where id=r.id and status='invited';
  perform private.write_activity(r.created_by,'administrator','staff_invitation_accepted','staff_invitation',null,jsonb_build_object('invitation_id',r.id,'auth_user_id',p_auth_user_id,'department_id',r.department_id));
end $$;
revoke all on function private.activate_accepted_staff_invitation(uuid) from public,anon,authenticated,service_role;

create function public.handle_queueease_staff_invitation_acceptance()
returns trigger language plpgsql security definer set search_path=''
as $$
begin
  if new.email_confirmed_at is not null and coalesce(new.encrypted_password,'')<>'' and
     (old.email_confirmed_at is distinct from new.email_confirmed_at or old.encrypted_password is distinct from new.encrypted_password) then
    perform private.activate_accepted_staff_invitation(new.id);
  end if;
  return new;
end $$;
revoke all on function public.handle_queueease_staff_invitation_acceptance() from public,anon,authenticated;
create trigger queueease_staff_invitation_acceptance after update of email_confirmed_at,encrypted_password on auth.users
for each row execute function public.handle_queueease_staff_invitation_acceptance();

create function public.admin_process_staff_invitation(p_invitation_id uuid,p_auth_user_id uuid,p_admin_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare r public.staff_invitation_requests%rowtype; v_name text;
begin
  if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception using errcode='42501',message='SERVICE_ROLE_REQUIRED'; end if;
  if not exists(select 1 from public.users u join public.administrators a on a.id=u.id
    where u.id=p_admin_id and u.role='admin' and u.is_active and a.is_active) then
    raise exception using errcode='42501',message='ADMIN_REQUIRED';
  end if;
  select * into r from public.staff_invitation_requests where id=p_invitation_id for update;
  if not found then raise exception using errcode='P0002',message='STAFF_INVITATION_NOT_FOUND'; end if;
  if r.status='activated' and r.auth_user_id=p_auth_user_id then
    return jsonb_build_object('status','activated','user_id',p_auth_user_id,'department_id',r.department_id);
  end if;
  if r.status<>'invited' or r.auth_user_id is distinct from p_auth_user_id then
    raise exception using errcode='23514',message='STAFF_INVITATION_NOT_READY';
  end if;
  perform private.activate_accepted_staff_invitation(p_auth_user_id);
  select * into r from public.staff_invitation_requests where id=p_invitation_id;
  if r.status<>'activated' then
    return jsonb_build_object('status','invited','user_id',p_auth_user_id,'awaiting_acceptance',true);
  end if;
  return jsonb_build_object('status','activated','user_id',p_auth_user_id,'email',r.email,
    'department_id',r.department_id,'department_name',(select d.name from public.departments d where d.id=r.department_id));
end
$$;
alter function public.admin_process_staff_invitation(uuid,uuid,uuid) owner to postgres;
revoke all on function public.admin_process_staff_invitation(uuid,uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.admin_process_staff_invitation(uuid,uuid,uuid) to service_role;

-- The old RPC used to promote an arbitrary active patient profile. Keep its
-- identity for migration compatibility, but make every call fail closed.
create or replace function public.admin_set_staff_role(p_user_id uuid,p_enabled boolean)
returns void language plpgsql security definer set search_path=''
as $$
begin
  if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
  if p_user_id is null or p_enabled is null then raise exception using errcode='22023',message='INVALID_STAFF_ROLE_CHANGE'; end if;
  if p_enabled then raise exception using errcode='42501',message='STAFF_MUST_BE_CREATED_THROUGH_INVITATION'; end if;
  raise exception using errcode='23514',message='DEACTIVATE_THE_STAFF_ACCOUNT_TO_REMOVE_ACCESS';
end
$$;
alter function public.admin_set_staff_role(uuid,boolean) owner to postgres;
revoke all on function public.admin_set_staff_role(uuid,boolean) from public,anon,authenticated,service_role;

-- Keep assignment rows in place and capture before/after permission values.
create or replace function public.admin_assign_department_staff(
 p_user_id uuid,p_department_id bigint,p_can_check_in boolean,p_can_verify_priority boolean,p_can_manage_queue boolean,p_active boolean
)
returns void language plpgsql security definer set search_path=''
as $$
declare
 v_before jsonb;
 v_after jsonb;
 v_can_check_in boolean:=coalesce(p_can_check_in,false);
 v_can_verify_priority boolean:=coalesce(p_can_verify_priority,false);
 v_can_manage_queue boolean:=coalesce(p_can_manage_queue,false);
 v_active boolean:=coalesce(p_active,true);
begin
 if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
 if p_user_id is null or p_department_id is null then
  raise exception using errcode='22023',message='STAFF_AND_DEPARTMENT_REQUIRED';
 end if;
 if not exists(select 1 from public.users where id=p_user_id and role='staff' and is_active) then
  raise exception using errcode='23514',message='ACTIVE_STAFF_ROLE_REQUIRED';
 end if;
 if p_active and not exists(select 1 from public.departments where id=p_department_id and is_active) then
  raise exception using errcode='23514',message='ACTIVE_DEPARTMENT_REQUIRED';
 end if;
 select jsonb_build_object('can_check_in',can_check_in,'can_verify_priority',can_verify_priority,
   'can_manage_queue',can_manage_queue,'active',is_active) into v_before
   from public.staff_department_assignments where user_id=p_user_id and department_id=p_department_id for update;
 insert into public.staff_department_assignments(user_id,department_id,can_check_in,can_verify_priority,can_manage_queue,is_active)
 values(p_user_id,p_department_id,v_can_check_in,v_can_verify_priority,v_can_manage_queue,v_active)
 on conflict(user_id,department_id) do update set can_check_in=excluded.can_check_in,
   can_verify_priority=excluded.can_verify_priority,can_manage_queue=excluded.can_manage_queue,is_active=excluded.is_active;
 v_after:=jsonb_build_object('can_check_in',v_can_check_in,'can_verify_priority',v_can_verify_priority,
   'can_manage_queue',v_can_manage_queue,'active',v_active);
 perform private.write_activity(auth.uid(),'administrator',
   case when v_before is null then 'staff_department_assignment_created' else 'staff_department_assignment_updated' end,
   'staff_department_assignment',null,jsonb_build_object('user_id',p_user_id,'department_id',p_department_id,
   'before',v_before,'after',v_after));
end
$$;
alter function public.admin_assign_department_staff(uuid,bigint,boolean,boolean,boolean,boolean) owner to postgres;
revoke all on function public.admin_assign_department_staff(uuid,bigint,boolean,boolean,boolean,boolean) from public,anon,authenticated,service_role;
grant execute on function public.admin_assign_department_staff(uuid,bigint,boolean,boolean,boolean,boolean) to authenticated;

commit;
notify pgrst,'reload schema';
