# QueueEase Supabase deployment handoff

**Project ref:** thwuxazrlrkcfjjvozab<br>
**Prepared:** 2026-12-03 (Asia/Taipei)<br>
**Purpose:** Historical source and operator notes for review. This file includes a prior embedded SQL snapshot and is not the current migration manifest or proof of hosted state. Do not paste or replay the entire package.

## Deployment safety and decision rule

The SQL blocks below are an archived snapshot of an earlier local migration package, not the current canonical migration source and not a replay script. The current ordered local files are under `supabase/migrations/`; see `supabase/OPERATIONS.md` for current inventory and known history discrepancies. Production records remote-only `20261203051949`, invitation workflow `20261204051736`, and hospital queue snapshot `20261204060410`. The local invitation equivalent is versioned `20261203180000`. The missing historical SQL is not available here. Do not fabricate or repair history, or use blanket `supabase db push`. No SQL was applied by this documentation review.

The current walk-in migration, `20261205153242_queueease_walkin_priority_request_idempotency.sql`, is a separate local forward migration reported as validated on the isolated `queueease-test` project under version `20261205153242`. It is pending production application. This branch update does not apply SQL, alter production settings/data, or establish that its production prerequisites and migration history have been reconciled.

The package is additive in data intent but older baseline files are not all idempotent. “Forward-only” means do not drop/recreate tables or erase records; it does not mean it is safe to execute a historical file twice. Migrations have timestamp dependencies and some use plain CREATE TABLE/FUNCTION/POLICY. Never rerun a file already recorded as applied. Do not apply local-only test seeds to production.

## Local active application and scope

- src/main.jsx mounts src/ActiveApp.jsx. It chooses Supabase-backed src/demo/LiveApp.jsx unless VITE_QUEUEEASE_DATA_MODE=demo is explicitly set.
- Active PostgREST calls and response contracts are in src/lib/integration/supabaseAdapters.js; the complete RPC audit is in supabase/RPC_CONTRACT_AUDIT.md.
- Legacy src/App.jsx contains obsolete RPC calls; it is not mounted and must not be used to infer active endpoint requirements.
- Active Supabase Auth uses email/password and patient signup. Staff invitations use admin-invite-staff. login-with-mobile is explicitly deferred, unused by the active app, and must not be deployed as part of this handoff.
- The embedded SQL snapshot below contains 14 earlier migration blocks and is not the current local migration list. The current local files are in `supabase/migrations/`. Supplied production facts include versions `20261203051949`, `20261204051736`, and `20261204060410`; a complete current remote/local version reconciliation is not documented here.

## Historical hosted baseline notes (superseded by current facts above)

Older notes in supabase/OPERATIONS.md refer to an earlier partial preflight (three tracked migrations, seven historical General queue rows, and appointments.email reportedly NOT NULL). Those details are historical context, not the current migration inventory or a complete current database snapshot. Use only current authorized read-only evidence for any deployment decision; do not infer that the old three-version report is still current.

The embedded 14-migration snapshot and the alternative drafts described in OPERATIONS.md are historical/reference material, not the current local chain. Do not combine or replay them. Consult the current migration directory and reconcile the complete remote history, exact SQL, grants, RLS, and preservation baselines before any approved database operation.
## Database object inventory and dependencies

The exact columns, constraints, indexes, triggers, helper functions, policies, grants and RPC bodies are in the full SQL blocks below.

| Objects | Local definition/source | Dependencies and frontend consumer | Data safety |
|---|---|---|---|
| users, administrators | 20261115154936; role/account changes in 20261203100000 and 20261203160000 | Supabase Auth identity; profile trigger/helpers. Patient auth/profile; admin/staff auth and provisioning | Preserve identities. Do not create fake accounts. Role changes require guarded admin RPC. |
| departments, services | 20261203100000; descriptions in 20261203130000 | Services belong to departments; booking catalog, admin catalog, staff selectors | Schema only. No real hospital catalog values are seeded by production migrations. |
| schedules, booking_periods | Base schedules 20261115154936; publication/month periods 20261202120000; department/service links 20261203100000 | Schedule → service and department; booking period → calendar month. Admin calendar, patient availability | Legacy schedules may have null department/service. Preserve them; do not infer a department. |
| staff_department_assignments | 20261203100000; lifecycle semantics in 20261203160000 | Auth user + department, unique user/department and capability flags. Admin staff management; staff snapshot | Preserve assignment rows; deactivation suspends them. |
| patient_priority_verifications | 20261203100000 | User + department + admin audit; queue priority snapshot | No proof/policy values are seeded; do not invent policy. |
| appointments | 20261115154936; schedule link; department/service is followed through that schedule | Patient owns via user_id; schedule joins department/service. Patient history, admin monitor, staff check-in | Retain all IDs/status/history. Legacy appointments without department link stay unassigned. Approval does not create a queue. |
| queue_records, queue_counters, walkin_registrations | Base queue records 20261115154936; department-scoped fields, counters and walk-ins 20261203100000 | Queue → appointment or walk-in; optional department/service links; daily numbering and FIFO/priority indexes. Staff/admin/public/patient views | Existing General rows remain with null department/service. Never backfill them into a department without verified source evidence. |
| notifications | 20261115154936 plus notification helper/action RPCs | Recipient user/role; patient notifications; announcements | Preserve records. Public queue projection never returns notifications. |
| activity_logs | 20261115154936 plus admin/staff audit writes | Actor, action, entity and JSON details; admin activity view | Append-only operational history; preserve. |
| system_settings | 20261115154936, check-in and proof settings 20261203140000 | Admin-only access; check-in and proof-policy controls | Review existing values; no hospital-specific value is invented. |
| private schema helpers | Base auth/queue/audit helpers 20261115154936; Manila business date 20261202130000; department authorization helpers 20261203100000 | Called by triggers/RPCs; function ownership/search paths/grants matter | Keep private schema non-exposed; do not grant client roles broad access. |
| Indexes, foreign keys, unique/check constraints, triggers | Archived SQL snapshot; compare against current migration files | Protect service/department identity, daily queue numbering, duplicate check-in, profile creation/sync and delete-history behavior | Preflight existing duplicates/orphans before adding constraints. Do not bypass failed preflights. |

Core invariants: department-specific schedules and service pairs must agree; queue department/service must agree with the linked appointment schedule or walk-in service; appointments link to schedules; historical General queue rows may intentionally have null department/service; queue rows are created on check-in, not approval; capacity is enforced transactionally; staff permissions come only from active assignments; public output contains queue numbers and labels only.

## RPC contract inventory

Argument names below are PostgREST named parameters. SQL types are PostgreSQL identity types. Returned JSON structures are defined in SQL and/or adapter projection. Explicit EXECUTE grants and internal authorization checks are both required.

| RPC signature | Local source | Active frontend consumer | Grant and authorization/result |
|---|---|---|---|
| get_booking_calendar(bigint,bigint,date) | 20261203100000 | availability.loadAvailability | anon, authenticated; public-safe rows with capacity/booked/remaining and publication state |
| book_department_appointment(bigint,bigint,bigint,text,text) | 20261203100000 | availability.bookAppointment | authenticated; active patient, exact department/service/schedule and capacity checked transactionally; creates appointment only |
| get_patient_booking_catalog() | 20261203100000, refined 20261203130000 | catalog.loadBookingCatalog | anon, authenticated; active departments/bookable services |
| cancel_appointment(bigint) | 20261115154936 | patient.cancelAppointment | authenticated; caller ownership and allowed status checked |
| patient_appointment_history() | 20261203170000 | patient.appointments | authenticated; auth.uid ownership; own history only |
| patient_live_queue_snapshot() | 20261203120000 | patient.liveQueues | authenticated; caller-owned queue projection only |
| admin_portal_snapshot() | 20261203110000, 03130000, 03140000 | administrator.portalSnapshot | authenticated; internal active-admin check; arrays departments/services/schedules/booking_periods/staff/assignments/appointments/queues |
| admin_decide_appointment(bigint,text) | 20261202130000 | administrator.decideAppointment | authenticated; admin-only; approval changes status but does not create queue |
| admin_set_checkin_enabled(boolean) | 20261203140000 | administrator.setCheckinEnabled | authenticated; active admin; audited setting |
| admin_verify_patient_priority(uuid,bigint,text) | 20261203150000 | administrator.verifyPatientPriority | authenticated; admin-only, department-specific; validates priority |
| admin_set_priority_proof_policy(text) | 20261203140000 | administrator.setPriorityProofPolicy | authenticated; admin-only; no hospital policy value supplied |
| admin_publish_announcement(text,text) | 20261115154936 | administrator.publishAnnouncement | authenticated; admin-only, audited and notification-producing |
| admin_upsert_department_details(bigint,text,text,text,boolean,text) | 20261203130000 | administrator.upsertDepartment | authenticated; admin-only; no catalog seed data |
| admin_upsert_service_details(bigint,bigint,text,text,boolean,boolean,text) | 20261203130000 | administrator.upsertService | authenticated; admin-only; service belongs to department |
| admin_upsert_department_schedule(bigint,bigint,bigint,date,text,integer,boolean) | 20261203100000 | administrator.saveSchedule | authenticated; admin-only; matching department/service and valid capacity |
| admin_set_schedule_published(bigint,boolean) | 20261202120000 | administrator.publishSchedule | authenticated; admin-only |
| admin_set_booking_period(date,boolean,boolean) | 20261202120000 | administrator.setBookingPeriod | authenticated; admin-only; month publication/open state |
| admin_set_staff_role(uuid,boolean) | 20261203100000, guarded replacement 20261203160000 | administrator.setStaffRole; Edge Function | authenticated; admin-only; no self-promotion; preserves/suspends assignment history |
| admin_set_staff_account_active(uuid,boolean) | 20261203160000 | administrator.setStaffAccountActive | authenticated; admin-only; deactivation suspends assignments; reactivation does not restore them |
| admin_staff_accounts() | 20261203160000 | administrator.staffAccounts | authenticated; admin-only inventory |
| admin_assign_department_staff(uuid,bigint,boolean,boolean,boolean,boolean) | 20261203100000 | administrator.assignStaff | authenticated; admin-only; target role/department validated |
| staff_portal_snapshot() | 20261203110000, scope fix 20261203150000 | staff.portalSnapshot | authenticated; active staff; result restricted to active assignments |
| staff_check_in_appointment(bigint) | 20261203100000 | staff.checkInAppointment | authenticated; assignment/capability checked; duplicate rejected; queue created only here |
| staff_advance_department_queue(bigint) | 20261203100000 | staff.callNext | authenticated; active department assignment and queue permission; priority then FIFO |
| staff_set_department_queue_status(bigint,text) | 20261203100000 | staff.updateQueueStatus | authenticated; queue department assignment and status transition checked |
| staff_register_walkin(bigint,text,text,text,text,uuid) | 20261205153242 | staff.registerWalkin | authenticated; assigned service department and check-in setting validated; requested category stays separate from Regular queue priority until policy-backed verification; request UUID provides idempotent retry |
| public_department_queue_snapshot() | 20261203100000, refined 20261203140000 | publicDisplay.snapshot | anon, authenticated; queue numbers/labels only; no identity/contact/appointment fields |
| public_queue_snapshot() | Base 20261115154936, refined 20261203150000 | Not called by active adapter; retained compatibility/test RPC | anon, authenticated; legacy-shaped public-safe JSON |

Other local routines not called by the active app include get_available_slots, book_appointment, admin_dashboard_summary, admin_patient_list, admin_list_booking_periods, admin_list_system_settings, admin_update_system_setting, and older single-queue admin/check-in functions. Department migration revokes/restricts obsolete mutations. Keep compatibility unless hosted dependency review proves removal safe; do not drop them as cleanup.

## Direct table operations from active adapters

- users: authenticated self-profile read/update for name/contact; role/active are not user-editable.
- appointments and queue_records: read under RLS; mutations through guarded RPC.
- notifications: recipient reads and own mark-read update; writes via private helper.
- system_settings and activity_logs: admin reads; changes/logging via admin RPCs.
- administrators: admin-only reads; never client-writable.
- schedules/departments/services: safe catalog/calendar RPCs; raw management via admin operations.
- Staff does not receive broad table permissions as a substitute for assignment-scoped operations.

## Migration preflight and postflight

Before each selected migration, inspect its prerequisites and object names against the hosted catalog. Use a restorable backup and save before-counts/IDs. Run each migration on a disposable clone first. Check duplicate keys, orphaned references, legacy nulls, trigger/function dependencies, and colliding policy names. If any preflight/assertion fails, stop. Never manually mark an unexecuted migration as applied.

After each selected migration, query the migration journal, relevant columns/constraints, function signatures/results/owner/security-definer/search-path/ACL, RLS flags/policies, and compare record IDs/counts to baseline. Test representative anon, patient, assigned/unassigned staff and admin claims in a nonproduction clone. Apply only the specifically reviewed pending migration set through normal Supabase migration tooling.

~~~sql
-- Read-only migration history
select version, name from supabase_migrations.schema_migrations order by version;

-- Read-only functions and execute ACLs
select p.proname, pg_catalog.pg_get_function_identity_arguments(p.oid) as arguments,
       pg_catalog.pg_get_function_result(p.oid) as result, p.prosecdef, p.proconfig, p.proacl,
       has_function_privilege('anon',p.oid,'EXECUTE') as anon_execute,
       has_function_privilege('authenticated',p.oid,'EXECUTE') as authenticated_execute
from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid=p.pronamespace
where n.nspname='public' order by p.proname, arguments;

-- Read-only columns and RLS flags
select c.relname as table_name, a.attname as column_name,
       pg_catalog.format_type(a.atttypid,a.atttypmod) as type, a.attnotnull
from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid=c.relnamespace
join pg_catalog.pg_attribute a on a.attrelid=c.oid
where n.nspname='public' and c.relkind='r' and a.attnum>0 and not a.attisdropped
order by c.relname,a.attnum;
select c.relname, c.relrowsecurity, c.relforcerowsecurity
from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relkind='r' order by c.relname;

-- Read-only RLS policies and constraints
select schemaname, tablename, policyname, permissive, roles, cmd, qual, with_check
from pg_catalog.pg_policies where schemaname='public' order by tablename,policyname;
select conrelid::regclass as table_name, conname, contype, pg_catalog.pg_get_constraintdef(oid)
from pg_catalog.pg_constraint where connamespace='public'::regnamespace order by 1,2;

-- Record data baseline and compare IDs, not counts alone
select count(*) as appointment_rows, count(distinct id) as appointment_ids,
       count(*) filter(where status='Pending') as pending,
       count(*) filter(where status='Confirmed') as confirmed
from public.appointments;
select count(*) as queue_rows, count(distinct id) as queue_ids,
       count(*) filter(where service_name='General' and department_id is null and service_id is null) as legacy_general_unassigned
from public.queue_records;
select id,service_date,service_name,queue_number,queue_number_int,status
from public.queue_records where service_name='General' order by id;
~~~

### Per-migration preflight, postflight, and rollback gates

The embedded SQL is authoritative for exact definitions. Where a file has no explicit preflight block, the external read-only checks below are required before staging it.

| Migration | Preflight before running | Postflight verification | Rollback consideration |
|---|---|---|---|
| 20261115154936 initial schema | Confirm this is a genuinely empty/new schema or exact baseline is absent; inspect Auth extensions/triggers and all colliding objects. Never run on populated hosted tables. | Expected 8 base tables, triggers/helpers/RLS/policies and RPC identities; validate no existing records were replaced. | Never drop baseline tables; revert only specific functions/policies after dependency review. |
| 20261116013759 phase B | Confirm base users/schedules/appointments and exact existing slot/book function signatures. | Profile update and slot functions, ownership checks and authenticated-only grants; profile data unchanged. | Restore prior function body/grants only; retain all account rows. |
| 20261116083223 patient terminology | Exact get_available_slots(date) signature/result/owner/config/ACL and predecessor history; Production history supplied for this review records version 20261116083223 as absent; its source remains a review-only draft and is not part of the active migration chain. | Same identity and return columns; authenticated-only execution; no row changes. | Restore original function from phase B with owner/search_path/ACL intact. |
| 20261116085254 admin operations | Verify baseline helpers/tables/columns and absence of duplicate RPC identities. | Admin summary/list/settings signatures, results, grants and internal admin checks. | Function-only correction; keep logs/settings/users. |
| 20261202120000 booking calendar | Verify exact old schedule/admin schedule functions; booking_periods and schedules.is_published absent or exact compatible shape; check duplicate dates/slots. | booking_periods constraints/RLS, publication RPCs/calendar returns, authenticated admin checks; schedule/appointment/queue IDs unchanged. | Retain publication flags/history; do not drop month records or publication data. |
| 20261202130000 Manila check-in | Verify prior admin_decide/check-in signatures, helper dependencies, owners/ACLs and status values. | private.queueease_today() uses Asia/Manila; admin decision and check-in preserve transaction and do not create queue on approval. | Restore only reviewed prior function bodies; do not revert to unsafe status/queue behavior. |
| 20261203100000 departments and workflows | Check all internal preflight statements and specifically legacy constraints/indexes, duplicates, appointment.email nullability, old queue records/status, and referenced schedules. Historical General rows must match baseline. | New department/service/assignment/counter/walk-in structures, FK/check/indexes, RLS and RPCs; General rows unchanged and null-linked; appointment IDs/statuses unchanged. | Keep new structures/history if used; do not remove relationships/assignments/queues; forward repair only. |
| 20261203110000 portal reads | Verify exact new workflow tables/columns and private admin/staff helpers. | Both zero-argument snapshot identities, jsonb results, authenticated grants only, internal role filters. | Restore prior function body only after callers coordinated; no table rollback. |
| 20261203120000 patient live queue | Verify queue department/service/priority/check-in columns and owner relationship. | Zero-argument jsonb function, auth.uid ownership and authenticated-only grant; no patient identity leakage. | Function-only correction; preserve queue records. |
| 20261203130000 descriptions/catalog | Verify department/service tables and description columns do not already exist incompatibly. | Description columns non-null/default; catalog/admin RPC signatures/results and grants. | Leave added descriptions/data in place; do not drop populated columns. |
| 20261203140000 admin/public snapshots and settings | Verify queue date helper, departments/services/settings/activity columns and dependencies. Confirm public RPC exact signature and projection. | Admin snapshot has required arrays; public snapshot has queue numbers/labels only; admin settings/activity actions authorized; PostgREST reload requested. | Function/ACL correction only; preserve settings/logs. |
| 20261203150000 scope corrections | Verify prior staff/admin/public RPC identities and assignment/priority-policy dependencies. | Staff arrays restricted to active assigned departments; priority verifier rejects null/invalid; legacy public projection remains safe; grants exact. | Restore only reviewed bodies; do not loosen assignment boundaries. |
| 20261203160000 staff account management | Run migration's preflight for users/admins/assignments/activity/helpers/columns; compare account/assignment baseline. | Admin account inventory and account activation signatures/grants; role removal/deactivation preserves and suspends assignments; audit rows present. | Restore prior RPC bodies only if no account actions occurred; retain assignment/audit history always. |
| 20261203170000 patient history | Run file preflight for tables and user/schedule/service relationship column types; compare appointment and General queue IDs. | Zero-arg own-history jsonb result, auth.uid filter, authenticated-only execute, no historical reassignment. | Function-only correction; retain all appointment/queue history. |
Rollback is forward-correction oriented. Do not drop tables, foreign keys, functions still referenced, or history-bearing records. Prepare a new reviewed migration to correct function bodies/grants while preserving audit/assignment/appointment/queue rows. For 20261203160000, restoring previous RPC bodies is appropriate only if no account actions ran; preserve audit and assignment history regardless.

## Archived embedded migration snapshot (14 files; historical reference only)

The SQL blocks below reproduce an earlier package snapshot. They are not guaranteed to match the current migration files and must not be treated as authoritative source for deployment. Use the actual files under `supabase/migrations/` for current review. This archive is reference material only, not a replay script.

### Migration 1/14 — 20261115154936_queueease_initial_schema.sql

**Safety:** Check hosted migration history first; never rerun an applied file. The exact SQL follows.

~~~sql
-- QueueEase PostgreSQL schema preparation.
-- Review before applying. This migration has NOT been run against Supabase.
-- Auth identities live in auth.users. This file creates profiles and app tables only;
-- it does not import MySQL rows or password hashes.

begin;

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to authenticated;

-- User identifiers are Auth UUIDs. A role value alone is insufficient for admin
-- authorization: an active row in administrators is also required.
create table public.users (
  id uuid primary key references auth.users (id) on delete cascade,
  full_name varchar(150) not null,
  email varchar(190) not null unique,
  contact_number varchar(30) not null,
  role text not null default 'user' check (role in ('user', 'admin')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.administrators (
  id uuid primary key references public.users (id) on delete cascade,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.schedules (
  id bigint generated by default as identity primary key,
  service_date date not null,
  time_slot varchar(80) not null,
  capacity integer not null check (capacity between 1 and 500),
  is_available boolean not null default true,
  schedule_date date,
  start_time time,
  end_time time,
  created_at timestamptz not null default now(),
  constraint uq_schedules_date_slot unique (service_date, time_slot)
);
create index idx_schedules_available_date on public.schedules (is_available, service_date);

create table public.appointments (
  id bigint generated by default as identity primary key,
  user_id uuid references public.users (id) on delete set null,
  schedule_id bigint not null references public.schedules (id),
  full_name varchar(150) not null,
  contact_number varchar(30) not null default '',
  email varchar(190) not null,
  purpose text not null,
  notes varchar(1000) not null default '',
  appointment_date date,
  time_slot varchar(50),
  details text,
  status text not null default 'Pending'
    check (status in ('Pending', 'Confirmed', 'Rejected', 'Completed', 'Cancelled')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index idx_appointments_user_date on public.appointments (user_id, created_at);
create index idx_appointments_schedule_status on public.appointments (schedule_id, status);

create table public.queue_records (
  id bigint generated by default as identity primary key,
  appointment_id bigint not null unique references public.appointments (id),
  queue_number varchar(20) not null,
  queue_number_int integer not null check (queue_number_int >= 0),
  service_date date not null,
  service_name varchar(80) not null default 'General',
  queue_date date,
  status text not null default 'Waiting'
    check (status in ('Waiting', 'Serving', 'Completed', 'Skipped', 'Cancelled')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint uq_queue_daily_number unique (service_date, service_name, queue_number_int)
);
create index idx_queue_order
  on public.queue_records (service_date, service_name, status, queue_number_int);
create index idx_queue_legacy_number on public.queue_records (queue_number);

create table public.activity_logs (
  id bigint generated by default as identity primary key,
  actor_type text not null check (actor_type in ('user', 'administrator', 'system')),
  actor_id uuid,
  action varchar(80) not null,
  entity_type varchar(40) not null,
  entity_id bigint,
  details jsonb,
  created_at timestamptz not null default now()
);
create index idx_activity_created on public.activity_logs (created_at);
create index idx_activity_entity on public.activity_logs (entity_type, entity_id);

create table public.notifications (
  id bigint generated by default as identity primary key,
  user_id uuid references public.users (id) on delete set null,
  recipient_role text not null default 'user' check (recipient_role in ('user', 'admin')),
  category text not null default 'system'
    check (category in ('appointments', 'queue_updates', 'announcements', 'system')),
  title varchar(120) not null,
  message text not null,
  event_key varchar(190) unique,
  is_read boolean not null default false,
  created_at timestamptz not null default now(),
  constraint notifications_recipient_check
    check ((recipient_role = 'user' and user_id is not null)
        or (recipient_role = 'admin' and user_id is not null))
);
create index idx_notifications_recipient_read
  on public.notifications (recipient_role, user_id, is_read, created_at);

create table public.system_settings (
  id integer generated by default as identity primary key,
  setting_name varchar(100) not null unique,
  setting_value varchar(255) not null default ''
);

-- These helpers are outside the exposed public API schema. Fixed search paths and
-- narrowly granted execution prevent caller-controlled name resolution.
create or replace function private.is_queueease_admin()
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, public
as $$
  select exists (
    select 1
    from public.users u
    join public.administrators a on a.id = u.id
    where u.id = auth.uid()
      and u.role = 'admin'
      and u.is_active
      and a.is_active
  );
$$;
revoke all on function private.is_queueease_admin() from public, anon;
grant execute on function private.is_queueease_admin() to authenticated;

create or replace function private.is_queueease_active_user()
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, public
as $$
  select exists (
    select 1 from public.users u
    where u.id = auth.uid() and u.role = 'user' and u.is_active
  );
$$;
revoke all on function private.is_queueease_active_user() from public, anon;
grant execute on function private.is_queueease_active_user() to authenticated;

create or replace function private.queueease_today()
returns date
language sql
stable
set search_path = pg_catalog
as $$
  select timezone('Asia/Taipei', now())::date;
$$;
revoke all on function private.queueease_today() from public, anon, authenticated;

create or replace function private.lock_queue_day(p_service_date date, p_service_name text)
returns void
language sql
volatile
set search_path = pg_catalog
as $$
  select pg_advisory_xact_lock(
    hashtextextended('queueease|' || p_service_date::text || '|' || p_service_name, 0)
  );
$$;
revoke all on function private.lock_queue_day(date, text) from public, anon, authenticated;

create or replace function private.next_queue_number(p_service_date date, p_service_name text)
returns integer
language plpgsql
volatile
set search_path = pg_catalog, public
as $$
declare
  v_next integer;
begin
  perform private.lock_queue_day(p_service_date, p_service_name);
  select coalesce(max(q.queue_number_int), 0) + 1
    into v_next
    from public.queue_records q
    where q.service_date = p_service_date and q.service_name = p_service_name;
  return v_next;
end;
$$;
revoke all on function private.next_queue_number(date, text) from public, anon, authenticated;

create or replace function private.write_notification(
  p_user_id uuid,
  p_recipient_role text,
  p_category text,
  p_title text,
  p_message text,
  p_event_key text
)
returns void
language sql
volatile
set search_path = pg_catalog, public
as $$
  insert into public.notifications
    (user_id, recipient_role, category, title, message, event_key)
  values (p_user_id, p_recipient_role, p_category, p_title, p_message, p_event_key)
  on conflict (event_key) do nothing;
$$;
revoke all on function private.write_notification(uuid, text, text, text, text, text)
  from public, anon, authenticated;

create or replace function private.write_activity(
  p_actor_id uuid,
  p_actor_type text,
  p_action text,
  p_entity_type text,
  p_entity_id bigint,
  p_details jsonb default null
)
returns void
language sql
volatile
set search_path = pg_catalog, public
as $$
  insert into public.activity_logs (actor_type, actor_id, action, entity_type, entity_id, details)
  values (p_actor_type, p_actor_id, p_action, p_entity_type, p_entity_id, p_details);
$$;
revoke all on function private.write_activity(uuid, text, text, text, bigint, jsonb)
  from public, anon, authenticated;

-- Auth email signup is required by QueueEase. Reject missing/oversized email
-- rather than creating blank or unusable public profile identities.
create or replace function public.validate_queueease_auth_email()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  -- Supabase anonymous users intentionally have no email; they get no QueueEase
  -- profile and cannot use authenticated QueueEase data operations.
  if new.is_anonymous then
    return new;
  end if;
  if new.email is null or btrim(new.email) = '' or char_length(new.email) > 190 then
    raise exception using
      errcode = '22023',
      message = 'QueueEase accounts require a valid email address of at most 190 characters.';
  end if;
  new.email := lower(btrim(new.email));
  return new;
end;
$$;
revoke all on function public.validate_queueease_auth_email() from public, anon, authenticated;

create trigger queueease_auth_email_required_insert
  before insert on auth.users
  for each row execute function public.validate_queueease_auth_email();
create trigger queueease_auth_email_required_update
  before update of email on auth.users
  for each row execute function public.validate_queueease_auth_email();

create or replace function public.handle_queueease_auth_user_created()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_full_name text;
  v_contact_number text;
begin
  if new.is_anonymous then
    return new;
  end if;
  -- Normal QueueEase signups must supply both profile fields. Metadata is
  -- untrusted client input: trim/collapse whitespace, reject controls and
  -- enforce bounds before creating the private profile. Anonymous Auth users
  -- intentionally return above without a QueueEase student profile.
  v_full_name := regexp_replace(btrim(coalesce(new.raw_user_meta_data ->> 'full_name', '')), '[[:space:]]+', ' ', 'g');
  v_contact_number := regexp_replace(btrim(coalesce(new.raw_user_meta_data ->> 'contact_number', '')), '[[:space:]]+', ' ', 'g');
  if v_full_name = '' or char_length(v_full_name) > 120
     or v_full_name ~ '[[:cntrl:]]'
     or v_contact_number = '' or char_length(v_contact_number) > 30
     or v_contact_number !~ '^[+0-9() .-]+$' then
    raise exception using errcode = '22023',
      message = 'QueueEase registration requires a valid full name and mobile number.';
  end if;
  insert into public.users (id, full_name, email, contact_number)
  values (
    new.id,
    v_full_name,
    new.email,
    v_contact_number
  );
  return new;
end;
$$;
revoke all on function public.handle_queueease_auth_user_created() from public, anon, authenticated;
create trigger on_auth_user_created_queueease
  after insert on auth.users
  for each row execute function public.handle_queueease_auth_user_created();

create or replace function public.sync_queueease_auth_email()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.users set email = new.email where id = new.id;
  return new;
end;
$$;
revoke all on function public.sync_queueease_auth_email() from public, anon, authenticated;
create trigger on_auth_email_updated_queueease
  after update of email on auth.users
  for each row when (old.email is distinct from new.email)
  execute function public.sync_queueease_auth_email();

-- A hard Auth deletion first anonymizes appointment snapshots and detaches the
-- records. Appointments and queue history remain; notification content is removed.
-- Admin identities must be demoted through trusted admin management first.
create or replace function public.preserve_queueease_history_before_user_delete()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.role = 'admin' then
    raise exception using errcode = '23514',
      message = 'Demote this administrator through a second active administrator before deleting the account.';
  end if;

  update public.queue_records q
     set status = 'Cancelled'
   where q.status in ('Waiting', 'Serving')
     and exists (
       select 1 from public.appointments a
       where a.id = q.appointment_id and a.user_id = old.id
     );

  update public.appointments
     set user_id = null,
         full_name = 'Deleted account',
         contact_number = '',
         email = 'deleted-' || replace(old.id::text, '-', '') || '@invalid.example',
         purpose = 'Account removed',
         notes = '',
         details = null,
         status = case when status in ('Pending', 'Confirmed') then 'Cancelled' else status end
   where user_id = old.id;

  delete from public.notifications where user_id = old.id;
  update public.activity_logs set actor_id = null where actor_id = old.id;
  return old;
end;
$$;
revoke all on function public.preserve_queueease_history_before_user_delete() from public, anon, authenticated;
create trigger preserve_queueease_history_on_user_delete
  before delete on public.users
  for each row execute function public.preserve_queueease_history_before_user_delete();

-- Preserve MySQL ON UPDATE timestamp behavior without granting timestamp control
-- to callers. Only tables with updated_at columns receive this trigger.
create or replace function private.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := pg_catalog.now();
  return new;
end;
$$;
revoke all on function private.set_updated_at() from public, anon, authenticated;
create trigger users_set_updated_at before update on public.users
  for each row execute function private.set_updated_at();
create trigger appointments_set_updated_at before update on public.appointments
  for each row execute function private.set_updated_at();
create trigger queue_records_set_updated_at before update on public.queue_records
  for each row execute function private.set_updated_at();

-- The profile email is Auth-owned; users may edit only their name and phone.
-- Role/active-state changes are available only through admin RPCs below.
create or replace function public.book_appointment(
  p_appointment_date date,
  p_time_slot text,
  p_purpose text,
  p_notes text default ''
)
returns bigint
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_uid uuid := auth.uid();
  v_user public.users%rowtype;
  v_schedule public.schedules%rowtype;
  v_count integer;
  v_id bigint;
begin
  if v_uid is null or not private.is_queueease_active_user() then
    raise exception using errcode = '42501', message = 'An active QueueEase user account is required.';
  end if;
  if p_purpose is null or btrim(p_purpose) = '' or char_length(btrim(p_purpose)) > 160 then
    raise exception using errcode = '22023', message = 'Purpose is required and must be at most 160 characters.';
  end if;
  if coalesce(char_length(p_notes), 0) > 1000 then
    raise exception using errcode = '22023', message = 'Notes must be at most 1000 characters.';
  end if;

  select * into v_user from public.users where id = v_uid and role = 'user' and is_active;
  if not found then
    raise exception using errcode = '42501', message = 'Only active user accounts may book appointments.';
  end if;

  if p_appointment_date is null or p_time_slot is null or btrim(p_time_slot) = '' then
    raise exception using errcode = '22023', message = 'Choose a valid appointment date and time slot.';
  end if;
  select * into v_schedule from public.schedules
    where service_date = p_appointment_date and time_slot = btrim(p_time_slot) for update;
  if not found or not v_schedule.is_available or v_schedule.service_date < private.queueease_today() then
    raise exception using errcode = 'P0002', message = 'That appointment time is unavailable.';
  end if;

  select count(*) into v_count from public.appointments
   where schedule_id = v_schedule.id and status in ('Pending', 'Confirmed');
  if v_count >= v_schedule.capacity then
    raise exception using errcode = '23514', message = 'That appointment time has reached capacity.';
  end if;

  insert into public.appointments
    (user_id, schedule_id, full_name, contact_number, email, purpose, notes,
     appointment_date, time_slot, details)
  values
    (v_uid, v_schedule.id, v_user.full_name, v_user.contact_number, v_user.email,
     btrim(p_purpose), coalesce(btrim(p_notes), ''), v_schedule.service_date,
     v_schedule.time_slot, btrim(p_purpose))
  returning id into v_id;

  perform private.write_notification(
    v_uid, 'user', 'appointments', 'Appointment requested',
    'Your appointment request for ' || v_schedule.service_date::text || ' at ' || v_schedule.time_slot || ' is awaiting approval.',
    'appointment-requested-' || v_id::text
  );
  perform private.write_activity(v_uid, 'user', 'appointment_requested', 'appointment', v_id);
  return v_id;
end;
$$;

create or replace function public.cancel_appointment(p_appointment_id bigint)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_uid uuid := auth.uid();
  v_schedule_id bigint;
  v_schedule public.schedules%rowtype;
  v_appointment public.appointments%rowtype;
  v_queue_status text;
begin
  if v_uid is null or not private.is_queueease_active_user() then
    raise exception using errcode = '42501', message = 'An active QueueEase user account is required.';
  end if;
  select schedule_id into v_schedule_id from public.appointments
    where id = p_appointment_id and user_id = v_uid;
  if not found then
    raise exception using errcode = 'P0002', message = 'Appointment not found.';
  end if;

  select * into v_schedule from public.schedules where id = v_schedule_id for update;
  perform private.lock_queue_day(v_schedule.service_date, 'General');
  select * into v_appointment from public.appointments
    where id = p_appointment_id and user_id = v_uid for update;
  if not found then
    raise exception using errcode = 'P0002', message = 'Appointment not found.';
  end if;
  if v_appointment.status not in ('Pending', 'Confirmed') then
    raise exception using errcode = '23514', message = 'This appointment can no longer be cancelled.';
  end if;

  select status into v_queue_status from public.queue_records
    where appointment_id = p_appointment_id for update;
  if v_queue_status = 'Serving' then
    raise exception using errcode = '23514', message = 'An appointment currently being served cannot be cancelled.';
  end if;

  update public.appointments set status = 'Cancelled' where id = p_appointment_id;
  update public.queue_records set status = 'Cancelled'
    where appointment_id = p_appointment_id and status = 'Waiting';
  perform private.write_notification(
    v_uid, 'user', 'appointments', 'Appointment cancelled',
    'Your appointment for ' || v_schedule.service_date::text || ' has been cancelled.',
    'appointment-cancelled-' || p_appointment_id::text
  );
  perform private.write_activity(v_uid, 'user', 'appointment_cancelled', 'appointment', p_appointment_id);
end;
$$;

create or replace function public.admin_decide_appointment(p_appointment_id bigint, p_status text)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_schedule_id bigint;
  v_schedule public.schedules%rowtype;
  v_appointment public.appointments%rowtype;
  v_count integer;
  v_number integer;
  v_queue_id bigint;
  v_queue_text text;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_status is null or p_status not in ('Confirmed', 'Rejected') then
    raise exception using errcode = '22023', message = 'Decision must be Confirmed or Rejected.';
  end if;
  select schedule_id into v_schedule_id from public.appointments where id = p_appointment_id;
  if not found then
    raise exception using errcode = 'P0002', message = 'Appointment not found.';
  end if;
  select * into v_schedule from public.schedules where id = v_schedule_id for update;
  perform private.lock_queue_day(v_schedule.service_date, 'General');
  select * into v_appointment from public.appointments where id = p_appointment_id for update;
  if not found or v_appointment.status <> 'Pending' then
    raise exception using errcode = '23514', message = 'This request is no longer pending.';
  end if;

  if p_status = 'Confirmed' then
    select count(*) into v_count from public.appointments
      where schedule_id = v_schedule.id and status in ('Pending', 'Confirmed');
    if v_count > v_schedule.capacity then
      raise exception using errcode = '23514', message = 'Schedule capacity is below its active bookings.';
    end if;
    v_number := private.next_queue_number(v_schedule.service_date, 'General');
    v_queue_text := 'Q-' || lpad(v_number::text, 3, '0');
    insert into public.queue_records
      (appointment_id, queue_number, queue_number_int, service_date, service_name, queue_date)
    values
      (p_appointment_id, v_queue_text, v_number, v_schedule.service_date, 'General', v_schedule.service_date)
    returning id into v_queue_id;
  end if;

  update public.appointments set status = p_status where id = p_appointment_id;
  perform private.write_notification(
    v_appointment.user_id, 'user', 'appointments', 'Appointment update',
    case when p_status = 'Confirmed'
      then 'Your appointment for ' || v_appointment.purpose || ' on ' || v_schedule.service_date::text || ' at ' || v_schedule.time_slot || ' has been confirmed.'
      else 'Your appointment for ' || v_appointment.purpose || ' on ' || v_schedule.service_date::text || ' at ' || v_schedule.time_slot || ' was not approved.'
    end,
    'appointment-' || p_appointment_id::text || '-' || lower(p_status)
  );
  perform private.write_activity(auth.uid(), 'administrator', 'appointment_' || lower(p_status), 'appointment', p_appointment_id);
  return jsonb_build_object('appointment_id', p_appointment_id, 'status', p_status,
    'queue_id', v_queue_id, 'queue_number', v_queue_text);
end;
$$;

create or replace function public.admin_upsert_schedule(
  p_service_date date,
  p_time_slot text,
  p_capacity integer,
  p_is_available boolean default true
)
returns bigint
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_schedule public.schedules%rowtype;
  v_booked integer;
  v_id bigint;
  v_changed boolean := false;
  v_message text;
  v_user record;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_service_date is null or p_service_date < private.queueease_today()
     or p_time_slot is null or btrim(p_time_slot) = '' or char_length(btrim(p_time_slot)) > 80
     or p_capacity is null or p_capacity < 1 or p_capacity > 500 or p_is_available is null then
    raise exception using errcode = '22023', message = 'Provide a future/today date, valid time slot, capacity 1–500, and availability.';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(
    'queueease-schedule|' || p_service_date::text || '|' || btrim(p_time_slot), 0));
  select * into v_schedule from public.schedules
    where service_date = p_service_date and time_slot = btrim(p_time_slot) for update;
  if found then
    select count(*) into v_booked from public.appointments
      where schedule_id = v_schedule.id and status in ('Pending', 'Confirmed');
    if p_capacity < v_booked then
      raise exception using errcode = '23514', message = 'Capacity cannot be lower than active bookings.';
    end if;
    v_changed := v_schedule.capacity <> p_capacity or v_schedule.is_available <> p_is_available;
    update public.schedules set capacity = p_capacity, is_available = p_is_available
      where id = v_schedule.id returning id into v_id;
    if v_changed then
      v_message := case when p_is_available
        then 'The schedule for ' || p_service_date::text || ' at ' || btrim(p_time_slot) || ' was updated.'
        else 'The schedule for ' || p_service_date::text || ' at ' || btrim(p_time_slot) || ' is now unavailable. Contact the clinic about your appointment.'
      end;
      for v_user in
        select distinct user_id from public.appointments
          where schedule_id = v_id and user_id is not null and status in ('Pending', 'Confirmed')
      loop
        perform private.write_notification(v_user.user_id, 'user', 'appointments', 'Schedule update', v_message,
          'schedule-update-' || v_id::text || '-' || p_capacity::text || '-' || p_is_available::text || '-' || v_user.user_id::text);
      end loop;
    end if;
  else
    insert into public.schedules (service_date, time_slot, capacity, is_available)
      values (p_service_date, btrim(p_time_slot), p_capacity, p_is_available)
      returning id into v_id;
  end if;
  perform private.write_activity(auth.uid(), 'administrator', 'schedule_saved', 'schedule', v_id);
  return v_id;
end;
$$;

create or replace function public.admin_set_queue_status(p_queue_id bigint, p_status text)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_record public.queue_records%rowtype;
  v_user_id uuid;
  v_next record;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_status is null or p_status not in ('Serving', 'Completed', 'Skipped', 'Cancelled') then
    raise exception using errcode = '22023', message = 'Unsupported queue status.';
  end if;
  select * into v_record from public.queue_records where id = p_queue_id;
  if not found then
    raise exception using errcode = 'P0002', message = 'Queue record not found.';
  end if;
  perform private.lock_queue_day(v_record.service_date, v_record.service_name);
  select * into v_record from public.queue_records where id = p_queue_id for update;
  if (v_record.status = 'Waiting' and p_status not in ('Serving', 'Skipped', 'Cancelled'))
     or (v_record.status = 'Serving' and p_status not in ('Completed', 'Skipped', 'Cancelled')) then
    raise exception using errcode = '23514', message = 'This queue record cannot make that status transition.';
  end if;
  if p_status = 'Serving' and exists (
    select 1 from public.queue_records q where q.service_date = v_record.service_date
      and q.service_name = v_record.service_name and q.status = 'Serving' and q.id <> v_record.id
  ) then
    raise exception using errcode = '23514', message = 'Complete or skip the current number before calling another.';
  end if;

  update public.queue_records set status = p_status where id = p_queue_id;
  if p_status = 'Completed' then
    update public.appointments set status = 'Completed' where id = v_record.appointment_id;
  elsif p_status = 'Cancelled' then
    update public.appointments set status = 'Cancelled' where id = v_record.appointment_id;
  end if;
  select user_id into v_user_id from public.appointments where id = v_record.appointment_id;
  if v_user_id is not null then
    perform private.write_notification(v_user_id, 'user', 'queue_updates', 'Queue status update',
      case when p_status = 'Completed'
        then 'Your queue number ' || v_record.queue_number || ' has been completed.'
        when p_status = 'Skipped'
        then 'Your queue number ' || v_record.queue_number || ' was skipped. Please ask staff for assistance.'
        else 'Your queue number ' || v_record.queue_number || ' is now ' || lower(p_status) || '.'
      end,
      'queue-status-' || p_queue_id::text || '-' || lower(p_status));
  end if;
  if p_status = 'Serving' then
    select q.id, q.queue_number into v_next from public.queue_records q
      where q.service_date = v_record.service_date and q.service_name = v_record.service_name
        and q.status = 'Waiting' order by q.queue_number_int limit 1;
    if found then
      select a.user_id into v_user_id from public.appointments a
        join public.queue_records q on q.appointment_id = a.id where q.id = v_next.id;
      if v_user_id is not null then
        perform private.write_notification(v_user_id, 'user', 'queue_updates', 'Your turn is coming soon',
          'The clinic is serving ' || v_record.queue_number || '. Your queue number ' || v_next.queue_number || ' is next; please be ready.',
          'queue-approaching-after-' || p_queue_id::text || '-for-' || v_next.id::text);
      end if;
    end if;
  end if;
  perform private.write_activity(auth.uid(), 'administrator', 'queue_' || lower(p_status), 'queue_record', p_queue_id);
end;
$$;

create or replace function public.admin_skip_current_queue()
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_id bigint;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  select id into v_id from public.queue_records
    where service_date = private.queueease_today() and service_name = 'General' and status = 'Serving'
    order by queue_number_int limit 1;
  if v_id is null then
    raise exception using errcode = 'P0002', message = 'There is no currently serving queue number to skip.';
  end if;
  perform public.admin_set_queue_status(v_id, 'Skipped');
end;
$$;

create or replace function public.admin_advance_queue()
returns text
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_today date := private.queueease_today();
  v_current public.queue_records%rowtype;
  v_next public.queue_records%rowtype;
  v_following_id bigint;
  v_following_number text;
  v_user_id uuid;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  perform private.lock_queue_day(v_today, 'General');

  select * into v_current from public.queue_records
    where service_date = v_today and service_name = 'General' and status = 'Serving'
    order by queue_number_int limit 1 for update;
  if found then
    update public.queue_records set status = 'Completed' where id = v_current.id;
    update public.appointments set status = 'Completed' where id = v_current.appointment_id;
    select user_id into v_user_id from public.appointments where id = v_current.appointment_id;
    if v_user_id is not null then
      perform private.write_notification(v_user_id, 'user', 'queue_updates', 'Queue visit completed',
        'Your queue number ' || v_current.queue_number || ' has been completed.',
        'queue-status-' || v_current.id::text || '-completed');
    end if;
    perform private.write_activity(auth.uid(), 'administrator', 'queue_completed', 'queue_record', v_current.id);
  end if;

  select * into v_next from public.queue_records
    where service_date = v_today and service_name = 'General' and status = 'Waiting'
    order by queue_number_int limit 1 for update;
  if not found then
    return null;
  end if;
  update public.queue_records set status = 'Serving' where id = v_next.id;
  select user_id into v_user_id from public.appointments where id = v_next.appointment_id;
  if v_user_id is not null then
    perform private.write_notification(v_user_id, 'user', 'queue_updates', 'Your turn is now',
      'Your queue number ' || v_next.queue_number || ' is now being served.',
      'queue-serving-' || v_next.id::text);
  end if;

  select q.id, q.queue_number into v_following_id, v_following_number from public.queue_records q
    where q.service_date = v_today and q.service_name = 'General' and q.status = 'Waiting'
    order by q.queue_number_int limit 1;
  if found then
    select a.user_id into v_user_id from public.appointments a
      join public.queue_records q on q.appointment_id = a.id
      where q.id = v_following_id;
    if v_user_id is not null then
      perform private.write_notification(v_user_id, 'user', 'queue_updates', 'Your turn is coming soon',
        'The clinic is serving ' || v_next.queue_number || '. Your queue number ' || v_following_number || ' is next; please be ready.',
        'queue-approaching-after-' || v_next.id::text || '-for-' || v_following_id::text);
    end if;
  end if;
  perform private.write_activity(auth.uid(), 'administrator', 'queue_called', 'queue_record', v_next.id);
  return v_next.queue_number;
end;
$$;

create or replace function public.admin_publish_announcement(p_title text, p_message text)
returns integer
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_user record;
  v_count integer := 0;
  v_event text;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_title is null or btrim(p_title) = '' or char_length(btrim(p_title)) > 120
     or p_message is null or btrim(p_message) = '' or char_length(btrim(p_message)) > 3000 then
    raise exception using errcode = '22023', message = 'Title and announcement are required and must fit their length limits.';
  end if;
  v_event := 'announcement-' || gen_random_uuid()::text;
  for v_user in select id from public.users where role = 'user' and is_active loop
    perform private.write_notification(v_user.id, 'user', 'announcements', btrim(p_title), btrim(p_message),
      v_event || '-user-' || v_user.id::text);
    v_count := v_count + 1;
  end loop;
  perform private.write_activity(auth.uid(), 'administrator', 'announcement_published', 'announcement', null,
    jsonb_build_object('title', btrim(p_title), 'recipient_count', v_count));
  return v_count;
end;
$$;

create or replace function public.admin_set_user_active(p_user_id uuid, p_is_active boolean)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_updated uuid;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_user_id is null or p_is_active is null or p_user_id = auth.uid() then
    raise exception using errcode = '22023', message = 'Choose another user and a valid account status.';
  end if;
  update public.users set is_active = p_is_active
    where id = p_user_id and role = 'user' returning id into v_updated;
  if v_updated is null then
    raise exception using errcode = 'P0002', message = 'User account not found.';
  end if;
  perform private.write_activity(auth.uid(), 'administrator',
    case when p_is_active then 'user_activated' else 'user_deactivated' end, 'user', null,
    jsonb_build_object('user_id', p_user_id));
end;
$$;

-- Only an already-authorized admin can promote/demote another active account.
-- Self-promotion/self-demotion is prohibited; the final active admin cannot be removed.
-- The first administrator must be provisioned by the project owner in SQL Editor
-- after the intended Auth account has signed up; no browser-callable bootstrap exists.
create or replace function public.admin_set_administrator(p_user_id uuid, p_enabled boolean)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  v_target public.users%rowtype;
  v_admin_count integer;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_user_id is null or p_enabled is null or p_user_id = auth.uid() then
    raise exception using errcode = '22023', message = 'Choose another account and a valid administrator action.';
  end if;
  perform pg_advisory_xact_lock(749236144);
  select * into v_target from public.users where id = p_user_id for update;
  if not found or not v_target.is_active then
    raise exception using errcode = 'P0002', message = 'An active target account is required.';
  end if;
  if not p_enabled and (v_target.role <> 'admin'
     or not exists (select 1 from public.administrators where id = p_user_id and is_active)) then
    raise exception using errcode = 'P0002', message = 'Administrator account not found.';
  end if;

  if p_enabled then
    update public.users set role = 'admin' where id = p_user_id;
    insert into public.administrators (id, is_active) values (p_user_id, true)
      on conflict (id) do update set is_active = true;
  else
    select count(*) into v_admin_count from public.users u
      join public.administrators a on a.id = u.id
      where u.role = 'admin' and u.is_active and a.is_active;
    if v_admin_count <= 1 then
      raise exception using errcode = '23514', message = 'The last active administrator cannot be removed.';
    end if;
    delete from public.administrators where id = p_user_id;
    update public.users set role = 'user' where id = p_user_id;
  end if;
  perform private.write_activity(auth.uid(), 'administrator',
    case when p_enabled then 'administrator_granted' else 'administrator_revoked' end,
    'user', null, jsonb_build_object('user_id', p_user_id));
end;
$$;

-- Anonymous queue monitoring exposes queue numbers/status only, never appointment
-- identifiers or patient/profile fields. Authenticated users also receive their own
-- current queue summary after an explicit active-user check.
create or replace function public.public_queue_snapshot()
returns jsonb
language plpgsql
stable
security definer
set search_path = pg_catalog, public
as $$
declare
  v_today date := private.queueease_today();
  v_uid uuid := auth.uid();
  v_serving text;
  v_waiting jsonb;
  v_your_queue jsonb := null;
  v_mine record;
  v_ahead integer;
begin
  select 'Q-' || lpad(q.queue_number_int::text, 3, '0') into v_serving
    from public.queue_records q
    where q.service_date = v_today and q.service_name = 'General' and q.status = 'Serving'
    order by q.queue_number_int limit 1;

  select coalesce(jsonb_agg(
      jsonb_build_object('queue_number', 'Q-' || lpad(q.queue_number_int::text, 3, '0'))
      order by q.queue_number_int), '[]'::jsonb)
    into v_waiting
    from public.queue_records q
    where q.service_date = v_today and q.service_name = 'General' and q.status = 'Waiting';

  if v_uid is not null and private.is_queueease_active_user() then
    select q.queue_number_int, q.status into v_mine
      from public.queue_records q join public.appointments a on a.id = q.appointment_id
      where a.user_id = v_uid and q.service_date = v_today
        and q.service_name = 'General' and q.status in ('Waiting', 'Serving')
      order by q.queue_number_int limit 1;
    if found then
      select count(*) into v_ahead from public.queue_records q
        where q.service_date = v_today and q.service_name = 'General'
          and q.status = 'Waiting' and q.queue_number_int < v_mine.queue_number_int;
      v_your_queue := jsonb_build_object(
        'queue_number', 'Q-' || lpad(v_mine.queue_number_int::text, 3, '0'),
        'status', v_mine.status,
        'people_ahead', v_ahead
      );
    end if;
  end if;

  return jsonb_build_object(
    'currently_serving', v_serving,
    'waiting', v_waiting,
    'your_queue', v_your_queue,
    'updated_at', now()
  );
end;
$$;

-- RLS applies to every exposed public table. Authenticated users receive no direct
-- INSERT/DELETE rights and no application table gets unrestricted client writes.
alter table public.users enable row level security;
alter table public.administrators enable row level security;
alter table public.schedules enable row level security;
alter table public.appointments enable row level security;
alter table public.queue_records enable row level security;
alter table public.activity_logs enable row level security;
alter table public.notifications enable row level security;
alter table public.system_settings enable row level security;

-- Explicitly clear inherited/default grants for all roles before restoring only
-- the narrow application grants below (including PostgreSQL PUBLIC).
revoke all privileges on table
  public.users, public.administrators, public.schedules, public.appointments,
  public.queue_records, public.activity_logs, public.notifications, public.system_settings
from public, anon, authenticated;
revoke all privileges on all sequences in schema public from public, anon, authenticated;

grant select on public.schedules to anon;
grant select on public.users, public.administrators, public.schedules,
  public.appointments, public.queue_records, public.activity_logs,
  public.notifications, public.system_settings to authenticated;
grant update (full_name, contact_number) on public.users to authenticated;
grant update (is_read) on public.notifications to authenticated;

create policy users_read_self_or_admin on public.users
  for select to authenticated
  using ((select auth.uid()) = id or (select private.is_queueease_admin()));
create policy users_update_self_or_admin on public.users
  for update to authenticated
  using (
    ((select auth.uid()) = id and (select private.is_queueease_active_user()))
    or (select private.is_queueease_admin())
  )
  with check (
    ((select auth.uid()) = id and (select private.is_queueease_active_user()))
    or (select private.is_queueease_admin())
  );

create policy administrators_read_admin_only on public.administrators
  for select to authenticated
  using ((select private.is_queueease_admin()));

create policy schedules_read_available_anon on public.schedules
  for select to anon using (is_available);
create policy schedules_read_available_authenticated on public.schedules
  for select to authenticated
  using (is_available or (select private.is_queueease_admin()));

create policy appointments_read_owner_or_admin on public.appointments
  for select to authenticated
  using (
    (user_id = (select auth.uid()) and (select private.is_queueease_active_user()))
    or (select private.is_queueease_admin())
  );

create policy queue_records_read_owner_or_admin on public.queue_records
  for select to authenticated
  using (
    (select private.is_queueease_admin())
    or (
      (select private.is_queueease_active_user())
      and exists (
        select 1 from public.appointments ap
        where ap.id = queue_records.appointment_id and ap.user_id = (select auth.uid())
      )
    )
  );

create policy activity_logs_read_admin_only on public.activity_logs
  for select to authenticated
  using ((select private.is_queueease_admin()));

create policy notifications_read_recipient on public.notifications
  for select to authenticated
  using (
    (user_id = (select auth.uid()) and recipient_role = 'user'
      and (select private.is_queueease_active_user()))
    or (user_id = (select auth.uid()) and recipient_role = 'admin'
      and (select private.is_queueease_admin()))
    or (category = 'announcements' and (select private.is_queueease_admin()))
  );
create policy notifications_mark_recipient_read on public.notifications
  for update to authenticated
  using (
    (user_id = (select auth.uid()) and recipient_role = 'user'
      and (select private.is_queueease_active_user()))
    or (user_id = (select auth.uid()) and recipient_role = 'admin'
      and (select private.is_queueease_admin()))
  )
  with check (
    (user_id = (select auth.uid()) and recipient_role = 'user'
      and (select private.is_queueease_active_user()))
    or (user_id = (select auth.uid()) and recipient_role = 'admin'
      and (select private.is_queueease_admin()))
  );

create policy system_settings_admin_only on public.system_settings
  for select to authenticated
  using ((select private.is_queueease_admin()));

-- Only these RPCs are callable by authenticated clients. Each performs its own
-- identity/role/ownership checks and writes all related rows in one transaction.
revoke all on function public.book_appointment(date, text, text, text) from public, anon, authenticated;
grant execute on function public.book_appointment(date, text, text, text) to authenticated;
revoke all on function public.cancel_appointment(bigint) from public, anon, authenticated;
grant execute on function public.cancel_appointment(bigint) to authenticated;
revoke all on function public.admin_decide_appointment(bigint, text) from public, anon, authenticated;
grant execute on function public.admin_decide_appointment(bigint, text) to authenticated;
revoke all on function public.admin_upsert_schedule(date, text, integer, boolean) from public, anon, authenticated;
grant execute on function public.admin_upsert_schedule(date, text, integer, boolean) to authenticated;
revoke all on function public.admin_set_queue_status(bigint, text) from public, anon, authenticated;
grant execute on function public.admin_set_queue_status(bigint, text) to authenticated;
revoke all on function public.admin_skip_current_queue() from public, anon, authenticated;
grant execute on function public.admin_skip_current_queue() to authenticated;
revoke all on function public.admin_advance_queue() from public, anon, authenticated;
grant execute on function public.admin_advance_queue() to authenticated;
revoke all on function public.admin_publish_announcement(text, text) from public, anon, authenticated;
grant execute on function public.admin_publish_announcement(text, text) to authenticated;
revoke all on function public.admin_set_user_active(uuid, boolean) from public, anon, authenticated;
grant execute on function public.admin_set_user_active(uuid, boolean) to authenticated;
revoke all on function public.admin_set_administrator(uuid, boolean) from public, anon, authenticated;
grant execute on function public.admin_set_administrator(uuid, boolean) to authenticated;
revoke all on function public.public_queue_snapshot() from public, anon, authenticated;
grant execute on function public.public_queue_snapshot() to anon, authenticated;

commit;

~~~

### Migration 2/14 — 20261116013759_queueease_phase_b_user_operations.sql

**Safety:** Check hosted migration history first; never rerun an applied file. The exact SQL follows.

~~~sql
-- QueueEase Phase B: student slot aggregation and self-service profiles.
-- Prepared locally for review. This migration has NOT been executed or applied.
--
-- Capacity-consuming appointment statuses MUST stay in sync with
-- public.book_appointment(): Pending and Confirmed.

begin;

-- Returns available schedules and aggregate capacity counts only. Appointment
-- rows are read inside a SECURITY DEFINER function because student RLS must not
-- expose other students' appointments. No appointment IDs or personal fields
-- are returned. Counts are advisory: book_appointment() repeats the capacity
-- check while locking the schedule row before it writes. Date filtering uses
-- the existing private.queueease_today() helper without modifying it.
create function public.get_available_slots(
  p_service_date date default null
)
returns table (
  schedule_id bigint,
  service_date date,
  time_slot text,
  capacity integer,
  booked integer,
  remaining integer,
  is_available boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or not private.is_queueease_active_user() then
    raise exception using
      errcode = '42501',
      message = 'An active QueueEase student account is required.';
  end if;

  if p_service_date is not null
     and p_service_date < private.queueease_today() then
    raise exception using
      errcode = '22023',
      message = 'Choose a date that is today or later in the QueueEase timezone.';
  end if;

  return query
  select
    s.id,
    s.service_date,
    s.time_slot::text,
    s.capacity,
    count(a.id)::integer as booked,
    greatest(s.capacity - count(a.id)::integer, 0) as remaining,
    s.is_available
  from public.schedules as s
  left join public.appointments as a
    on a.schedule_id = s.id
   and a.status in ('Pending', 'Confirmed')
  where s.is_available
    and s.service_date >= private.queueease_today()
    and (p_service_date is null or s.service_date = p_service_date)
  group by s.id, s.service_date, s.time_slot, s.capacity, s.is_available
  order by s.service_date, s.time_slot;
end;
$$;

-- Own SECURITY DEFINER RPCs by the trusted Supabase project database owner.
-- On Supabase SQL Editor this is normally postgres. The role must be trusted,
-- not client assumable, and must own/have rights to the referenced objects.
alter function public.get_available_slots(date) owner to postgres;
revoke all on function public.get_available_slots(date)
  from public, anon, authenticated;
grant execute on function public.get_available_slots(date) to authenticated;

-- Profile writes are self-scoped. No target user ID, email, Auth UUID, role,
-- active flag, or administrator field is accepted from the caller. Name
-- normalization/validation matches the signup trigger. Contact normalization
-- and its 30-character bound match signup, with an additional Philippine mobile
-- shape check because signup currently accepts malformed punctuation-only
-- strings. The existing users_set_updated_at trigger updates updated_at.
create function public.update_queueease_profile(
  p_full_name text,
  p_contact_number text
)
returns table (
  profile_id uuid,
  full_name text,
  email text,
  contact_number text,
  updated_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_full_name text;
  v_contact_number text;
  v_contact_compact text;
  v_profile public.users%rowtype;
begin
  if v_uid is null
     or not (private.is_queueease_active_user() or private.is_queueease_admin()) then
    raise exception using
      errcode = '42501',
      message = 'An active QueueEase account is required.';
  end if;

  v_full_name := pg_catalog.regexp_replace(
    pg_catalog.btrim(coalesce(p_full_name, '')),
    '[[:space:]]+', ' ', 'g'
  );
  v_contact_number := pg_catalog.regexp_replace(
    pg_catalog.btrim(coalesce(p_contact_number, '')),
    '[[:space:]]+', ' ', 'g'
  );
  -- Accept common Philippine mobile forms: 09XXXXXXXXX, 9XXXXXXXXX,
  -- 639XXXXXXXXX, and +639XXXXXXXXX. Spaces, parentheses, dots, and hyphens
  -- may separate digits but are removed for format validation.
  v_contact_compact := pg_catalog.regexp_replace(v_contact_number, '[() .-]', '', 'g');

  if v_full_name = ''
     or pg_catalog.char_length(v_full_name) > 120
     or v_full_name ~ '[[:cntrl:]]'
     or v_contact_number = ''
     or pg_catalog.char_length(v_contact_number) > 30
     or v_contact_compact !~ '^(\+63|63|0)?9[0-9]{9}$' then
    raise exception using
      errcode = '22023',
      message = 'Provide a valid full name and mobile number.';
  end if;

  update public.users as u
     set full_name = v_full_name,
         contact_number = v_contact_number
   where u.id = v_uid
     and u.is_active
     and u.role in ('user', 'admin')
  returning u.* into v_profile;

  if not found then
    raise exception using
      errcode = '42501',
      message = 'The active QueueEase profile could not be updated.';
  end if;

  perform private.write_activity(
    v_uid,
    case when v_profile.role = 'admin' then 'administrator' else 'user' end,
    'profile_updated',
    'user',
    null::bigint,
    null::jsonb
  );

  return query
  select v_profile.id,
         v_profile.full_name::text,
         v_profile.email::text,
         v_profile.contact_number::text,
         v_profile.updated_at;
end;
$$;

-- Own the profile SECURITY DEFINER RPC by the trusted Supabase project owner.
alter function public.update_queueease_profile(text, text) owner to postgres;

-- Direct authenticated column updates are revoked so validation cannot be
-- bypassed with PostgREST table updates. The existing self/admin RLS policy
-- remains enabled as defense in depth; the SECURITY DEFINER RPC performs its
-- own auth.uid(), active-account, and self-row checks.
revoke update (full_name, contact_number) on table public.users
  from public, anon, authenticated;
revoke update on table public.users from public, anon, authenticated;
revoke all on function public.update_queueease_profile(text, text)
  from public, anon, authenticated;
grant execute on function public.update_queueease_profile(text, text)
  to authenticated;

commit;

-- COMPLETE ROLLBACK SCRIPT (separate approval required; run only after
-- reverting any frontend callers and checking for dependent database objects):
--
-- begin;
-- drop function public.update_queueease_profile(text, text);
-- drop function public.get_available_slots(date);
-- grant update (full_name, contact_number) on table public.users to authenticated;
-- commit;
--
-- Since the draft uses CREATE FUNCTION (not CREATE OR REPLACE), this removes
-- only RPCs introduced by this draft and restores the pre-draft narrow profile
-- update grant. It does not change the date helper, table data, or RLS policies.
-- Direct profile writes should be restored only if the application intentionally
-- returns to direct PostgREST updates; RLS still limits which row, but direct
-- writes bypass this RPC's normalization and stricter Philippine mobile check.

~~~

### Migration 3/14 — 20261116083223_queueease_patient_terminology.sql

**Safety:** Check hosted migration history first; never rerun an applied file. The exact SQL follows.

~~~sql
-- QueueEase hospital patient terminology alignment.
-- Replaces only the existing slot RPC's patient-facing authorization message.
-- The database role remains `user` for normal patient accounts; no records,
-- tables, RLS policies, or administrator authorization are changed.
-- REVIEW LOCALLY. Do not apply without explicit approval.

begin;

create or replace function public.get_available_slots(
  p_service_date date default null
)
returns table (
  schedule_id bigint,
  service_date date,
  time_slot text,
  capacity integer,
  booked integer,
  remaining integer,
  is_available boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or not private.is_queueease_active_user() then
    raise exception using
      errcode = '42501',
      message = 'An active QueueEase patient account is required.';
  end if;

  if p_service_date is not null
     and p_service_date < private.queueease_today() then
    raise exception using
      errcode = '22023',
      message = 'Choose a date that is today or later in the QueueEase timezone.';
  end if;

  return query
  select
    s.id,
    s.service_date,
    s.time_slot::text,
    s.capacity,
    count(a.id)::integer as booked,
    greatest(s.capacity - count(a.id)::integer, 0) as remaining,
    s.is_available
  from public.schedules as s
  left join public.appointments as a
    on a.schedule_id = s.id
   and a.status in ('Pending', 'Confirmed')
  where s.is_available
    and s.service_date >= private.queueease_today()
    and (p_service_date is null or s.service_date = p_service_date)
  group by s.id, s.service_date, s.time_slot, s.capacity, s.is_available
  order by s.service_date, s.time_slot;
end;
$$;

-- CREATE OR REPLACE preserves the existing function owner and ACL; reassert the
-- reviewed owner and intended authenticated-only execution grants explicitly.
alter function public.get_available_slots(date) owner to postgres;
revoke all on function public.get_available_slots(date)
  from public, anon, authenticated;
grant execute on function public.get_available_slots(date) to authenticated;

commit;

-- Rollback (separate approval required): restore the original function body from
-- 20261116013759_queueease_phase_b_user_operations.sql, including its original
-- message, while retaining SECURITY DEFINER, empty search_path, postgres owner,
-- and authenticated-only EXECUTE grant.
~~~

### Migration 4/14 — 20261116085254_queueease_admin_operations.sql

**Safety:** Check hosted migration history first; never rerun an applied file. The exact SQL follows.

~~~sql
-- QueueEase administrator read aggregates and system-setting writes.
-- Local draft only. Do not apply without explicit review and approval.

begin;

-- Prevent frontend clients from bypassing the filtered settings RPC with a
-- direct PostgREST SELECT. The table's existing admin-only RLS policy remains
-- enabled, and trusted SECURITY DEFINER RPCs owned by postgres retain access.
revoke select, insert, update, delete, truncate, references, trigger
  on table public.system_settings from public, anon, authenticated;

-- Compact aggregate data for the existing admin dashboard. The function
-- performs its own database-side administrator check and returns no patient
-- names, contact details, appointment IDs, or other row-level records.
create function public.admin_dashboard_summary()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_today date := private.queueease_today();
  v_stats jsonb;
  v_capacity jsonb;
  v_analytics jsonb;
  v_attention jsonb;
  v_reports jsonb;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;

  select jsonb_build_object(
    'total_users', (select count(*) from public.users u where u.role = 'user'),
    'total_appointments', (select count(*) from public.appointments),
    'today_appointments', (select count(*) from public.appointments a
      join public.schedules s on s.id = a.schedule_id
      where coalesce(a.appointment_date, s.service_date) = v_today),
    'pending_appointments', (select count(*) from public.appointments a where a.status = 'Pending'),
    'confirmed_today', (select count(*) from public.appointments a
      join public.schedules s on s.id = a.schedule_id
      where a.status = 'Confirmed' and coalesce(a.appointment_date, s.service_date) = v_today),
    'completed_today', (select count(*) from public.appointments a
      join public.schedules s on s.id = a.schedule_id
      where a.status = 'Completed' and coalesce(a.appointment_date, s.service_date) = v_today),
    'cancelled_today', (select count(*) from public.appointments a
      join public.schedules s on s.id = a.schedule_id
      where a.status = 'Cancelled' and coalesce(a.appointment_date, s.service_date) = v_today),
    'rejected_today', (select count(*) from public.appointments a
      join public.schedules s on s.id = a.schedule_id
      where a.status = 'Rejected' and coalesce(a.appointment_date, s.service_date) = v_today),
    'waiting', (select count(*) from public.queue_records q
      where q.service_date = v_today and q.service_name = 'General' and q.status = 'Waiting'),
    'serving', (select count(*) from public.queue_records q
      where q.service_date = v_today and q.service_name = 'General' and q.status = 'Serving')
  ) into v_stats;

  select jsonb_build_object(
    'total', coalesce(sum(s.capacity), 0),
    'booked', coalesce(sum(b.booked), 0),
    'available', coalesce(sum(greatest(s.capacity - b.booked, 0)), 0)
  ) into v_capacity
  from public.schedules s
  cross join lateral (
    select count(*)::integer as booked from public.appointments a
    where a.schedule_id = s.id and a.status in ('Pending', 'Confirmed')
  ) b
  where s.service_date >= v_today;

  select jsonb_build_object(
    'Pending', count(*) filter (where a.status = 'Pending'),
    'Confirmed', count(*) filter (where a.status = 'Confirmed'),
    'Rejected', count(*) filter (where a.status = 'Rejected'),
    'Completed', count(*) filter (where a.status = 'Completed'),
    'Cancelled', count(*) filter (where a.status = 'Cancelled')
  ) into v_analytics
  from public.appointments a
  where a.created_at >= now() - interval '30 days';

  select jsonb_build_object(
    'queue_issue', (select count(*) > 1 from public.queue_records q
      where q.service_date = v_today and q.service_name = 'General' and q.status = 'Serving'),
    'low_capacity', coalesce((
      select jsonb_agg(jsonb_build_object('id', x.id, 'service_date', x.service_date,
        'time_slot', x.time_slot, 'available', x.available) order by x.service_date, x.time_slot)
      from (
        select s.id, s.service_date, s.time_slot,
          greatest(s.capacity - count(a.id)::integer, 0) as available
        from public.schedules s left join public.appointments a
          on a.schedule_id = s.id and a.status in ('Pending', 'Confirmed')
        where s.service_date >= v_today and s.is_available
        group by s.id
        having greatest(s.capacity - count(a.id)::integer, 0) between 1 and 2
        order by s.service_date, s.time_slot limit 8
      ) x
    ), '[]'::jsonb),
    'full_schedules', coalesce((
      select jsonb_agg(jsonb_build_object('id', x.id, 'service_date', x.service_date,
        'time_slot', x.time_slot, 'available', 0) order by x.service_date, x.time_slot)
      from (
        select s.id, s.service_date, s.time_slot
        from public.schedules s left join public.appointments a
          on a.schedule_id = s.id and a.status in ('Pending', 'Confirmed')
        where s.service_date >= v_today and s.is_available
        group by s.id
        having count(a.id) >= s.capacity
        order by s.service_date, s.time_slot limit 8
      ) x
    ), '[]'::jsonb),
    'unavailable_schedules', coalesce((
      select jsonb_agg(jsonb_build_object('id', x.id, 'service_date', x.service_date,
        'time_slot', x.time_slot, 'available', 0) order by x.service_date, x.time_slot)
      from (
        select s.id, s.service_date, s.time_slot from public.schedules s
        where s.service_date >= v_today and not s.is_available
        order by s.service_date, s.time_slot limit 8
      ) x
    ), '[]'::jsonb)
  ) into v_attention;

  select jsonb_build_object(
    'monthly', (select count(*) from public.appointments a
      where a.created_at >= date_trunc('month', now() at time zone 'Asia/Manila') at time zone 'Asia/Manila'),
    'daily', (select count(*) from public.appointments a
      join public.schedules s on s.id = a.schedule_id
      where coalesce(a.appointment_date, s.service_date) = v_today)
  ) into v_reports;

  return jsonb_build_object(
    'stats', v_stats,
    'capacity_totals', v_capacity,
    'appointment_analytics', v_analytics,
    'attention', v_attention,
    'reports', v_reports
  );
end;
$$;

alter function public.admin_dashboard_summary() owner to postgres;
revoke all on function public.admin_dashboard_summary() from public, anon, authenticated;
grant execute on function public.admin_dashboard_summary() to authenticated;

-- Patient-account listing for the existing admin view, with aggregate
-- appointment counts. Authorization is checked inside the function.
create function public.admin_patient_list()
returns table (
  id uuid,
  full_name text,
  email text,
  is_active boolean,
  created_at timestamptz,
  appointment_count bigint
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  return query
  select u.id, u.full_name::text, u.email::text, u.is_active, u.created_at,
    count(a.id)::bigint
  from public.users u
  left join public.appointments a on a.user_id = u.id
  where u.role = 'user'
  group by u.id
  order by u.created_at desc;
end;
$$;

alter function public.admin_patient_list() owner to postgres;
revoke all on function public.admin_patient_list() from public, anon, authenticated;
grant execute on function public.admin_patient_list() to authenticated;

-- No operational setting keys are defined by the existing schema, migrations,
-- operations guide, or application. Keep the allowlist deliberately empty
-- rather than guessing names or treating arbitrary values as non-secret.
-- When supported settings are specified, add exact keys and per-key value
-- validation to BOTH RPCs in a new reviewed migration.
create function public.admin_list_system_settings()
returns table (setting_name text, setting_value text)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  return query
  select s.setting_name::text, s.setting_value::text
  from public.system_settings s
  where s.setting_name = any (array[]::text[])
  order by s.setting_name;
end;
$$;

alter function public.admin_list_system_settings() owner to postgres;
revoke all on function public.admin_list_system_settings() from public, anon, authenticated;
grant execute on function public.admin_list_system_settings() to authenticated;

-- Updates are disabled because the project has no explicitly approved setting
-- keys or value validators. The same empty allowlist is used by the read RPC.
-- The guarded update/audit path is retained for a future reviewed allowlist;
-- its activity record includes the setting key only, never its value.
create function public.admin_update_system_setting(
  p_setting_name text,
  p_setting_value text
)
returns table (setting_name text, setting_value text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text := pg_catalog.btrim(coalesce(p_setting_name, ''));
  v_value text := coalesce(p_setting_value, '');
  v_setting_name text;
  v_setting_value text;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if v_name = '' or pg_catalog.char_length(v_name) > 100
     or p_setting_value is null or pg_catalog.char_length(v_value) > 255 then
    raise exception using errcode = '22023', message = 'Provide a valid setting name and a value of at most 255 characters.';
  end if;

  if not (v_name = any (array[]::text[])) then
    raise exception using errcode = '55000',
      message = 'System setting updates are disabled until approved setting keys and value rules are defined.';
  end if;

  update public.system_settings s
  set setting_value = v_value
  where s.setting_name = v_name
  returning s.setting_name::text, s.setting_value::text
  into v_setting_name, v_setting_value;

  if not found then
    raise exception using errcode = 'P0002', message = 'That system setting does not exist.';
  end if;
  perform private.write_activity(auth.uid(), 'administrator',
    'system_setting_updated', 'system_setting', null::bigint,
    jsonb_build_object('setting_name', v_name));
  setting_name := v_setting_name;
  setting_value := v_setting_value;
  return next;
end;
$$;

alter function public.admin_update_system_setting(text, text) owner to postgres;
revoke all on function public.admin_update_system_setting(text, text) from public, anon, authenticated;
grant execute on function public.admin_update_system_setting(text, text) to authenticated;

commit;

~~~

### Migration 5/14 — 20261202120000_queueease_patient_booking_calendar.sql

**Safety:** Check hosted migration history first; never rerun an applied file. The exact SQL follows.

~~~sql
-- QueueEase Phase 1: patient booking calendar publication controls.
-- Additive local migration; do not assume this file or its prerequisites are
-- deployed. Apply only after a read-only hosted schema/history review.
--
-- Adds independent per-schedule publication and global monthly booking windows.
-- Existing schedules remain unpublished (the new column defaults to false).
-- No existing appointment, queue, schedule, or booking-period rows are updated.
-- Appointment and queue approval/check-in behavior is outside this migration.

begin;

do $$
begin
  if to_regclass('public.schedules') is null
     or to_regclass('public.appointments') is null then
    raise exception 'QueueEase Phase 1 requires public.schedules and public.appointments';
  end if;
  if to_regprocedure('public.get_available_slots(date)') is null then
    raise exception 'QueueEase Phase 1 requires public.get_available_slots(date); reconcile the Phase B migration first';
  end if;
  if to_regprocedure('public.book_appointment(date,text,text,text)') is null then
    raise exception 'QueueEase Phase 1 requires public.book_appointment(date,text,text,text)';
  end if;
  if to_regprocedure('public.admin_upsert_schedule(date,text,integer,boolean)') is null then
    raise exception 'QueueEase Phase 1 requires public.admin_upsert_schedule(date,text,integer,boolean)';
  end if;
  if to_regclass('public.booking_periods') is not null then
    raise exception 'public.booking_periods already exists; inspect its schema before continuing';
  end if;
  if exists (
    select 1 from pg_catalog.pg_attribute a
    where a.attrelid = 'public.schedules'::regclass
      and a.attname = 'is_published' and not a.attisdropped
  ) then
    raise exception 'public.schedules.is_published already exists; inspect its definition before continuing';
  end if;
end;
$$;

alter table public.schedules
  add column is_published boolean not null default false;

create table public.booking_periods (
  period_month date primary key,
  is_published boolean not null default false,
  is_open boolean not null default false,
  updated_at timestamptz not null default now(),
  constraint booking_period_month_start_check
    check (period_month = pg_catalog.date_trunc('month', period_month::timestamp)::date),
  constraint booking_period_open_requires_published_check
    check (not is_open or is_published)
);

alter table public.booking_periods enable row level security;
revoke all privileges on table public.booking_periods from public, anon, authenticated;
-- Schedules are now read directly only by administrators. Patients use the
-- filtered SECURITY DEFINER RPC below; anon has no schedule-table access.
drop policy if exists schedules_read_available_anon on public.schedules;
drop policy if exists schedules_read_available_authenticated on public.schedules;
drop policy if exists schedules_read_admin_only on public.schedules;
create policy schedules_read_admin_only on public.schedules
  for select to authenticated
  using ((select private.is_queueease_admin()));
revoke select on table public.schedules from public, anon;
grant select on table public.schedules to authenticated;

create function public.admin_list_booking_periods()
returns table (period_month date, is_published boolean, is_open boolean, updated_at timestamptz)
language plpgsql stable security definer set search_path = ''
as $function$
begin
  if auth.uid() is null or not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  return query
    select bp.period_month, bp.is_published, bp.is_open, bp.updated_at
      from public.booking_periods bp
     order by bp.period_month desc;
end;
$function$;
alter function public.admin_list_booking_periods() owner to postgres;
revoke all on function public.admin_list_booking_periods() from public, anon, authenticated;
grant execute on function public.admin_list_booking_periods() to authenticated;

create function public.admin_set_booking_period(
  p_period_month date,
  p_is_published boolean,
  p_is_open boolean
)
returns void
language plpgsql security definer set search_path = ''
as $function$
begin
  if auth.uid() is null or not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_period_month is null
     or p_period_month <> pg_catalog.date_trunc('month', p_period_month::timestamp)::date
     or p_is_published is null or p_is_open is null
     or (p_is_open and not p_is_published) then
    raise exception using errcode = '22023',
      message = 'Choose the first day of a month; an open booking period must be published.';
  end if;

  insert into public.booking_periods(period_month, is_published, is_open, updated_at)
  values (p_period_month, p_is_published, p_is_open, pg_catalog.now())
  on conflict (period_month) do update
    set is_published = excluded.is_published,
        is_open = excluded.is_open,
        updated_at = excluded.updated_at;

  perform private.write_activity(
    auth.uid(), 'administrator', 'booking_period_updated', 'booking_period', null::bigint,
    pg_catalog.jsonb_build_object('period_month', p_period_month,
      'is_published', p_is_published, 'is_open', p_is_open)
  );
end;
$function$;
alter function public.admin_set_booking_period(date, boolean, boolean) owner to postgres;
revoke all on function public.admin_set_booking_period(date, boolean, boolean)
  from public, anon, authenticated;
grant execute on function public.admin_set_booking_period(date, boolean, boolean)
  to authenticated;

create function public.admin_set_schedule_published(
  p_schedule_id bigint,
  p_is_published boolean
)
returns void
language plpgsql security definer set search_path = ''
as $function$
declare
  v_service_date date;
begin
  if auth.uid() is null or not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_schedule_id is null or p_is_published is null then
    raise exception using errcode = '22023', message = 'Choose a schedule and publication state.';
  end if;

  update public.schedules
     set is_published = p_is_published
   where id = p_schedule_id
   returning service_date into v_service_date;
  if not found then
    raise exception using errcode = 'P0002', message = 'Schedule not found.';
  end if;

  perform private.write_activity(
    auth.uid(), 'administrator',
    case when p_is_published then 'schedule_published' else 'schedule_unpublished' end,
    'schedule', p_schedule_id,
    pg_catalog.jsonb_build_object('service_date', v_service_date,
      'is_published', p_is_published)
  );
end;
$function$;
alter function public.admin_set_schedule_published(bigint, boolean) owner to postgres;
revoke all on function public.admin_set_schedule_published(bigint, boolean)
  from public, anon, authenticated;
grant execute on function public.admin_set_schedule_published(bigint, boolean)
  to authenticated;

-- Return only published schedules in a published and open global month.
-- Include disabled and full published schedules so the patient calendar can
-- render those dates red; unpublished/closed/out-of-period schedules stay out.
create or replace function public.get_available_slots(p_service_date date default null)
returns table (
  schedule_id bigint,
  service_date date,
  time_slot text,
  capacity integer,
  booked integer,
  remaining integer,
  is_available boolean
)
language plpgsql stable security definer set search_path = ''
as $function$
begin
  if auth.uid() is null or not private.is_queueease_active_user() then
    raise exception using errcode = '42501', message = 'An active QueueEase patient account is required.';
  end if;
  if p_service_date is not null and p_service_date < private.queueease_today() then
    raise exception using errcode = '22023', message = 'Choose a date that is today or later.';
  end if;

  return query
  select s.id, s.service_date, s.time_slot::text, s.capacity,
         pg_catalog.count(a.id)::integer,
         greatest(s.capacity - pg_catalog.count(a.id)::integer, 0),
         s.is_available
    from public.schedules s
    join public.booking_periods bp
      on bp.period_month = pg_catalog.date_trunc('month', s.service_date::timestamp)::date
    left join public.appointments a
      on a.schedule_id = s.id
     and a.status in ('Pending', 'Confirmed', 'Completed')
   where s.is_published
     and bp.is_published and bp.is_open
     and s.service_date >= private.queueease_today()
     and (p_service_date is null or s.service_date = p_service_date)
   group by s.id, s.service_date, s.time_slot, s.capacity, s.is_available
   order by s.service_date, s.time_slot;
end;
$function$;
alter function public.get_available_slots(date) owner to postgres;
revoke all on function public.get_available_slots(date) from public, anon, authenticated;
grant execute on function public.get_available_slots(date) to authenticated;

-- Lock order is booking-period row then schedule row. The period RPC updates
-- only the period row, so a concurrent close/unpublish waits for an in-flight
-- booking and later bookings observe the closed state. Schedule publication
-- and capacity are rechecked while the schedule row is locked.
create or replace function public.book_appointment(
  p_appointment_date date,
  p_time_slot text,
  p_purpose text,
  p_notes text default ''
)
returns bigint
language plpgsql security definer set search_path = ''
as $function$
declare
  v_uid uuid := auth.uid();
  v_user public.users%rowtype;
  v_schedule public.schedules%rowtype;
  v_period public.booking_periods%rowtype;
  v_booked integer;
  v_id bigint;
  v_period_month date;
begin
  if v_uid is null or not private.is_queueease_active_user() then
    raise exception using errcode = '42501', message = 'An active QueueEase patient account is required.';
  end if;
  if p_purpose is null or pg_catalog.btrim(p_purpose) = ''
     or pg_catalog.char_length(pg_catalog.btrim(p_purpose)) > 160 then
    raise exception using errcode = '22023', message = 'Purpose is required and must be at most 160 characters.';
  end if;
  if coalesce(pg_catalog.char_length(p_notes), 0) > 1000 then
    raise exception using errcode = '22023', message = 'Notes must be at most 1000 characters.';
  end if;
  select u.* into v_user from public.users u
   where u.id = v_uid and u.role = 'user' and u.is_active;
  if not found then
    raise exception using errcode = '42501', message = 'Only active patient accounts may book appointments.';
  end if;
  if p_appointment_date is null or p_time_slot is null
     or pg_catalog.btrim(p_time_slot) = '' then
    raise exception using errcode = '22023', message = 'Choose a valid appointment date and time slot.';
  end if;
  if p_appointment_date < private.queueease_today() then
    raise exception using errcode = 'P0002', message = 'That appointment time is unavailable.';
  end if;

  v_period_month := pg_catalog.date_trunc('month', p_appointment_date::timestamp)::date;
  select bp.* into v_period
    from public.booking_periods bp
   where bp.period_month = v_period_month
     and bp.is_published and bp.is_open
   for update;
  if not found then
    raise exception using errcode = 'P0002', message = 'This booking period is not published and open.';
  end if;

  select s.* into v_schedule
    from public.schedules s
   where s.service_date = p_appointment_date
     and s.time_slot = pg_catalog.btrim(p_time_slot)
   for update;
  if not found or not v_schedule.is_published or not v_schedule.is_available then
    raise exception using errcode = 'P0002', message = 'That published appointment time is unavailable.';
  end if;

  select pg_catalog.count(*)::integer into v_booked
    from public.appointments a
   where a.schedule_id = v_schedule.id
     and a.status in ('Pending', 'Confirmed', 'Completed');
  if v_booked >= v_schedule.capacity then
    raise exception using errcode = '23514', message = 'That appointment time has reached capacity.';
  end if;

  insert into public.appointments
    (user_id, schedule_id, full_name, contact_number, email, purpose, notes,
     appointment_date, time_slot, details)
  values
    (v_uid, v_schedule.id, v_user.full_name, v_user.contact_number, v_user.email,
     pg_catalog.btrim(p_purpose), coalesce(pg_catalog.btrim(p_notes), ''),
     v_schedule.service_date, v_schedule.time_slot, pg_catalog.btrim(p_purpose))
  returning id into v_id;

  perform private.write_notification(
    v_uid, 'user', 'appointments', 'Appointment requested',
    'Your appointment request for ' || v_schedule.service_date::text || ' at ' || v_schedule.time_slot || ' is awaiting approval.',
    'appointment-requested-' || v_id::text
  );
  perform private.write_activity(v_uid, 'user', 'appointment_requested', 'appointment', v_id);
  return v_id;
end;
$function$;
alter function public.book_appointment(date, text, text, text) owner to postgres;
revoke all on function public.book_appointment(date, text, text, text) from public, anon, authenticated;
grant execute on function public.book_appointment(date, text, text, text) to authenticated;

-- Keep administrator capacity edits consistent with the approved capacity
-- statuses. New schedules use is_published's false default; updates preserve
-- their current publication state.
create or replace function public.admin_upsert_schedule(
  p_service_date date,
  p_time_slot text,
  p_capacity integer,
  p_is_available boolean default true
)
returns bigint
language plpgsql security definer set search_path = ''
as $function$
declare
  v_schedule public.schedules%rowtype;
  v_booked integer;
  v_id bigint;
  v_changed boolean := false;
  v_message text;
  v_user record;
begin
  if auth.uid() is null or not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_service_date is null or p_service_date < private.queueease_today()
     or p_time_slot is null or pg_catalog.btrim(p_time_slot) = ''
     or pg_catalog.char_length(pg_catalog.btrim(p_time_slot)) > 80
     or p_capacity is null or p_capacity < 1 or p_capacity > 500
     or p_is_available is null then
    raise exception using errcode = '22023', message = 'Provide a valid date, time slot, capacity, and availability.';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'queueease-schedule|' || p_service_date::text || '|' || pg_catalog.btrim(p_time_slot), 0));
  select s.* into v_schedule from public.schedules s
   where s.service_date = p_service_date and s.time_slot = pg_catalog.btrim(p_time_slot)
   for update;
  if found then
    select pg_catalog.count(*)::integer into v_booked from public.appointments a
     where a.schedule_id = v_schedule.id
       and a.status in ('Pending', 'Confirmed', 'Completed');
    if p_capacity < v_booked then
      raise exception using errcode = '23514', message = 'Capacity cannot be lower than appointments that consume capacity.';
    end if;
    v_changed := v_schedule.capacity <> p_capacity or v_schedule.is_available <> p_is_available;
    update public.schedules s
       set capacity = p_capacity, is_available = p_is_available
     where s.id = v_schedule.id returning s.id into v_id;
    if v_changed then
      v_message := case when p_is_available
        then 'The schedule for ' || p_service_date::text || ' at ' || pg_catalog.btrim(p_time_slot) || ' was updated.'
        else 'The schedule for ' || p_service_date::text || ' at ' || pg_catalog.btrim(p_time_slot) || ' is now unavailable. Contact the clinic about your appointment.'
      end;
      for v_user in
        select distinct a.user_id from public.appointments a
         where a.schedule_id = v_id and a.user_id is not null
           and a.status in ('Pending', 'Confirmed')
      loop
        perform private.write_notification(
          v_user.user_id, 'user', 'appointments', 'Schedule update', v_message,
          'schedule-update-' || v_id::text || '-' || p_capacity::text || '-' || p_is_available::text || '-' || v_user.user_id::text
        );
      end loop;
    end if;
  else
    insert into public.schedules (service_date, time_slot, capacity, is_available)
    values (p_service_date, pg_catalog.btrim(p_time_slot), p_capacity, p_is_available)
    returning id into v_id;
  end if;
  perform private.write_activity(auth.uid(), 'administrator', 'schedule_saved', 'schedule', v_id);
  return v_id;
end;
$function$;
alter function public.admin_upsert_schedule(date, text, integer, boolean) owner to postgres;
revoke all on function public.admin_upsert_schedule(date, text, integer, boolean)
  from public, anon, authenticated;
grant execute on function public.admin_upsert_schedule(date, text, integer, boolean)
  to authenticated;

commit;

~~~

### Migration 6/14 — 20261202130000_queueease_checkin_manila_time.sql

**Safety:** Check hosted migration history first; never rerun an applied file. The exact SQL follows.

~~~sql
-- QueueEase check-in and hospital business-date correction.
-- Additive, local-only migration. Review hosted migration history and schema before
-- applying; this file has not been run against Supabase.
-- Depends on the initial QueueEase schema and the Phase 1 booking calendar migration.

begin;

-- Hospital business dates use Asia/Manila. Replacing this helper updates the date
-- boundary used by existing appointment and queue RPCs without changing records.
create or replace function private.queueease_today()
returns date
language sql
stable
set search_path = pg_catalog
as $function$
  select pg_catalog.timezone('Asia/Manila', pg_catalog.now())::date;
$function$;
revoke all on function private.queueease_today() from public, anon, authenticated;

-- Approval changes appointment status only. Queue admission is a separate action
-- performed after arrival through check_in_appointment().
create or replace function public.admin_decide_appointment(
  p_appointment_id bigint,
  p_status text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_appointment public.appointments%rowtype;
  v_schedule public.schedules%rowtype;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required.';
  end if;
  if p_appointment_id is null or p_status is null
     or p_status not in ('Confirmed', 'Rejected') then
    raise exception using errcode = '22023', message = 'Decision must be Confirmed or Rejected.';
  end if;

  select a.* into v_appointment
    from public.appointments a
   where a.id = p_appointment_id
   for update;
  if not found or v_appointment.status <> 'Pending' then
    raise exception using errcode = '23514', message = 'This request is no longer pending.';
  end if;
  select s.* into v_schedule
    from public.schedules s
   where s.id = v_appointment.schedule_id;
  if not found then
    raise exception using errcode = '23503', message = 'The appointment schedule could not be found.';
  end if;

  update public.appointments set status = p_status where id = p_appointment_id;
  perform private.write_notification(
    v_appointment.user_id, 'user', 'appointments', 'Appointment update',
    case when p_status = 'Confirmed'
      then 'Your appointment for ' || v_appointment.purpose || ' on '
        || v_schedule.service_date::text || ' at ' || v_schedule.time_slot
        || ' has been confirmed. Queue admission happens after you arrive and check in.'
      else 'Your appointment for ' || v_appointment.purpose || ' on '
        || v_schedule.service_date::text || ' at ' || v_schedule.time_slot
        || ' was not approved.'
    end,
    'appointment-' || p_appointment_id::text || '-' || lower(p_status)
  );
  perform private.write_activity(
    auth.uid(), 'administrator', 'appointment_' || lower(p_status),
    'appointment', p_appointment_id
  );
  return jsonb_build_object(
    'appointment_id', p_appointment_id,
    'status', p_status,
    'queue_id', null,
    'queue_number', null
  );
end;
$function$;
alter function public.admin_decide_appointment(bigint, text) owner to postgres;
revoke all on function public.admin_decide_appointment(bigint, text)
  from public, anon, authenticated;
grant execute on function public.admin_decide_appointment(bigint, text)
  to authenticated;

-- Current schema supports one administrator role and a single General queue.
-- This RPC is the authorized arrival/check-in path until a reviewed department
-- and staff assignment schema is approved.
create function public.check_in_appointment(p_appointment_id bigint)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $function$
declare
  v_appointment public.appointments%rowtype;
  v_schedule public.schedules%rowtype;
  v_number integer;
  v_queue_id bigint;
  v_queue_text text;
begin
  if auth.uid() is null or not private.is_queueease_admin() then
    raise exception using errcode = '42501', message = 'Administrator access is required to check in a patient.';
  end if;
  if p_appointment_id is null then
    raise exception using errcode = '22023', message = 'Choose an appointment to check in.';
  end if;

  select a.* into v_appointment
    from public.appointments a
   where a.id = p_appointment_id
   for update;
  if not found then
    raise exception using errcode = 'P0002', message = 'Appointment not found.';
  end if;
  if v_appointment.status <> 'Confirmed' then
    raise exception using errcode = '23514', message = 'Only confirmed appointments can be checked in.';
  end if;
  select s.* into v_schedule
    from public.schedules s
   where s.id = v_appointment.schedule_id;
  if not found or v_schedule.service_date <> private.queueease_today() then
    raise exception using errcode = '23514', message = 'Check-in is available only on the appointment date.';
  end if;

  perform private.lock_queue_day(v_schedule.service_date, 'General');
  if exists (select 1 from public.queue_records q where q.appointment_id = p_appointment_id) then
    raise exception using errcode = '23514', message = 'This appointment has already been checked in.';
  end if;
  v_number := private.next_queue_number(v_schedule.service_date, 'General');
  v_queue_text := 'Q-' || pg_catalog.lpad(v_number::text, 3, '0');
  insert into public.queue_records
    (appointment_id, queue_number, queue_number_int, service_date,
     service_name, queue_date, status)
  values
    (p_appointment_id, v_queue_text, v_number, v_schedule.service_date,
     'General', v_schedule.service_date, 'Waiting')
  returning id into v_queue_id;

  perform private.write_notification(
    v_appointment.user_id, 'user', 'queue_updates', 'You are checked in',
    'Your queue number is ' || v_queue_text || '. Please wait for your number to be called.',
    'queue-checked-in-' || v_queue_id::text
  );
  perform private.write_activity(
    auth.uid(), 'administrator', 'appointment_checked_in',
    'queue_record', v_queue_id,
    pg_catalog.jsonb_build_object('appointment_id', p_appointment_id,
      'service_name', 'General', 'queue_number', v_queue_text)
  );
  return pg_catalog.jsonb_build_object(
    'queue_id', v_queue_id,
    'queue_number', v_queue_text,
    'service_name', 'General',
    'status', 'Waiting'
  );
end;
$function$;
alter function public.check_in_appointment(bigint) owner to postgres;
revoke all on function public.check_in_appointment(bigint)
  from public, anon, authenticated;
grant execute on function public.check_in_appointment(bigint)
  to authenticated;

commit;

~~~

### Migration 7/14 — 20261203100000_queueease_department_checkin_workflows.sql

**Safety:** Check hosted migration history first; never rerun an applied file. The exact SQL follows.

~~~sql
-- QueueEase department, publication, priority and check-in workflows.
-- Local additive migration only. Remote application requires live-history/schema
-- reconciliation and hospital approval of the priority proof policy.
begin;

-- This migration depends on the local Phase 1 booking calendar migration.
-- Stop cleanly instead of attaching to a partial or differently shaped schema.
do $preflight$
begin
 if pg_catalog.to_regclass('public.booking_periods') is null
    or pg_catalog.to_regprocedure('public.book_appointment(date,text,text,text)') is null
    or pg_catalog.to_regprocedure('public.get_available_slots(date)') is null
    or pg_catalog.to_regprocedure('public.admin_set_schedule_published(bigint,boolean)') is null then
   raise exception 'QueueEase calendar prerequisites are missing; apply and reconcile the prior local calendar migrations first.';
 end if;
 if not exists(select 1 from pg_catalog.pg_attribute where attrelid='public.booking_periods'::regclass and attname='period_month' and atttypid='date'::regtype and attnotnull and not attisdropped)
    or not exists(select 1 from pg_catalog.pg_attribute where attrelid='public.booking_periods'::regclass and attname='is_published' and atttypid='boolean'::regtype and attnotnull and not attisdropped)
    or not exists(select 1 from pg_catalog.pg_attribute where attrelid='public.booking_periods'::regclass and attname='is_open' and atttypid='boolean'::regtype and attnotnull and not attisdropped)
    or not exists(select 1 from pg_catalog.pg_attribute where attrelid='public.schedules'::regclass and attname='is_published' and atttypid='boolean'::regtype and attnotnull and not attisdropped) then
   raise exception 'Booking-period or schedule-publication columns differ from the verified local calendar schema.';
 end if;
end $preflight$;

create table public.departments (
  id bigint generated by default as identity primary key,
  code text not null unique check (code ~ '^[a-z0-9_-]{2,40}$'),
  name text not null check (btrim(name) <> ''),
  queue_prefix text not null check (queue_prefix ~ '^[A-Z]{1,5}$'),
  is_active boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.services (
  id bigint generated by default as identity primary key,
  department_id bigint not null references public.departments(id) on delete restrict,
  code text not null unique check (code ~ '^[a-z0-9_-]{2,40}$'),
  name text not null check (btrim(name) <> ''),
  is_active boolean not null default false,
  is_bookable boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, department_id),
  check (not is_bookable or is_active)
);
alter table public.schedules add column department_id bigint;
alter table public.schedules add column service_id bigint;
alter table public.queue_records add column department_id bigint;
alter table public.queue_records add column service_id bigint;
alter table public.queue_records add column checked_in_at timestamptz;
alter table public.queue_records add column priority_snapshot text not null default 'Regular'
  check (priority_snapshot in ('Regular','Senior','PWD'));
-- Staff is a distinct account role. Assignment rows never turn a patient into
-- staff implicitly; only the administrator role-management RPC may do so.
alter table public.users drop constraint users_role_check;
alter table public.users add constraint users_role_check check (role in ('user','staff','admin'));
alter table public.schedules add constraint schedules_service_department_fk
  foreign key(service_id,department_id) references public.services(id,department_id) on delete restrict;
alter table public.queue_records add constraint queue_service_department_fk
  foreign key(service_id,department_id) references public.services(id,department_id) on delete restrict;
alter table public.schedules add constraint schedules_department_service_pair_check
  check ((department_id is null and service_id is null) or (department_id is not null and service_id is not null)) not valid;
alter table public.queue_records add constraint queue_department_service_pair_check
  check ((department_id is null and service_id is null) or (department_id is not null and service_id is not null)) not valid;
create table public.staff_department_assignments (
  user_id uuid not null references public.users(id) on delete cascade,
  department_id bigint not null references public.departments(id) on delete restrict,
  can_check_in boolean not null default false,
  can_verify_priority boolean not null default false,
  can_manage_queue boolean not null default false,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  primary key (user_id, department_id)
);
create table public.patient_priority_verifications (
  user_id uuid not null references public.users(id) on delete restrict,
  department_id bigint not null references public.departments(id) on delete restrict,
  priority_type text not null check (priority_type in ('Senior','PWD')),
  verified_at timestamptz not null,
  verified_by uuid not null references public.users(id) on delete restrict,
  primary key (user_id, department_id)
);
create table public.queue_counters (
  department_id bigint not null references public.departments(id) on delete restrict,
  service_date date not null,
  next_number integer not null check (next_number > 0),
  primary key (department_id, service_date)
);
insert into public.system_settings(setting_name,setting_value)
values ('queueease_checkin_enabled','false'),('queueease_priority_proof_policy','')
on conflict (setting_name) do nothing;

-- Historical General rows and existing global schedules retain their original
-- uniqueness. Departmental rows are separately unique; no legacy row is mapped.
alter table public.schedules drop constraint uq_schedules_date_slot;
create unique index schedules_legacy_date_slot_uq on public.schedules(service_date,time_slot)
  where department_id is null;
create unique index schedules_department_date_slot_uq on public.schedules(department_id,service_date,time_slot)
  where department_id is not null;
alter table public.queue_records drop constraint uq_queue_daily_number;
create unique index queue_legacy_daily_number_uq on public.queue_records(service_date,service_name,queue_number_int)
  where department_id is null;
create unique index queue_department_daily_number_uq on public.queue_records(department_id,service_date,queue_number_int)
  where department_id is not null;
create index queue_department_fifo_idx on public.queue_records
  (department_id,service_date,status,checked_in_at,queue_number_int) where department_id is not null;

alter table public.departments enable row level security;
alter table public.services enable row level security;
alter table public.staff_department_assignments enable row level security;
alter table public.patient_priority_verifications enable row level security;
alter table public.queue_counters enable row level security;
revoke all on public.departments, public.services, public.staff_department_assignments, public.patient_priority_verifications, public.queue_counters
  from public, anon, authenticated;
revoke select on public.schedules from anon, authenticated;

-- A legacy function that accidentally targets a departmental queue fails closed.
create function private.guard_department_queue_mutation()
returns trigger language plpgsql set search_path=''
as $$ begin
 if old.department_id is not null and current_setting('queueease.department_queue_write',true) is distinct from 'on' then
  raise exception using errcode='42501',message='DEPARTMENT_QUEUE_RPC_REQUIRED';
 end if;
 return new;
end $$;
alter function private.guard_department_queue_mutation() owner to postgres;
revoke all on function private.guard_department_queue_mutation() from public,anon,authenticated;
create trigger queue_records_department_write_guard before update on public.queue_records
 for each row execute function private.guard_department_queue_mutation();

create or replace function private.queueease_today()
returns date language sql stable set search_path=pg_catalog
as $$ select pg_catalog.timezone('Asia/Manila',pg_catalog.now())::date $$;
revoke all on function private.queueease_today() from public,anon,authenticated;

create or replace function public.get_booking_calendar(p_department_id bigint,p_service_id bigint,p_month date)
returns table(schedule_id bigint,service_date date,time_slot text,capacity integer,booked integer,remaining integer,is_available boolean,is_published boolean,period_published boolean,is_open boolean)
language plpgsql stable security definer set search_path=''
as $$
begin
  if p_department_id is null or p_service_id is null or p_month is null then
    raise exception using errcode='22023',message='DEPARTMENT_SERVICE_MONTH_REQUIRED';
  end if;
  -- is_available is the administrator-controlled enabled/disabled switch.
  -- remaining is independently capacity minus Pending/Confirmed appointments.
  -- A date may therefore be enabled but full, or disabled with spare capacity.
  return query
  with source as (
    select s.id,s.service_date,s.time_slot::text as time_slot,s.capacity,s.is_available,
      s.is_published,coalesce(bp.is_published,false) as period_published,
      coalesce(bp.is_open,false) as is_open
    from public.schedules s
    join public.services sv on sv.id=s.service_id and sv.department_id=s.department_id
    join public.departments d on d.id=s.department_id
    left join public.booking_periods bp on bp.period_month=date_trunc('month',s.service_date)::date
    where s.department_id=p_department_id and s.service_id=p_service_id
      and s.service_date>=date_trunc('month',p_month)::date
      and s.service_date<(date_trunc('month',p_month)+interval '1 month')::date
      and s.service_date>=private.queueease_today()
      and sv.is_active and sv.is_bookable and d.is_active
  ), visible_slots as (
    select x.id,x.service_date,x.time_slot,x.capacity,count(a.id)::integer as booked,
      greatest(0,x.capacity-count(a.id)::integer) as remaining,x.is_available,
      x.is_published,x.period_published,x.is_open
    from source x
    left join public.appointments a on a.schedule_id=x.id and a.status in ('Pending','Confirmed')
    where x.is_published and x.period_published and x.is_open
    group by x.id,x.service_date,x.time_slot,x.capacity,x.is_available,x.is_published,x.period_published,x.is_open
  ), hidden_dates as (
    -- State-only rows reveal hidden dates without exposing unpublished IDs,
    -- time slots, capacity, or booking counts.
    select null::bigint as id,x.service_date,null::text as time_slot,null::integer as capacity,
      null::integer as booked,null::integer as remaining,null::boolean as is_available,
      bool_and(x.is_published) as is_published,
      bool_and(x.period_published) as period_published,
      bool_and(x.is_open) as is_open
    from source x where not (x.is_published and x.period_published and x.is_open)
    group by x.service_date
  )
  select * from visible_slots union all select * from hidden_dates
  order by service_date,time_slot nulls first;
end $$;
alter function public.get_booking_calendar(bigint,bigint,date) owner to postgres;
revoke all on function public.get_booking_calendar(bigint,bigint,date) from public,anon,authenticated;
grant execute on function public.get_booking_calendar(bigint,bigint,date) to anon,authenticated;

-- Do not allow an approval action to enqueue a patient. Replaces the existing
-- verified signature while keeping its status/notification contract.
create or replace function public.admin_decide_appointment(p_appointment_id bigint,p_status text)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare a public.appointments%rowtype; s public.schedules%rowtype;
begin
  if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
  if p_status not in ('Confirmed','Rejected') then raise exception using errcode='22023',message='INVALID_DECISION'; end if;
  select * into a from public.appointments where id=p_appointment_id for update;
  if not found or a.status<>'Pending' then raise exception using errcode='23514',message='APPOINTMENT_NOT_PENDING'; end if;
  select * into s from public.schedules where id=a.schedule_id;
  update public.appointments set status=p_status,updated_at=now() where id=a.id;
  perform private.write_notification(a.user_id,'user','appointments','Appointment update',
    'Your appointment for '||a.purpose||' on '||s.service_date::text||' at '||s.time_slot||' is '||lower(p_status)||'. Queue admission requires check-in.',
    'appointment-'||a.id::text||'-'||lower(p_status));
  perform private.write_activity(auth.uid(),'administrator','appointment_'||lower(p_status),'appointment',a.id);
  return jsonb_build_object('appointment_id',a.id,'status',p_status,'queue_id',null,'queue_number',null);
end $$;
alter function public.admin_decide_appointment(bigint,text) owner to postgres;
revoke all on function public.admin_decide_appointment(bigint,text) from public,anon,authenticated;
grant execute on function public.admin_decide_appointment(bigint,text) to authenticated;

create table public.walkin_registrations (
  id bigint generated by default as identity primary key,
  department_id bigint not null references public.departments(id) on delete restrict,
  service_id bigint not null,
  full_name text not null check (btrim(full_name)<>''),
  contact_number text not null default '',
  email text not null default '',
  registered_by uuid not null references public.users(id),
  created_at timestamptz not null default now(),
  constraint walkin_service_department_fk foreign key(service_id,department_id)
    references public.services(id,department_id) on delete restrict
);
alter table public.queue_records alter column appointment_id drop not null;
alter table public.queue_records add column walkin_id bigint unique references public.walkin_registrations(id) on delete restrict;
alter table public.queue_records add constraint queue_records_source_check
  check ((appointment_id is not null and walkin_id is null) or (appointment_id is null and walkin_id is not null)) not valid;
alter table public.queue_records drop constraint queue_records_status_check;
alter table public.queue_records add constraint queue_records_status_check
  check (status in ('Waiting','Serving','Completed','Skipped','Cancelled','No-show')) not valid;
alter table public.walkin_registrations enable row level security;
revoke all on public.walkin_registrations from public,anon,authenticated;

alter table public.activity_logs drop constraint activity_logs_actor_type_check;
alter table public.activity_logs add constraint activity_logs_actor_type_check
  check (actor_type in ('user','staff','administrator','system')) not valid;

create function private.queueease_can_checkin(p_department_id bigint)
returns boolean language sql stable security definer set search_path=''
as $$ select private.is_queueease_admin() or exists(
 select 1 from public.staff_department_assignments x join public.users u on u.id=x.user_id
 where x.user_id=auth.uid() and u.role='staff' and u.is_active and x.department_id=p_department_id and x.is_active and x.can_check_in) $$;
revoke all on function private.queueease_can_checkin(bigint) from public,anon,authenticated;
alter function private.queueease_can_checkin(bigint) owner to postgres;

create function private.queueease_can_manage_queue(p_department_id bigint)
returns boolean language sql stable security definer set search_path=''
as $$ select private.is_queueease_admin() or exists(
 select 1 from public.staff_department_assignments x join public.users u on u.id=x.user_id
 where x.user_id=auth.uid() and u.role='staff' and u.is_active and x.department_id=p_department_id and x.is_active and x.can_manage_queue) $$;
alter function private.queueease_can_manage_queue(bigint) owner to postgres;
revoke all on function private.queueease_can_manage_queue(bigint) from public,anon,authenticated;

create function public.admin_set_checkin_enabled(p_enabled boolean)
returns void language plpgsql security definer set search_path=''
as $$ declare v_rows integer; begin
 if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
 if p_enabled is null then raise exception using errcode='22023',message='CHECKIN_STATE_REQUIRED'; end if;
 update public.system_settings set setting_value=p_enabled::text where setting_name='queueease_checkin_enabled';
 get diagnostics v_rows=row_count;
 if v_rows<>1 then raise exception using errcode='55000',message='CHECKIN_SETTING_ROW_MISSING'; end if;
 perform private.write_activity(auth.uid(),'administrator','checkin_setting_changed','system_setting',null,jsonb_build_object('enabled',p_enabled));
end $$;
alter function public.admin_set_checkin_enabled(boolean) owner to postgres;
revoke all on function public.admin_set_checkin_enabled(boolean) from public,anon,authenticated;
grant execute on function public.admin_set_checkin_enabled(boolean) to authenticated;

create function public.admin_verify_patient_priority(p_user_id uuid,p_department_id bigint,p_priority text)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_policy text; v_department_id bigint;
begin
 if p_priority not in ('Senior','PWD') then raise exception using errcode='22023',message='PRIORITY_MUST_BE_SENIOR_OR_PWD'; end if;
 v_department_id:=p_department_id;
 if not exists(select 1 from public.departments where id=v_department_id and is_active) then
   raise exception using errcode='P0002',message='ACTIVE_DEPARTMENT_REQUIRED'; end if;
 if not private.is_queueease_admin() and not exists(select 1 from public.staff_department_assignments x join public.users staff on staff.id=x.user_id
   where x.user_id=auth.uid() and staff.role='staff' and staff.is_active and x.is_active and x.can_verify_priority
   and x.department_id=v_department_id) then
   raise exception using errcode='42501',message='PRIORITY_VERIFIER_REQUIRED'; end if;
 select setting_value into v_policy from public.system_settings where setting_name='queueease_priority_proof_policy';
 if coalesce(btrim(v_policy),'')='' then raise exception using errcode='55000',message='PRIORITY_PROOF_POLICY_UNCONFIRMED'; end if;
 if not exists(select 1 from public.users where id=p_user_id and is_active and role='user') then raise exception using errcode='P0002',message='ACTIVE_PATIENT_NOT_FOUND'; end if;
 insert into public.patient_priority_verifications(user_id,department_id,priority_type,verified_at,verified_by)
 values(p_user_id,v_department_id,p_priority,now(),auth.uid())
 on conflict(user_id,department_id) do update set priority_type=excluded.priority_type,verified_at=excluded.verified_at,verified_by=excluded.verified_by;
 perform private.write_activity(auth.uid(),case when private.is_queueease_admin() then 'administrator' else 'staff' end,
  'patient_priority_verified','user',null,jsonb_build_object('patient_user_id',p_user_id,'department_id',v_department_id,'priority',p_priority));
 return jsonb_build_object('user_id',p_user_id,'department_id',v_department_id,'priority',p_priority,'verified_at',now());
end $$;
alter function public.admin_verify_patient_priority(uuid,bigint,text) owner to postgres;
revoke all on function public.admin_verify_patient_priority(uuid,bigint,text) from public,anon,authenticated;
grant execute on function public.admin_verify_patient_priority(uuid,bigint,text) to authenticated;

create function public.admin_set_priority_proof_policy(p_policy text)
returns void language plpgsql security definer set search_path=''
as $$ declare v_rows integer; begin
 if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
 if p_policy is null or length(p_policy)>255 then raise exception using errcode='22023',message='INVALID_POLICY_TEXT'; end if;
 update public.system_settings set setting_value=btrim(p_policy) where setting_name='queueease_priority_proof_policy';
 get diagnostics v_rows=row_count;
 if v_rows<>1 then raise exception using errcode='55000',message='PRIORITY_POLICY_SETTING_ROW_MISSING'; end if;
end $$;
alter function public.admin_set_priority_proof_policy(text) owner to postgres;
revoke all on function public.admin_set_priority_proof_policy(text) from public,anon,authenticated;
grant execute on function public.admin_set_priority_proof_policy(text) to authenticated;

create function public.staff_check_in_appointment(p_appointment_id bigint)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare a public.appointments%rowtype; s public.schedules%rowtype; d public.departments%rowtype;
 v_number integer; v_queue bigint; v_priority text; v_enabled boolean;
begin
 select setting_value='true' into v_enabled from public.system_settings where setting_name='queueease_checkin_enabled';
 if not coalesce(v_enabled,false) then raise exception using errcode='55000',message='CHECKIN_DISABLED'; end if;
 select * into a from public.appointments where id=p_appointment_id for update;
 if not found or a.status<>'Confirmed' then raise exception using errcode='23514',message='CONFIRMED_APPOINTMENT_REQUIRED'; end if;
 select * into s from public.schedules where id=a.schedule_id for update;
 if s.department_id is null or s.service_id is null then raise exception using errcode='55000',message='DEPARTMENT_SERVICE_NOT_CONFIGURED'; end if;
 if not private.queueease_can_checkin(s.department_id) then raise exception using errcode='42501',message='DEPARTMENT_CHECKIN_FORBIDDEN'; end if;
 if s.service_date<>private.queueease_today() then raise exception using errcode='23514',message='CHECKIN_DATE_MISMATCH'; end if;
 if exists(select 1 from public.queue_records where appointment_id=a.id) then raise exception using errcode='23505',message='APPOINTMENT_ALREADY_CHECKED_IN'; end if;
 select * into d from public.departments where id=s.department_id;
 select pv.priority_type into v_priority from public.patient_priority_verifications pv
  where pv.user_id=a.user_id and pv.department_id=s.department_id;
 v_priority:=coalesce(v_priority,'Regular');
 insert into public.queue_counters(department_id,service_date,next_number) values(s.department_id,s.service_date,2)
 on conflict(department_id,service_date) do update set next_number=public.queue_counters.next_number+1
 returning next_number-1 into v_number;
 insert into public.queue_records(appointment_id,queue_number,queue_number_int,service_date,service_name,queue_date,status,
  department_id,service_id,checked_in_at,priority_snapshot)
 values(a.id,d.queue_prefix||'-'||lpad(v_number::text,3,'0'),v_number,s.service_date,
  (select name from public.services where id=s.service_id),s.service_date,'Waiting',s.department_id,s.service_id,now(),v_priority)
 returning id into v_queue;
 perform private.write_notification(a.user_id,'user','queue_updates','You are checked in','Your queue number is '||d.queue_prefix||'-'||lpad(v_number::text,3,'0')||'.','queue-checkin-'||v_queue);
 perform private.write_activity(auth.uid(),case when private.is_queueease_admin() then 'administrator' else 'staff' end,
  'appointment_checked_in','queue_record',v_queue,jsonb_build_object('appointment_id',a.id,'department_id',s.department_id));
 return jsonb_build_object('queue_id',v_queue,'queue_number',d.queue_prefix||'-'||lpad(v_number::text,3,'0'),'status','Waiting','priority_snapshot',v_priority);
end $$;
alter function public.staff_check_in_appointment(bigint) owner to postgres;
revoke all on function public.staff_check_in_appointment(bigint) from public,anon,authenticated;
grant execute on function public.staff_check_in_appointment(bigint) to authenticated;

create function public.staff_register_walkin(p_service_id bigint,p_full_name text,p_contact_number text,p_email text default '')
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_service public.services%rowtype; v_department public.departments%rowtype; v_walkin bigint; v_number integer; v_queue bigint; v_today date:=private.queueease_today(); v_enabled boolean;
begin
 select setting_value='true' into v_enabled from public.system_settings where setting_name='queueease_checkin_enabled';
 if not coalesce(v_enabled,false) then raise exception using errcode='55000',message='CHECKIN_DISABLED'; end if;
 select * into v_service from public.services where id=p_service_id and is_active for update;
 if not found then raise exception using errcode='P0002',message='ACTIVE_SERVICE_NOT_FOUND'; end if;
 if not private.queueease_can_checkin(v_service.department_id) then raise exception using errcode='42501',message='DEPARTMENT_CHECKIN_FORBIDDEN'; end if;
 if coalesce(btrim(p_full_name),'')='' then raise exception using errcode='22023',message='PATIENT_NAME_REQUIRED'; end if;
 select * into v_department from public.departments where id=v_service.department_id;
 insert into public.walkin_registrations(department_id,service_id,full_name,contact_number,email,registered_by)
 values(v_service.department_id,v_service.id,btrim(p_full_name),coalesce(btrim(p_contact_number),''),coalesce(btrim(p_email),''),auth.uid()) returning id into v_walkin;
 insert into public.queue_counters(department_id,service_date,next_number) values(v_service.department_id,v_today,2)
 on conflict(department_id,service_date) do update set next_number=public.queue_counters.next_number+1
 returning next_number-1 into v_number;
 insert into public.queue_records(appointment_id,walkin_id,queue_number,queue_number_int,service_date,service_name,queue_date,status,
 department_id,service_id,checked_in_at,priority_snapshot)
 values(null,v_walkin,v_department.queue_prefix||'-'||lpad(v_number::text,3,'0'),v_number,v_today,v_service.name,v_today,'Waiting',
 v_service.department_id,v_service.id,now(),'Regular') returning id into v_queue;
 perform private.write_activity(auth.uid(),case when private.is_queueease_admin() then 'administrator' else 'staff' end,'walkin_registered_and_checked_in','queue_record',v_queue,
  jsonb_build_object('walkin_id',v_walkin,'department_id',v_service.department_id,'service_id',v_service.id));
 return jsonb_build_object('queue_id',v_queue,'queue_number',v_department.queue_prefix||'-'||lpad(v_number::text,3,'0'),'status','Waiting');
end $$;
alter function public.staff_register_walkin(bigint,text,text,text) owner to postgres;
revoke all on function public.staff_register_walkin(bigint,text,text,text) from public,anon,authenticated;
grant execute on function public.staff_register_walkin(bigint,text,text,text) to authenticated;

create function public.public_department_queue_snapshot()
returns jsonb language sql stable security definer set search_path=''
as $$ select coalesce(jsonb_agg(jsonb_build_object('department_id',d.id,'department_name',d.name,
 'currently_serving',(select q.queue_number from public.queue_records q where q.department_id=d.id and q.service_date=private.queueease_today() and q.status='Serving' order by q.queue_number_int limit 1),
 'waiting',(select coalesce(jsonb_agg(x.queue_number order by case when x.priority_snapshot in ('Senior','PWD') then 0 else 1 end,x.checked_in_at,x.queue_number_int),'[]'::jsonb) from public.queue_records x where x.department_id=d.id and x.service_date=private.queueease_today() and x.status='Waiting'))), '[]'::jsonb)
 from public.departments d where d.is_active $$;
alter function public.public_department_queue_snapshot() owner to postgres;
revoke all on function public.public_department_queue_snapshot() from public,authenticated;
grant execute on function public.public_department_queue_snapshot() to anon,authenticated;

create function public.get_patient_booking_catalog()
returns jsonb language sql stable security definer set search_path=''
as $$ select jsonb_build_object('departments',coalesce((select jsonb_agg(jsonb_build_object('id',d.id,'code',d.code,'name',d.name) order by d.name) from public.departments d where d.is_active),'[]'::jsonb),
 'services',coalesce((select jsonb_agg(jsonb_build_object('id',s.id,'department_id',s.department_id,'code',s.code,'name',s.name) order by s.name) from public.services s join public.departments d on d.id=s.department_id where s.is_active and s.is_bookable and d.is_active),'[]'::jsonb)) $$;
alter function public.get_patient_booking_catalog() owner to postgres;
revoke all on function public.get_patient_booking_catalog() from public,authenticated;
grant execute on function public.get_patient_booking_catalog() to anon,authenticated;

create function public.admin_upsert_department(p_id bigint,p_code text,p_name text,p_prefix text,p_active boolean)
returns bigint language plpgsql security definer set search_path=''
as $$ declare v_id bigint; begin
 if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
 if p_code is null or p_name is null or p_prefix is null or p_active is null then raise exception using errcode='22023',message='DEPARTMENT_FIELDS_REQUIRED'; end if;
 if p_id is null then insert into public.departments(code,name,queue_prefix,is_active) values(p_code,btrim(p_name),p_prefix,p_active) returning id into v_id;
 else update public.departments set code=p_code,name=btrim(p_name),queue_prefix=p_prefix,is_active=p_active,updated_at=now() where id=p_id returning id into v_id; end if;
 if v_id is null then raise exception using errcode='P0002',message='DEPARTMENT_NOT_FOUND'; end if;
 return v_id;
end $$;
alter function public.admin_upsert_department(bigint,text,text,text,boolean) owner to postgres;
revoke all on function public.admin_upsert_department(bigint,text,text,text,boolean) from public,anon,authenticated;
grant execute on function public.admin_upsert_department(bigint,text,text,text,boolean) to authenticated;

create function public.admin_upsert_service(p_id bigint,p_department_id bigint,p_code text,p_name text,p_active boolean,p_bookable boolean)
returns bigint language plpgsql security definer set search_path=''
as $$ declare v_id bigint; begin
 if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
 if p_department_id is null or p_code is null or p_name is null or p_active is null or p_bookable is null then raise exception using errcode='22023',message='SERVICE_FIELDS_REQUIRED'; end if;
 if p_id is null then insert into public.services(department_id,code,name,is_active,is_bookable) values(p_department_id,p_code,btrim(p_name),p_active,p_bookable) returning id into v_id;
 else update public.services set department_id=p_department_id,code=p_code,name=btrim(p_name),is_active=p_active,is_bookable=p_bookable,updated_at=now() where id=p_id returning id into v_id; end if;
 if v_id is null then raise exception using errcode='P0002',message='SERVICE_NOT_FOUND'; end if;
 return v_id;
end $$;
alter function public.admin_upsert_service(bigint,bigint,text,text,boolean,boolean) owner to postgres;
revoke all on function public.admin_upsert_service(bigint,bigint,text,text,boolean,boolean) from public,anon,authenticated;
grant execute on function public.admin_upsert_service(bigint,bigint,text,text,boolean,boolean) to authenticated;

create function public.admin_upsert_department_schedule(p_schedule_id bigint,p_department_id bigint,p_service_id bigint,p_service_date date,p_time_slot text,p_capacity integer,p_is_available boolean)
returns bigint language plpgsql security definer set search_path=''
as $$ declare s public.schedules%rowtype; v_count integer; v_id bigint; begin
 if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
 if p_department_id is null or p_service_id is null or p_service_date is null or p_time_slot is null or btrim(p_time_slot)='' or p_capacity is null or p_capacity<1 or p_capacity>500 or p_is_available is null then
  raise exception using errcode='22023',message='INVALID_DEPARTMENT_SCHEDULE'; end if;
 if not exists(select 1 from public.services sv join public.departments d on d.id=sv.department_id where sv.id=p_service_id and sv.department_id=p_department_id and sv.is_active and d.is_active) then
  raise exception using errcode='23514',message='ACTIVE_DEPARTMENT_SERVICE_REQUIRED'; end if;
 perform pg_advisory_xact_lock(hashtextextended('queueease-department-schedule|'||p_department_id::text||'|'||p_service_date::text||'|'||btrim(p_time_slot),0));
 if p_schedule_id is null then
  insert into public.schedules(department_id,service_id,service_date,time_slot,capacity,is_available,is_published)
   values(p_department_id,p_service_id,p_service_date,btrim(p_time_slot),p_capacity,p_is_available,false) returning id into v_id;
 else
  select * into s from public.schedules where id=p_schedule_id and department_id=p_department_id and service_id=p_service_id for update;
  if not found then raise exception using errcode='P0002',message='DEPARTMENT_SCHEDULE_NOT_FOUND'; end if;
  if (s.service_date is distinct from p_service_date or s.time_slot is distinct from btrim(p_time_slot))
     and exists(select 1 from public.appointments where schedule_id=s.id) then
   raise exception using errcode='23514',message='SCHEDULE_WITH_HISTORY_CANNOT_BE_MOVED';
  end if;
  select count(*)::integer into v_count from public.appointments where schedule_id=s.id and status in ('Pending','Confirmed');
  if p_capacity<v_count then raise exception using errcode='23514',message='CAPACITY_BELOW_ACTIVE_APPOINTMENTS'; end if;
  update public.schedules set service_date=p_service_date,time_slot=btrim(p_time_slot),capacity=p_capacity,is_available=p_is_available,updated_at=now() where id=s.id returning id into v_id;
 end if;
 perform private.write_activity(auth.uid(),'administrator','department_schedule_saved','schedule',v_id);
 return v_id;
end $$;
alter function public.admin_upsert_department_schedule(bigint,bigint,bigint,date,text,integer,boolean) owner to postgres;
revoke all on function public.admin_upsert_department_schedule(bigint,bigint,bigint,date,text,integer,boolean) from public,anon,authenticated;
grant execute on function public.admin_upsert_department_schedule(bigint,bigint,bigint,date,text,integer,boolean) to authenticated;

create function public.admin_assign_department_staff(p_user_id uuid,p_department_id bigint,p_can_check_in boolean,p_can_verify_priority boolean,p_can_manage_queue boolean,p_active boolean)
returns void language plpgsql security definer set search_path=''
as $$ begin
 if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
 if p_user_id is null or p_department_id is null then raise exception using errcode='22023',message='STAFF_AND_DEPARTMENT_REQUIRED'; end if;
 if not exists(select 1 from public.users where id=p_user_id and role='staff' and is_active) then raise exception using errcode='23514',message='ACTIVE_STAFF_ROLE_REQUIRED'; end if;
 insert into public.staff_department_assignments(user_id,department_id,can_check_in,can_verify_priority,can_manage_queue,is_active)
 values(p_user_id,p_department_id,coalesce(p_can_check_in,false),coalesce(p_can_verify_priority,false),coalesce(p_can_manage_queue,false),coalesce(p_active,true))
 on conflict(user_id,department_id) do update set can_check_in=excluded.can_check_in,can_verify_priority=excluded.can_verify_priority,can_manage_queue=excluded.can_manage_queue,is_active=excluded.is_active;
end $$;
alter function public.admin_assign_department_staff(uuid,bigint,boolean,boolean,boolean,boolean) owner to postgres;
revoke all on function public.admin_assign_department_staff(uuid,bigint,boolean,boolean,boolean,boolean) from public,anon,authenticated;
grant execute on function public.admin_assign_department_staff(uuid,bigint,boolean,boolean,boolean,boolean) to authenticated;

create function public.admin_set_staff_role(p_user_id uuid,p_enabled boolean)
returns void language plpgsql security definer set search_path=''
as $$ begin
 if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
 if p_user_id is null or p_enabled is null or p_user_id=auth.uid() then raise exception using errcode='22023',message='INVALID_STAFF_ROLE_CHANGE'; end if;
 if p_enabled then
  update public.users set role='staff',updated_at=now() where id=p_user_id and role='user' and is_active;
 else
  delete from public.staff_department_assignments where user_id=p_user_id;
  update public.users set role='user',updated_at=now() where id=p_user_id and role='staff';
 end if;
 if not found then raise exception using errcode='P0002',message='ACTIVE_PATIENT_OR_STAFF_NOT_FOUND'; end if;
end $$;
alter function public.admin_set_staff_role(uuid,boolean) owner to postgres;
revoke all on function public.admin_set_staff_role(uuid,boolean) from public,anon,authenticated;
grant execute on function public.admin_set_staff_role(uuid,boolean) to authenticated;

create function public.book_department_appointment(p_department_id bigint,p_service_id bigint,p_schedule_id bigint,p_purpose text,p_notes text default '')
returns bigint language plpgsql security definer set search_path=''
as $$ declare s public.schedules%rowtype; u public.users%rowtype; v_count integer; v_id bigint; begin
 if auth.uid() is null or not private.is_queueease_active_user() then raise exception using errcode='42501',message='ACTIVE_PATIENT_REQUIRED'; end if;
 if coalesce(btrim(p_purpose),'')='' then raise exception using errcode='22023',message='PURPOSE_REQUIRED'; end if;
 select * into u from public.users where id=auth.uid();
 select * into s from public.schedules where id=p_schedule_id and department_id=p_department_id and service_id=p_service_id for update;
 if not found or not s.is_published or not s.is_available or s.service_date<private.queueease_today() then raise exception using errcode='23514',message='SCHEDULE_UNAVAILABLE'; end if;
 if not exists(select 1 from public.booking_periods bp where bp.period_month=date_trunc('month',s.service_date)::date and bp.is_published and bp.is_open)
  or not exists(select 1 from public.services sv join public.departments d on d.id=sv.department_id where sv.id=p_service_id and sv.department_id=p_department_id and sv.is_active and sv.is_bookable and d.is_active) then raise exception using errcode='23514',message='BOOKING_NOT_PUBLISHED'; end if;
 select count(*)::integer into v_count from public.appointments where schedule_id=s.id and status in ('Pending','Confirmed');
 if v_count>=s.capacity then raise exception using errcode='23514',message='SCHEDULE_FULL'; end if;
 insert into public.appointments(user_id,schedule_id,full_name,contact_number,email,purpose,notes,appointment_date,time_slot,status)
 values(auth.uid(),s.id,u.full_name,u.contact_number,u.email,btrim(p_purpose),coalesce(p_notes,''),s.service_date,s.time_slot,'Pending') returning id into v_id;
 return v_id;
end $$;
alter function public.book_department_appointment(bigint,bigint,bigint,text,text) owner to postgres;
revoke all on function public.book_department_appointment(bigint,bigint,bigint,text,text) from public,anon,authenticated;
grant execute on function public.book_department_appointment(bigint,bigint,bigint,text,text) to authenticated;

create function public.staff_advance_department_queue(p_department_id bigint)
returns text language plpgsql security definer set search_path=''
as $$ declare v_id bigint; v_number text; v_today date:=private.queueease_today(); begin
 if not private.queueease_can_manage_queue(p_department_id) then raise exception using errcode='42501',message='DEPARTMENT_QUEUE_PERMISSION_REQUIRED'; end if;
 perform pg_advisory_xact_lock(hashtextextended('queueease-department|'||p_department_id::text||'|'||v_today::text,0));
 if exists(select 1 from public.queue_records where department_id=p_department_id and service_date=v_today and status='Serving') then
  raise exception using errcode='23514',message='QUEUE_ALREADY_SERVING'; end if;
 select id,queue_number into v_id,v_number from public.queue_records
  where department_id=p_department_id and service_date=v_today and status='Waiting'
  order by case when priority_snapshot in ('Senior','PWD') then 0 else 1 end,checked_in_at,queue_number_int
  limit 1 for update;
 if v_id is null then return null; end if;
 perform set_config('queueease.department_queue_write','on',true);
 update public.queue_records set status='Serving',updated_at=now() where id=v_id;
 perform set_config('queueease.department_queue_write','off',true);
 perform private.write_activity(auth.uid(),case when private.is_queueease_admin() then 'administrator' else 'staff' end,
  'department_queue_called','queue_record',v_id,jsonb_build_object('department_id',p_department_id,'queue_number',v_number));
 return v_number;
end $$;
alter function public.staff_advance_department_queue(bigint) owner to postgres;
revoke all on function public.staff_advance_department_queue(bigint) from public,anon,authenticated;
grant execute on function public.staff_advance_department_queue(bigint) to authenticated;

create function public.staff_set_department_queue_status(p_queue_id bigint,p_status text)
returns void language plpgsql security definer set search_path=''
as $$ declare q public.queue_records%rowtype; begin
 select * into q from public.queue_records where id=p_queue_id and department_id is not null for update;
 if not found then raise exception using errcode='P0002',message='DEPARTMENT_QUEUE_ENTRY_NOT_FOUND'; end if;
 if not private.queueease_can_manage_queue(q.department_id) then raise exception using errcode='42501',message='DEPARTMENT_QUEUE_PERMISSION_REQUIRED'; end if;
 if not ((q.status='Serving' and p_status in ('Completed','Skipped','No-show'))
  or (q.status='Waiting' and p_status in ('Skipped','No-show'))
  or (q.status='Skipped' and p_status='Waiting')) then raise exception using errcode='23514',message='INVALID_QUEUE_TRANSITION'; end if;
 perform set_config('queueease.department_queue_write','on',true);
 update public.queue_records set status=p_status,updated_at=now() where id=q.id;
 perform set_config('queueease.department_queue_write','off',true);
 if p_status='Completed' and q.appointment_id is not null then update public.appointments set status='Completed',updated_at=now() where id=q.appointment_id; end if;
 perform private.write_activity(auth.uid(),case when private.is_queueease_admin() then 'administrator' else 'staff' end,
  'department_queue_'||lower(p_status),'queue_record',q.id,jsonb_build_object('department_id',q.department_id,'appointment_id',q.appointment_id));
end $$;
alter function public.staff_set_department_queue_status(bigint,text) owner to postgres;
revoke all on function public.staff_set_department_queue_status(bigint,text) from public,anon,authenticated;
grant execute on function public.staff_set_department_queue_status(bigint,text) to authenticated;

-- Legacy cross-over RPCs have no department parameters. Keep their stored
-- definitions for old installations, but revoke their client entry points so
-- they cannot address the new schema. Department-aware replacements above are
-- the only executable calendar/check-in/queue paths after this migration.
revoke all on function public.book_appointment(date,text,text,text) from public,anon,authenticated;
revoke all on function public.get_available_slots(date) from public,anon,authenticated;
revoke all on function public.admin_upsert_schedule(date,text,integer,boolean) from public,anon,authenticated;
revoke all on function public.admin_set_queue_status(bigint,text) from public,anon,authenticated;
revoke all on function public.admin_advance_queue() from public,anon,authenticated;
revoke all on function public.admin_skip_current_queue() from public,anon,authenticated;
revoke all on function public.check_in_appointment(bigint) from public,anon,authenticated;
grant execute on function public.admin_set_queue_status(bigint,text) to authenticated;

create or replace function public.admin_advance_queue()
returns text language plpgsql security definer set search_path=''
as $$ declare v_today date:=private.queueease_today(); v_q public.queue_records%rowtype; v_uid uuid; begin
 if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
 perform private.lock_queue_day(v_today,'General');
 select * into v_q from public.queue_records where department_id is null and service_date=v_today and service_name='General' and status='Serving' order by queue_number_int limit 1 for update;
 if found then
  update public.queue_records set status='Completed' where id=v_q.id;
  if v_q.appointment_id is not null then update public.appointments set status='Completed' where id=v_q.appointment_id; end if;
 end if;
 select * into v_q from public.queue_records where department_id is null and service_date=v_today and service_name='General' and status='Waiting' order by queue_number_int limit 1 for update;
 if not found then return null; end if;
 update public.queue_records set status='Serving' where id=v_q.id;
 if v_q.appointment_id is not null then
  select user_id into v_uid from public.appointments where id=v_q.appointment_id;
  if v_uid is not null then perform private.write_notification(v_uid,'user','queue_updates','Your turn is now','Your queue number '||v_q.queue_number||' is now being served.','queue-serving-'||v_q.id::text); end if;
 end if;
 perform private.write_activity(auth.uid(),'administrator','queue_called','queue_record',v_q.id);
 return v_q.queue_number;
end $$;
alter function public.admin_advance_queue() owner to postgres;
revoke all on function public.admin_advance_queue() from public,anon,authenticated;
grant execute on function public.admin_advance_queue() to authenticated;

create or replace function public.admin_skip_current_queue()
returns void language plpgsql security definer set search_path=''
as $$ declare v_id bigint; begin
 if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
 select id into v_id from public.queue_records where department_id is null
  and service_date=private.queueease_today() and service_name='General' and status='Serving'
  order by queue_number_int limit 1;
 if v_id is null then raise exception using errcode='P0002',message='NO_LEGACY_GENERAL_QUEUE_SERVING'; end if;
 perform public.admin_set_queue_status(v_id,'Skipped');
end $$;
alter function public.admin_skip_current_queue() owner to postgres;
revoke all on function public.admin_skip_current_queue() from public,anon,authenticated;
grant execute on function public.admin_skip_current_queue() to authenticated;

create or replace function public.public_queue_snapshot()
returns jsonb language plpgsql stable security definer set search_path=''
as $$ declare v_today date:=private.queueease_today(); v_waiting jsonb; v_serving text; v_mine jsonb:=null; v_uid uuid:=auth.uid(); begin
 select 'Q-'||lpad(q.queue_number_int::text,3,'0') into v_serving from public.queue_records q
  where q.department_id is null and q.service_date=v_today and q.service_name='General' and q.status='Serving'
  order by q.queue_number_int limit 1;
 select coalesce(jsonb_agg(jsonb_build_object('queue_number','Q-'||lpad(q.queue_number_int::text,3,'0')) order by q.queue_number_int),'[]'::jsonb)
  into v_waiting from public.queue_records q where q.department_id is null and q.service_date=v_today and q.service_name='General' and q.status='Waiting';
 if v_uid is not null and private.is_queueease_active_user() then
  select jsonb_build_object('queue_number','Q-'||lpad(q.queue_number_int::text,3,'0'),'status',q.status,
   'people_ahead',(select count(*) from public.queue_records x where x.department_id is null and x.service_date=v_today and x.service_name='General' and x.status='Waiting' and x.queue_number_int<q.queue_number_int))
   into v_mine from public.queue_records q join public.appointments a on a.id=q.appointment_id
   where q.department_id is null and a.user_id=v_uid and q.service_date=v_today and q.service_name='General' and q.status in ('Waiting','Serving')
   order by q.queue_number_int limit 1;
 end if;
 return jsonb_build_object('currently_serving',v_serving,'waiting',v_waiting,'your_queue',v_mine,'updated_at',now());
end $$;
alter function public.public_queue_snapshot() owner to postgres;
revoke all on function public.public_queue_snapshot() from public,anon,authenticated;
grant execute on function public.public_queue_snapshot() to anon,authenticated;

-- Department queue transitions pass this transaction-local gate; legacy RPCs
-- cannot update department rows even if a future grant is accidentally restored.

commit;

~~~

### Migration 8/14 — 20261203110000_queueease_portal_read_operations.sql

**Safety:** Check hosted migration history first; never rerun an applied file. The exact SQL follows.

~~~sql
begin;

create function public.staff_portal_snapshot()
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare v_uid uuid:=auth.uid(); v_assignments jsonb; v_departments jsonb; v_appointments jsonb; v_queues jsonb; v_services jsonb;
begin
 if v_uid is null or not exists(select 1 from public.users where id=v_uid and role='staff' and is_active) then
  raise exception using errcode='42501',message='ACTIVE_STAFF_REQUIRED'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('department_id',a.department_id,'department_name',d.name,'code',d.code,'prefix',d.queue_prefix,'active',a.is_active,'can_check_in',a.can_check_in,'can_verify_priority',a.can_verify_priority,'can_manage_queue',a.can_manage_queue) order by d.name),'[]'::jsonb)
 into v_assignments from public.staff_department_assignments a join public.departments d on d.id=a.department_id where a.user_id=v_uid and a.is_active and d.is_active;
 select coalesce(jsonb_agg(jsonb_build_object('id',d.id,'name',d.name,'code',d.code,'prefix',d.queue_prefix,'can_check_in',a.can_check_in,'can_verify_priority',a.can_verify_priority,'can_manage_queue',a.can_manage_queue) order by d.name),'[]'::jsonb)
 into v_departments from public.staff_department_assignments a join public.departments d on d.id=a.department_id where a.user_id=v_uid and a.is_active and d.is_active;
 select coalesce(jsonb_agg(jsonb_build_object('id',ap.id,'user_id',ap.user_id,'full_name',ap.full_name,'contact_number',ap.contact_number,'email',ap.email,'purpose',ap.purpose,'appointment_date',ap.appointment_date,'time_slot',ap.time_slot,'status',ap.status,'department_id',s.department_id,'department_name',d.name,'service_id',s.service_id,'service_name',sv.name,'queue_id',q.id) order by ap.appointment_date,ap.time_slot),'[]'::jsonb)
 into v_appointments from public.appointments ap join public.schedules s on s.id=ap.schedule_id join public.departments d on d.id=s.department_id join public.services sv on sv.id=s.service_id
 join public.staff_department_assignments a on a.department_id=s.department_id and a.user_id=v_uid and a.is_active
 left join public.queue_records q on q.appointment_id=ap.id where ap.status in ('Confirmed','Pending');
 select coalesce(jsonb_agg(jsonb_build_object('id',q.id,'appointment_id',q.appointment_id,'walkin_id',q.walkin_id,'queue_number',q.queue_number,'queue_number_int',q.queue_number_int,'service_date',q.service_date,'status',q.status,'checked_in_at',q.checked_in_at,'priority',q.priority_snapshot,'department_id',q.department_id,'department_name',d.name,'service_id',q.service_id,'service_name',q.service_name,'patient_name',coalesce(ap.full_name,w.full_name)) order by q.service_date desc,q.checked_in_at,q.queue_number_int),'[]'::jsonb)
 into v_queues from public.queue_records q join public.departments d on d.id=q.department_id
 join public.staff_department_assignments a on a.department_id=q.department_id and a.user_id=v_uid and a.is_active
 left join public.appointments ap on ap.id=q.appointment_id left join public.walkin_registrations w on w.id=q.walkin_id;
 select coalesce(jsonb_agg(jsonb_build_object('id',sv.id,'department_id',sv.department_id,'name',sv.name,'active',sv.is_active,'bookable',sv.is_bookable) order by d.name,sv.name),'[]'::jsonb)
 into v_services from public.services sv join public.departments d on d.id=sv.department_id join public.staff_department_assignments a on a.department_id=sv.department_id and a.user_id=v_uid and a.is_active where d.is_active;
 return jsonb_build_object('assignments',v_assignments,'departments',v_departments,'services',v_services,'appointments',v_appointments,'queues',v_queues);
end $$;
alter function public.staff_portal_snapshot() owner to postgres;
revoke all on function public.staff_portal_snapshot() from public,anon,authenticated;
grant execute on function public.staff_portal_snapshot() to authenticated;

create function public.admin_portal_snapshot()
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare v_departments jsonb; v_services jsonb; v_schedules jsonb; v_periods jsonb; v_staff jsonb; v_appointments jsonb; v_assignments jsonb;
begin
 if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',id,'code',code,'name',name,'prefix',queue_prefix,'active',is_active) order by name),'[]'::jsonb) into v_departments from public.departments;
 select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'department_id',s.department_id,'department_name',d.name,'code',s.code,'name',s.name,'active',s.is_active,'bookable',s.is_bookable) order by d.name,s.name),'[]'::jsonb) into v_services from public.services s join public.departments d on d.id=s.department_id;
 select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'department_id',s.department_id,'department_name',d.name,'service_id',s.service_id,'service_name',sv.name,'date',s.service_date,'time_slot',s.time_slot,'capacity',s.capacity,'enabled',s.is_available,'published',s.is_published,'period_published',coalesce(bp.is_published,false),'period_open',coalesce(bp.is_open,false)) order by s.service_date,s.time_slot),'[]'::jsonb) into v_schedules from public.schedules s join public.departments d on d.id=s.department_id join public.services sv on sv.id=s.service_id left join public.booking_periods bp on bp.period_month=date_trunc('month',s.service_date)::date;
 select coalesce(jsonb_agg(jsonb_build_object('period_month',period_month,'published',is_published,'open',is_open) order by period_month desc),'[]'::jsonb) into v_periods from public.booking_periods;
 select coalesce(jsonb_agg(jsonb_build_object('id',u.id,'full_name',u.full_name,'email',u.email,'active',u.is_active,'role',u.role) order by u.full_name),'[]'::jsonb) into v_staff from public.users u where u.role in ('user','staff') and u.is_active;
 select coalesce(jsonb_agg(jsonb_build_object('user_id',a.user_id,'department_id',a.department_id,'department_name',d.name,'can_check_in',a.can_check_in,'can_verify_priority',a.can_verify_priority,'can_manage_queue',a.can_manage_queue,'active',a.is_active) order by d.name,u.full_name),'[]'::jsonb) into v_assignments from public.staff_department_assignments a join public.departments d on d.id=a.department_id join public.users u on u.id=a.user_id;
 select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'full_name',a.full_name,'email',a.email,'purpose',a.purpose,'appointment_date',a.appointment_date,'time_slot',a.time_slot,'status',a.status,'department_name',d.name,'service_name',sv.name) order by a.created_at desc),'[]'::jsonb) into v_appointments from public.appointments a left join public.schedules s on s.id=a.schedule_id left join public.departments d on d.id=s.department_id left join public.services sv on sv.id=s.service_id;
 return jsonb_build_object('departments',v_departments,'services',v_services,'schedules',v_schedules,'booking_periods',v_periods,'staff',v_staff,'assignments',v_assignments,'appointments',v_appointments);
end $$;
alter function public.admin_portal_snapshot() owner to postgres;
revoke all on function public.admin_portal_snapshot() from public,anon,authenticated;
grant execute on function public.admin_portal_snapshot() to authenticated;

commit;


~~~

### Migration 9/14 — 20261203120000_queueease_patient_live_queue.sql

**Safety:** Check hosted migration history first; never rerun an applied file. The exact SQL follows.

~~~sql
begin;

create function public.patient_live_queue_snapshot()
returns jsonb
language plpgsql
stable
security definer
set search_path=''
as $$
declare
 v_uid uuid:=auth.uid();
 v_result jsonb;
begin
 if v_uid is null or not exists(select 1 from public.users where id=v_uid and role='user' and is_active) then
  raise exception using errcode='42501',message='ACTIVE_PATIENT_REQUIRED';
 end if;
 select coalesce(jsonb_agg(jsonb_build_object(
   'queue_id',q.id,
   'queue_number',q.queue_number,
   'department_name',d.name,
   'service_name',sv.name,
   'status',q.status,
   'currently_serving',(select serving.queue_number from public.queue_records serving
      where serving.department_id=q.department_id and serving.service_date=q.service_date and serving.status='Serving'
      order by serving.queue_number_int limit 1),
   'people_ahead',case when q.status='Waiting' then (
     select count(*)::integer from public.queue_records ahead
     where ahead.department_id=q.department_id and ahead.service_date=q.service_date and ahead.status='Waiting'
       and (case when ahead.priority_snapshot in ('Senior','PWD') then 0 else 1 end,
            coalesce(ahead.checked_in_at,'infinity'::timestamptz),ahead.queue_number_int)
           < (case when q.priority_snapshot in ('Senior','PWD') then 0 else 1 end,
              coalesce(q.checked_in_at,'infinity'::timestamptz),q.queue_number_int)
   ) else 0 end,
   'updated_at',now()
 ) order by q.service_date desc,q.checked_in_at desc nulls last,q.queue_number_int desc),'[]'::jsonb)
 into v_result
 from public.queue_records q
 join public.appointments a on a.id=q.appointment_id and a.user_id=v_uid
 join public.departments d on d.id=q.department_id
 join public.services sv on sv.id=q.service_id and sv.department_id=q.department_id
 where q.department_id is not null;
 return v_result;
end $$;
alter function public.patient_live_queue_snapshot() owner to postgres;
revoke all on function public.patient_live_queue_snapshot() from public,anon,authenticated;
grant execute on function public.patient_live_queue_snapshot() to authenticated;

commit;

~~~

### Migration 10/14 — 20261203130000_queueease_training_catalog_descriptions.sql

**Safety:** Check hosted migration history first; never rerun an applied file. The exact SQL follows.

~~~sql
begin;
alter table public.departments add column description text not null default '';
alter table public.services add column description text not null default '';

create function public.admin_upsert_department_details(p_id bigint,p_code text,p_name text,p_prefix text,p_active boolean,p_description text)
returns bigint language plpgsql security definer set search_path=''
as $$ declare v_id bigint; begin
 if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
 if p_code is null or p_name is null or p_prefix is null or p_active is null or p_description is null then raise exception using errcode='22023',message='DEPARTMENT_FIELDS_REQUIRED'; end if;
 if p_id is null then insert into public.departments(code,name,queue_prefix,is_active,description) values(p_code,btrim(p_name),p_prefix,p_active,btrim(p_description)) returning id into v_id;
 else update public.departments set code=p_code,name=btrim(p_name),queue_prefix=p_prefix,is_active=p_active,description=btrim(p_description),updated_at=now() where id=p_id returning id into v_id; end if;
 if v_id is null then raise exception using errcode='P0002',message='DEPARTMENT_NOT_FOUND'; end if;
 return v_id;
end $$;
alter function public.admin_upsert_department_details(bigint,text,text,text,boolean,text) owner to postgres;
revoke all on function public.admin_upsert_department_details(bigint,text,text,text,boolean,text) from public,anon,authenticated;
grant execute on function public.admin_upsert_department_details(bigint,text,text,text,boolean,text) to authenticated;

create function public.admin_upsert_service_details(p_id bigint,p_department_id bigint,p_code text,p_name text,p_active boolean,p_bookable boolean,p_description text)
returns bigint language plpgsql security definer set search_path=''
as $$ declare v_id bigint; begin
 if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
 if p_department_id is null or p_code is null or p_name is null or p_active is null or p_bookable is null or p_description is null then raise exception using errcode='22023',message='SERVICE_FIELDS_REQUIRED'; end if;
 if p_id is null then insert into public.services(department_id,code,name,is_active,is_bookable,description) values(p_department_id,p_code,btrim(p_name),p_active,p_bookable,btrim(p_description)) returning id into v_id;
 else update public.services set department_id=p_department_id,code=p_code,name=btrim(p_name),is_active=p_active,is_bookable=p_bookable,description=btrim(p_description),updated_at=now() where id=p_id returning id into v_id; end if;
 if v_id is null then raise exception using errcode='P0002',message='SERVICE_NOT_FOUND'; end if;
 return v_id;
end $$;
alter function public.admin_upsert_service_details(bigint,bigint,text,text,boolean,boolean,text) owner to postgres;
revoke all on function public.admin_upsert_service_details(bigint,bigint,text,text,boolean,boolean,text) from public,anon,authenticated;
grant execute on function public.admin_upsert_service_details(bigint,bigint,text,text,boolean,boolean,text) to authenticated;

create or replace function public.get_patient_booking_catalog()
returns jsonb language sql stable security definer set search_path=''
as $$ select jsonb_build_object(
 'departments',coalesce((select jsonb_agg(jsonb_build_object('id',d.id,'code',d.code,'name',d.name,'description',d.description) order by d.name) from public.departments d where d.is_active),'[]'::jsonb),
 'services',coalesce((select jsonb_agg(jsonb_build_object('id',s.id,'department_id',s.department_id,'code',s.code,'name',s.name,'description',s.description) order by s.name) from public.services s join public.departments d on d.id=s.department_id where s.is_active and s.is_bookable and d.is_active),'[]'::jsonb)) $$;
alter function public.get_patient_booking_catalog() owner to postgres;
revoke all on function public.get_patient_booking_catalog() from public,authenticated;
grant execute on function public.get_patient_booking_catalog() to anon,authenticated;

create or replace function public.admin_portal_snapshot()
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare v_departments jsonb; v_services jsonb; v_schedules jsonb; v_periods jsonb; v_staff jsonb; v_appointments jsonb; v_assignments jsonb;
begin
 if not private.is_queueease_admin() then raise exception using errcode='42501',message='ADMIN_REQUIRED'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',id,'code',code,'name',name,'prefix',queue_prefix,'description',description,'active',is_active) order by name),'[]'::jsonb) into v_departments from public.departments;
 select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'department_id',s.department_id,'department_name',d.name,'code',s.code,'name',s.name,'description',s.description,'active',s.is_active,'bookable',s.is_bookable) order by d.name,s.name),'[]'::jsonb) into v_services from public.services s join public.departments d on d.id=s.department_id;
 select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'department_id',s.department_id,'department_name',d.name,'service_id',s.service_id,'service_name',sv.name,'date',s.service_date,'time_slot',s.time_slot,'capacity',s.capacity,'enabled',s.is_available,'published',s.is_published,'period_published',coalesce(bp.is_published,false),'period_open',coalesce(bp.is_open,false)) order by s.service_date,s.time_slot),'[]'::jsonb) into v_schedules from public.schedules s join public.departments d on d.id=s.department_id join public.services sv on sv.id=s.service_id left join public.booking_periods bp on bp.period_month=date_trunc('month',s.service_date)::date;
 select coalesce(jsonb_agg(jsonb_build_object('period_month',period_month,'published',is_published,'open',is_open) order by period_month desc),'[]'::jsonb) into v_periods from public.booking_periods;
 select coalesce(jsonb_agg(jsonb_build_object('id',u.id,'full_name',u.full_name,'email',u.email,'active',u.is_active,'role',u.role) order by u.full_name),'[]'::jsonb) into v_staff from public.users u where u.role in ('user','staff') and u.is_active;
 select coalesce(jsonb_agg(jsonb_build_object('user_id',a.user_id,'department_id',a.department_id,'department_name',d.name,'can_check_in',a.can_check_in,'can_verify_priority',a.can_verify_priority,'can_manage_queue',a.can_manage_queue,'active',a.is_active) order by d.name,u.full_name),'[]'::jsonb) into v_assignments from public.staff_department_assignments a join public.departments d on d.id=a.department_id join public.users u on u.id=a.user_id;
 select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'full_name',a.full_name,'email',a.email,'purpose',a.purpose,'appointment_date',a.appointment_date,'time_slot',a.time_slot,'status',a.status,'department_name',d.name,'service_name',sv.name) order by a.created_at desc),'[]'::jsonb) into v_appointments from public.appointments a left join public.schedules s on s.id=a.schedule_id left join public.departments d on d.id=s.department_id left join public.services sv on sv.id=s.service_id;
 return jsonb_build_object('departments',v_departments,'services',v_services,'schedules',v_schedules,'booking_periods',v_periods,'staff',v_staff,'assignments',v_assignments,'appointments',v_appointments);
end $$;
alter function public.admin_portal_snapshot() owner to postgres;
revoke all on function public.admin_portal_snapshot() from public,anon,authenticated;
grant execute on function public.admin_portal_snapshot() to authenticated;

commit;

~~~

### Migration 11/14 — 20261203140000_queueease_admin_queue_snapshot_and_activity.sql

**Safety:** Check hosted migration history first; never rerun an applied file. The exact SQL follows.

~~~sql
begin;

-- Keep the public display contract stable and reassert its exact no-argument
-- signature in the complete migration chain. This projection contains queue
-- numbers and department labels only; it never returns patient identity data.
create or replace function public.public_department_queue_snapshot()
returns jsonb
language sql
stable
security definer
set search_path=''
as $$
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'department_id', d.id,
        'department_name', d.name,
        'currently_serving', (
          select q.queue_number
          from public.queue_records q
          where q.department_id = d.id
            and q.service_date = private.queueease_today()
            and q.status = 'Serving'
          order by q.queue_number_int
          limit 1
        ),
        'waiting', (
          select coalesce(
            jsonb_agg(
              x.queue_number
              order by case when x.priority_snapshot in ('Senior', 'PWD') then 0 else 1 end,
                x.checked_in_at,
                x.queue_number_int
            ),
            '[]'::jsonb
          )
          from public.queue_records x
          where x.department_id = d.id
            and x.service_date = private.queueease_today()
            and x.status = 'Waiting'
        ),
        'services', (
          select coalesce(
            jsonb_agg(
              jsonb_build_object(
                'service_id', sv.id,
                'service_name', sv.name,
                'currently_serving', (
                  select q.queue_number
                  from public.queue_records q
                  where q.department_id = d.id
                    and q.service_id = sv.id
                    and q.service_date = private.queueease_today()
                    and q.status = 'Serving'
                  order by q.queue_number_int
                  limit 1
                ),
                'waiting', (
                  select coalesce(
                    jsonb_agg(x.queue_number order by case when x.priority_snapshot in ('Senior', 'PWD') then 0 else 1 end,x.checked_in_at,x.queue_number_int),
                    '[]'::jsonb
                  )
                  from public.queue_records x
                  where x.department_id = d.id
                    and x.service_id = sv.id
                    and x.service_date = private.queueease_today()
                    and x.status = 'Waiting'
                )
              ) order by sv.name
            ),
            '[]'::jsonb
          )
          from public.services sv
          where sv.department_id = d.id
            and sv.is_active
            and exists (
              select 1 from public.queue_records q
              where q.department_id = d.id
                and q.service_id = sv.id
                and q.service_date = private.queueease_today()
                and q.status in ('Waiting', 'Serving')
            )
        )
      ) order by d.name
    ),
    '[]'::jsonb
  )
  from public.departments d
  where d.is_active;
$$;
alter function public.public_department_queue_snapshot() owner to postgres;
revoke all on function public.public_department_queue_snapshot() from public, authenticated;
grant execute on function public.public_department_queue_snapshot() to anon, authenticated;

-- The authenticated admin dashboard gets its own role-checked queue projection
-- through admin_portal_snapshot. Staff continue to use staff_portal_snapshot,
-- which filters queues by active department assignment.
create or replace function public.admin_portal_snapshot()
returns jsonb
language plpgsql
stable
security definer
set search_path=''
as $$
declare
  v_departments jsonb;
  v_services jsonb;
  v_schedules jsonb;
  v_periods jsonb;
  v_staff jsonb;
  v_appointments jsonb;
  v_assignments jsonb;
  v_queues jsonb;
begin
  if not private.is_queueease_admin() then
    raise exception using errcode='42501', message='ADMIN_REQUIRED';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object('id',id,'code',code,'name',name,'prefix',queue_prefix,'description',description,'active',is_active) order by name),'[]'::jsonb)
    into v_departments from public.departments;
  select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'department_id',s.department_id,'department_name',d.name,'code',s.code,'name',s.name,'description',s.description,'active',s.is_active,'bookable',s.is_bookable) order by d.name,s.name),'[]'::jsonb)
    into v_services from public.services s join public.departments d on d.id=s.department_id;
  select coalesce(jsonb_agg(jsonb_build_object('id',s.id,'department_id',s.department_id,'department_name',d.name,'service_id',s.service_id,'service_name',sv.name,'date',s.service_date,'time_slot',s.time_slot,'capacity',s.capacity,'enabled',s.is_available,'published',s.is_published,'period_published',coalesce(bp.is_published,false),'period_open',coalesce(bp.is_open,false)) order by s.service_date,s.time_slot),'[]'::jsonb)
    into v_schedules from public.schedules s join public.departments d on d.id=s.department_id join public.services sv on sv.id=s.service_id left join public.booking_periods bp on bp.period_month=date_trunc('month',s.service_date)::date;
  select coalesce(jsonb_agg(jsonb_build_object('period_month',period_month,'published',is_published,'open',is_open) order by period_month desc),'[]'::jsonb)
    into v_periods from public.booking_periods;
  select coalesce(jsonb_agg(jsonb_build_object('id',u.id,'full_name',u.full_name,'email',u.email,'active',u.is_active,'role',u.role) order by u.full_name),'[]'::jsonb)
    into v_staff from public.users u where u.role in ('user','staff') and u.is_active;
  select coalesce(jsonb_agg(jsonb_build_object('user_id',a.user_id,'department_id',a.department_id,'department_name',d.name,'can_check_in',a.can_check_in,'can_verify_priority',a.can_verify_priority,'can_manage_queue',a.can_manage_queue,'active',a.is_active) order by d.name,u.full_name),'[]'::jsonb)
    into v_assignments from public.staff_department_assignments a join public.departments d on d.id=a.department_id join public.users u on u.id=a.user_id;
  select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'full_name',a.full_name,'email',a.email,'purpose',a.purpose,'appointment_date',a.appointment_date,'time_slot',a.time_slot,'status',a.status,'department_name',d.name,'service_name',sv.name) order by a.created_at desc),'[]'::jsonb)
    into v_appointments from public.appointments a left join public.schedules s on s.id=a.schedule_id left join public.departments d on d.id=s.department_id left join public.services sv on sv.id=s.service_id;
  select coalesce(jsonb_agg(jsonb_build_object(
      'department_id',d.id,
      'department_name',d.name,
      'currently_serving',(select q.queue_number from public.queue_records q where q.department_id=d.id and q.service_date=private.queueease_today() and q.status='Serving' order by q.queue_number_int limit 1),
      'waiting',(select coalesce(jsonb_agg(x.queue_number order by case when x.priority_snapshot in ('Senior','PWD') then 0 else 1 end,x.checked_in_at,x.queue_number_int),'[]'::jsonb) from public.queue_records x where x.department_id=d.id and x.service_date=private.queueease_today() and x.status='Waiting')
    ) order by d.name),'[]'::jsonb)
    into v_queues from public.departments d where d.is_active;

  return jsonb_build_object('departments',v_departments,'services',v_services,'schedules',v_schedules,'booking_periods',v_periods,'staff',v_staff,'assignments',v_assignments,'appointments',v_appointments,'queues',v_queues);
end;
$$;
alter function public.admin_portal_snapshot() owner to postgres;
revoke all on function public.admin_portal_snapshot() from public, anon, authenticated;
grant execute on function public.admin_portal_snapshot() to authenticated;

commit;

-- Ensure PostgREST sees the no-argument public RPC and updated admin snapshot.
notify pgrst, 'reload schema';

~~~

### Migration 12/14 — 20261203150000_queueease_snapshot_scope_corrections.sql

**Safety:** Check hosted migration history first; never rerun an applied file. The exact SQL follows.

~~~sql
begin;

-- Staff receive only appointments ready for check-in. Department assignments
-- still scope the snapshot, and queue data remains assignment-scoped.
create or replace function public.staff_portal_snapshot()
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare v_uid uuid:=auth.uid(); v_assignments jsonb; v_departments jsonb; v_appointments jsonb; v_queues jsonb; v_services jsonb;
begin
 if v_uid is null or not exists(select 1 from public.users where id=v_uid and role='staff' and is_active) then
  raise exception using errcode='42501',message='ACTIVE_STAFF_REQUIRED'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('department_id',a.department_id,'department_name',d.name,'code',d.code,'prefix',d.queue_prefix,'active',a.is_active,'can_check_in',a.can_check_in,'can_verify_priority',a.can_verify_priority,'can_manage_queue',a.can_manage_queue) order by d.name),'[]'::jsonb)
 into v_assignments from public.staff_department_assignments a join public.departments d on d.id=a.department_id where a.user_id=v_uid and a.is_active and d.is_active;
 select coalesce(jsonb_agg(jsonb_build_object('id',d.id,'name',d.name,'code',d.code,'prefix',d.queue_prefix,'can_check_in',a.can_check_in,'can_verify_priority',a.can_verify_priority,'can_manage_queue',a.can_manage_queue) order by d.name),'[]'::jsonb)
 into v_departments from public.staff_department_assignments a join public.departments d on d.id=a.department_id where a.user_id=v_uid and a.is_active and d.is_active;
 select coalesce(jsonb_agg(jsonb_build_object('id',ap.id,'user_id',ap.user_id,'full_name',ap.full_name,'contact_number',ap.contact_number,'email',ap.email,'purpose',ap.purpose,'appointment_date',ap.appointment_date,'time_slot',ap.time_slot,'status',ap.status,'department_id',s.department_id,'department_name',d.name,'service_id',s.service_id,'service_name',sv.name,'queue_id',q.id) order by ap.appointment_date,ap.time_slot),'[]'::jsonb)
 into v_appointments from public.appointments ap join public.schedules s on s.id=ap.schedule_id join public.departments d on d.id=s.department_id join public.services sv on sv.id=s.service_id
 join public.staff_department_assignments a on a.department_id=s.department_id and a.user_id=v_uid and a.is_active
 left join public.queue_records q on q.appointment_id=ap.id where ap.status='Confirmed';
 select coalesce(jsonb_agg(jsonb_build_object('id',q.id,'appointment_id',q.appointment_id,'walkin_id',q.walkin_id,'queue_number',q.queue_number,'queue_number_int',q.queue_number_int,'service_date',q.service_date,'status',q.status,'checked_in_at',q.checked_in_at,'priority',q.priority_snapshot,'department_id',q.department_id,'department_name',d.name,'service_id',q.service_id,'service_name',q.service_name,'patient_name',coalesce(ap.full_name,w.full_name)) order by q.service_date desc,q.checked_in_at,q.queue_number_int),'[]'::jsonb)
 into v_queues from public.queue_records q join public.departments d on d.id=q.department_id
 join public.staff_department_assignments a on a.department_id=q.department_id and a.user_id=v_uid and a.is_active
 left join public.appointments ap on ap.id=q.appointment_id left join public.walkin_registrations w on w.id=q.walkin_id;
 select coalesce(jsonb_agg(jsonb_build_object('id',sv.id,'department_id',sv.department_id,'name',sv.name,'active',sv.is_active,'bookable',sv.is_bookable) order by d.name,sv.name),'[]'::jsonb)
 into v_services from public.services sv join public.departments d on d.id=sv.department_id join public.staff_department_assignments a on a.department_id=sv.department_id and a.user_id=v_uid and a.is_active where d.is_active;
 return jsonb_build_object('assignments',v_assignments,'departments',v_departments,'services',v_services,'appointments',v_appointments,'queues',v_queues);
end $$;
alter function public.staff_portal_snapshot() owner to postgres;
revoke all on function public.staff_portal_snapshot() from public,anon,authenticated;
grant execute on function public.staff_portal_snapshot() to authenticated;

-- Reject a NULL priority as a validation error instead of relying on a later
-- NOT NULL constraint failure. No proof rule is introduced by this correction.
create or replace function public.admin_verify_patient_priority(p_user_id uuid,p_department_id bigint,p_priority text)
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v_policy text; v_department_id bigint;
begin
 if p_priority is null or p_priority not in ('Senior','PWD') then raise exception using errcode='22023',message='PRIORITY_MUST_BE_SENIOR_OR_PWD'; end if;
 v_department_id:=p_department_id;
 if not exists(select 1 from public.departments where id=v_department_id and is_active) then
  raise exception using errcode='P0002',message='ACTIVE_DEPARTMENT_REQUIRED'; end if;
 if not private.is_queueease_admin() and not exists(select 1 from public.staff_department_assignments x join public.users staff on staff.id=x.user_id
  where x.user_id=auth.uid() and staff.role='staff' and staff.is_active and x.is_active and x.can_verify_priority and x.department_id=v_department_id) then
  raise exception using errcode='42501',message='PRIORITY_VERIFIER_REQUIRED'; end if;
 select setting_value into v_policy from public.system_settings where setting_name='queueease_priority_proof_policy';
 if coalesce(btrim(v_policy),'')='' then raise exception using errcode='55000',message='PRIORITY_PROOF_POLICY_UNCONFIRMED'; end if;
 if not exists(select 1 from public.users where id=p_user_id and is_active and role='user') then raise exception using errcode='P0002',message='ACTIVE_PATIENT_NOT_FOUND'; end if;
 insert into public.patient_priority_verifications(user_id,department_id,priority_type,verified_at,verified_by)
 values(p_user_id,v_department_id,p_priority,now(),auth.uid())
 on conflict(user_id,department_id) do update set priority_type=excluded.priority_type,verified_at=excluded.verified_at,verified_by=excluded.verified_by;
 perform private.write_activity(auth.uid(),case when private.is_queueease_admin() then 'administrator' else 'staff' end,
  'patient_priority_verified','user',null,jsonb_build_object('patient_user_id',p_user_id,'department_id',v_department_id,'priority',p_priority));
 return jsonb_build_object('user_id',p_user_id,'department_id',v_department_id,'priority',p_priority,'verified_at',now());
end $$;
alter function public.admin_verify_patient_priority(uuid,bigint,text) owner to postgres;
revoke all on function public.admin_verify_patient_priority(uuid,bigint,text) from public,anon,authenticated;
grant execute on function public.admin_verify_patient_priority(uuid,bigint,text) to authenticated;

-- Keep the legacy General-queue fields for older callers while adding the
-- current privacy-safe department snapshot used by all-department displays.
create or replace function public.public_queue_snapshot()
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare v_today date:=private.queueease_today(); v_waiting jsonb; v_serving text; v_mine jsonb:=null; v_uid uuid:=auth.uid();
begin
 select 'Q-'||lpad(q.queue_number_int::text,3,'0') into v_serving from public.queue_records q
 where q.department_id is null and q.service_date=v_today and q.service_name='General' and q.status='Serving'
 order by q.queue_number_int limit 1;
 select coalesce(jsonb_agg(jsonb_build_object('queue_number','Q-'||lpad(q.queue_number_int::text,3,'0')) order by q.queue_number_int),'[]'::jsonb)
 into v_waiting from public.queue_records q where q.department_id is null and q.service_date=v_today and q.service_name='General' and q.status='Waiting';
 if v_uid is not null and private.is_queueease_active_user() then
  select jsonb_build_object('queue_number','Q-'||lpad(q.queue_number_int::text,3,'0'),'status',q.status,
   'people_ahead',(select count(*) from public.queue_records x where x.department_id is null and x.service_date=v_today and x.service_name='General' and x.status='Waiting' and x.queue_number_int<q.queue_number_int))
  into v_mine from public.queue_records q join public.appointments a on a.id=q.appointment_id
  where q.department_id is null and a.user_id=v_uid and q.service_date=v_today and q.service_name='General' and q.status in ('Waiting','Serving')
  order by q.queue_number_int limit 1;
 end if;
 return jsonb_build_object('currently_serving',v_serving,'waiting',v_waiting,'your_queue',v_mine,'updated_at',now(),
   'departments',public.public_department_queue_snapshot());
end $$;
alter function public.public_queue_snapshot() owner to postgres;
revoke all on function public.public_queue_snapshot() from public,anon,authenticated;
grant execute on function public.public_queue_snapshot() to anon,authenticated;

notify pgrst, 'reload schema';
commit;

~~~

### Migration 13/14 — 20261203160000_queueease_staff_account_management.sql

**Safety:** Check hosted migration history first; never rerun an applied file. The exact SQL follows.

~~~sql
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

~~~

### Migration 14/14 — 20261203170000_queueease_patient_appointment_history.sql

**Safety:** Check hosted migration history first; never rerun an applied file. The exact SQL follows.

~~~sql
begin;

-- Patient history is scoped to auth.uid() and enriched through existing links.
-- This adds no columns and does not infer relationships for historical rows.
do $preflight$
begin
  if pg_catalog.to_regclass('public.appointments') is null
     or pg_catalog.to_regclass('public.schedules') is null
     or pg_catalog.to_regclass('public.departments') is null
     or pg_catalog.to_regclass('public.services') is null
     or pg_catalog.to_regclass('public.queue_records') is null
     or pg_catalog.to_regprocedure('private.is_queueease_active_user()') is null then
    raise exception 'QueueEase patient history prerequisites are missing.';
  end if;
  if not exists(select 1 from pg_catalog.pg_attribute where attrelid='public.appointments'::regclass and attname='user_id' and atttypid='uuid'::regtype and not attisdropped)
     or not exists(select 1 from pg_catalog.pg_attribute where attrelid='public.appointments'::regclass and attname='schedule_id' and atttypid='bigint'::regtype and not attisdropped)
     or not exists(select 1 from pg_catalog.pg_attribute where attrelid='public.schedules'::regclass and attname='service_id' and atttypid='bigint'::regtype and not attisdropped)
     or not exists(select 1 from pg_catalog.pg_attribute where attrelid='public.schedules'::regclass and attname='department_id' and atttypid='bigint'::regtype and not attisdropped) then
    raise exception 'QueueEase patient history relationship columns differ from the canonical local schema.';
  end if;
end
$preflight$;

create function public.patient_appointment_history()
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare v_uid uuid:=auth.uid(); v_history jsonb;
begin
  if v_uid is null or not private.is_queueease_active_user() then
    raise exception using errcode='42501',message='ACTIVE_PATIENT_REQUIRED';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'id',a.id,'purpose',a.purpose,'notes',a.notes,
    'appointment_date',a.appointment_date,'time_slot',a.time_slot,
    'status',a.status,'created_at',a.created_at,
    'department_name',d.name,'service_name',sv.name,
    'queue_number',q.queue_number,'queue_status',q.status
  ) order by a.appointment_date desc,a.created_at desc),'[]'::jsonb)
  into v_history
  from public.appointments a
  left join public.schedules s on s.id=a.schedule_id
  left join public.departments d on d.id=s.department_id
  left join public.services sv on sv.id=s.service_id and sv.department_id=s.department_id
  left join lateral (
    select qr.queue_number,qr.status from public.queue_records qr
    where qr.appointment_id=a.id order by qr.created_at desc,qr.id desc limit 1
  ) q on true
  where a.user_id=v_uid;
  return v_history;
end
$$;
alter function public.patient_appointment_history() owner to postgres;
revoke all on function public.patient_appointment_history() from public,anon,authenticated;
grant execute on function public.patient_appointment_history() to authenticated;

commit;
notify pgrst,'reload schema';

~~~

## Edge Functions and Supabase configuration

### Required active function: admin-invite-staff

`supabase/config.toml` sets `verify_jwt = true`. The current function source accepts a staged invitation UUID, validates the bearer token and active administrator profile/row, reads staged invitation details, claims the invitation through the service client, sends Auth email with the fixed GitHub Pages redirect, then invokes service-role claim/activation/release RPCs through the shared workflow helper. The service-role secret is read only from Edge Function environment and is not part of frontend code. Production has `admin-invite-staff` deployed and ACTIVE at version 2 with JWT verification enabled; `login-with-mobile` is not deployed. Auth SMTP/template settings and invitation email delivery or acceptance have not been verified. Production check-in remains disabled and the priority proof policy remains unset. This source review does not establish successful production invitation behavior.

Required Edge Function environment variable names (no values included):
- SUPABASE_URL
- SUPABASE_ANON_KEY or SUPABASE_PUBLISHABLE_KEY
- SUPABASE_SERVICE_ROLE_KEY (secret; never expose to browser or logs)
- QUEUEEASE_ALLOWED_ORIGINS (comma-separated exact origins; review src shared CORS defaults before setting)

Auth and dashboard settings:
1. Set the Auth Site URL to the approved application origin/base.
2. Add only approved redirect URLs for local/staging/production.
3. Configure/test Auth invitation email template and SMTP/provider; HTTP success does not confirm email delivery.
4. Add the approved frontend origins to QUEUEEASE_ALLOWED_ORIGINS.
5. Expose only intended PostgREST schemas (public, with private unexposed; do not expose auth or secrets).
6. Deploy only after SQL prerequisites and code review, with JWT verification enabled:
   supabase functions deploy admin-invite-staff --project-ref thwuxazrlrkcfjjvozab
7. Smoke-test with an authorized test admin and controlled test inbox. Do not invite real staff without approval.

### Archived Edge Function source excerpt (not current source): admin-invite-staff

~~~typescriptimport { createClient } from 'https://esm.sh/@supabase/supabase-js@2.119.0'
import { getCorsHeaders, isAllowedCorsPreflight } from '../_shared/cors.js'

function json(body: Record<string, unknown>, status: number, cors: Record<string, string>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
  })
}

Deno.serve(async (request: Request) => {
  const origin = request.headers.get('Origin') || ''
  const cors = getCorsHeaders(origin, Deno.env.get('QUEUEEASE_ALLOWED_ORIGINS') || '')
  if (!cors) return new Response(null, { status: 403 })

  if (request.method === 'OPTIONS') {
    const method = request.headers.get('Access-Control-Request-Method')
    const headers = request.headers.get('Access-Control-Request-Headers') || ''
    if (!isAllowedCorsPreflight(method, headers)) return json({ error: 'Request not allowed.' }, 400, cors)
    return new Response(null, { status: 204, headers: cors })
  }
  if (request.method !== 'POST') return json({ error: 'Request not allowed.' }, 405, cors)

  try {
    const authorization = request.headers.get('Authorization')
    const url = Deno.env.get('SUPABASE_URL')
    const anonKey = Deno.env.get('SUPABASE_ANON_KEY') || Deno.env.get('SUPABASE_PUBLISHABLE_KEY')
    const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
    if (!authorization || !url || !anonKey || !serviceRoleKey) {
      return json({ error: 'Staff invitation is unavailable.' }, 503, cors)
    }

    const bodyText = await request.text()
    if (bodyText.length > 4096) return json({ error: 'Invalid staff details.' }, 400, cors)
    let body: unknown
    try { body = JSON.parse(bodyText) } catch { return json({ error: 'Invalid staff details.' }, 400, cors) }
    if (typeof body !== 'object' || body === null) return json({ error: 'Invalid staff details.' }, 400, cors)
    const { fullName, email, contactNumber } = body as Record<string, unknown>
    if (typeof fullName !== 'string' || typeof email !== 'string' || typeof contactNumber !== 'string') {
      return json({ error: 'Name, email, and mobile number are required.' }, 400, cors)
    }
    const cleanName = fullName.trim().replace(/\s+/g, ' ')
    const cleanEmail = email.trim().toLowerCase()
    const cleanPhone = contactNumber.trim()
    if (cleanName.length < 2 || cleanName.length > 120 || /[\u0000-\u001f\u007f]/.test(cleanName)
      || cleanEmail.length > 190 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(cleanEmail)
      || cleanPhone.length < 7 || cleanPhone.length > 30 || !/^[+0-9() .-]+$/.test(cleanPhone)) {
      return json({ error: 'Enter a valid name, email, and mobile number.' }, 400, cors)
    }

    const caller = createClient(url, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    })
    const bearerToken = authorization.replace(/^Bearer\s+/i, '')
    if (!bearerToken || bearerToken.length > 8192) return json({ error: 'An administrator session is required.' }, 401, cors)
    const { data: authData, error: authError } = await caller.auth.getUser(bearerToken)
    if (authError || !authData.user) return json({ error: 'An administrator session is required.' }, 401, cors)

    const { data: profile, error: profileError } = await caller.from('users')
      .select('id,role,is_active').eq('id', authData.user.id).maybeSingle()
    if (profileError) throw profileError
    const { data: adminRecord, error: adminError } = await caller.from('administrators')
      .select('id').eq('id', authData.user.id).eq('is_active', true).maybeSingle()
    if (adminError) throw adminError
    if (!profile || profile.role !== 'admin' || !profile.is_active || !adminRecord) {
      return json({ error: 'Administrator access is required.' }, 403, cors)
    }

    const service = createClient(url, serviceRoleKey, { auth: { persistSession: false, autoRefreshToken: false } })
    const { data: invited, error: inviteError } = await service.auth.admin.inviteUserByEmail(cleanEmail, {
      data: { full_name: cleanName, contact_number: cleanPhone },
    })
    if (inviteError || !invited.user) {
      return json({ error: 'The staff invitation could not be created. Check the account list and email address.' }, 409, cors)
    }

    // The authenticated caller executes the database role RPC, so the service
    // key never decides or assigns application roles.
    const { error: roleError } = await caller.rpc('admin_set_staff_role', {
      p_user_id: invited.user.id,
      p_enabled: true,
    })
    if (roleError) {
      return json({ error: 'The invite was sent, but staff activation did not finish. Refresh the staff list and activate the invited account.' }, 409, cors)
    }
    return json({ user_id: invited.user.id, email: cleanEmail, invited: true }, 201, cors)
  } catch (error) {
    console.error('admin-invite-staff failed', error)
    return json({ error: 'Staff invitation could not be completed.' }, 500, cors)
  }
})
~~~

### Complete shared dependency: supabase/functions/_shared/cors.js

~~~javascriptconst DEFAULT_ALLOWED_ORIGINS = [
  'http://localhost:5173',
  'https://shanietmyst.github.io',
]

const ALLOWED_REQUEST_HEADERS = [
  'authorization',
  'apikey',
  'content-type',
  'x-client-info',
  'x-supabase-api-version',
  'x-retry-count',
  'traceparent',
  'tracestate',
  'baggage',
]

export function getCorsHeaders(origin, additionalAllowedOrigins = '') {
  const allowedOrigins = new Set([
    ...DEFAULT_ALLOWED_ORIGINS,
    ...additionalAllowedOrigins.split(',').map((value) => value.trim()).filter(Boolean),
  ])
  if (!origin || !allowedOrigins.has(origin)) return null

  return {
    'Access-Control-Allow-Origin': origin,
    'Access-Control-Allow-Headers': ALLOWED_REQUEST_HEADERS.join(', '),
    'Access-Control-Allow-Methods': 'POST, OPTIONS',
    'Access-Control-Max-Age': '86400',
    'Vary': 'Origin',
  }
}

export function isAllowedCorsPreflight(requestedMethod, requestedHeaders = '') {
  if (requestedMethod && requestedMethod.trim().toUpperCase() !== 'POST') return false
  const allowedHeaders = new Set(ALLOWED_REQUEST_HEADERS)
  return requestedHeaders
    .split(',')
    .map((header) => header.trim().toLowerCase())
    .filter(Boolean)
    .every((header) => allowedHeaders.has(header))
}
~~~

This excerpt is not the current function source and omits the shared invitation workflow module. Review `supabase/functions/admin-invite-staff/index.ts` and its imported dependencies as the current source of truth. The presence of this archived excerpt does not prove production deployment.

## Deferred Edge Function — do not deploy

login-with-mobile is present in supabase/functions/login-with-mobile/index.ts and config.toml has verify_jwt=false. The active frontend uses email/password and never invokes it. This endpoint requires a separately approved shared atomic rate-limit service plus QUEUEEASE_PHONE_RATE_LIMIT_URL, QUEUEEASE_PHONE_RATE_LIMIT_SECRET and QUEUEEASE_PHONE_RATE_LIMIT_HMAC_KEY. It is not part of the current deployment. Do not set these values or deploy the function as part of this handoff.

## Optional training/test data (local disposable database only)

- supabase/tests/department_workflows_setup.sql creates synthetic .invalid test users and test departments Alpha/Beta with fixed test IDs.
- supabase/tests/legacy_general_history_seed.sql creates a deliberately synthetic historical General row to test migration preservation.
- supabase/tests/training_sample_seed.sql inserts explicitly labelled fictional training departments, services, schedules, appointments, queues, notifications and activity log data. It requires queueease.allow_training_seed=on.
- Assertions: department_workflows_assertions.sql, rpc_signature_assertions.sql, training_sample_assertions.sql.
- Harness: supabase/tests/run_local_workflow_tests.ps1 requires Docker's Linux engine and a disposable local database.
Never execute test setup/seeds against the hosted project.

## Expected post-deployment verification

1. Migration journal contains only the approved missing versions; no duplicate function overloads or manually repaired history.
2. Every RPC in supabase/RPC_CONTRACT_AUDIT.md matches exact identity arguments, PostgREST parameter names and result shape. Anon executes public catalog/availability/queue calls only; authenticated functions still enforce identity/assignment/admin checks.
3. RLS remains enabled on all intended tables. No anonymous patient/staff/admin/activity access or broad mutation grants.
4. Concurrent bookings respect capacity. Approval creates no queue. Check-in creates one queue; duplicate is rejected. Queue ordering is priority then FIFO.
5. Staff cannot inspect or mutate an unassigned department. Patient history/live queue cannot expose another patient. Public snapshot excludes identity, contact, appointment and purpose.
6. Appointment and queue keys/statuses match before-migration baseline. Historical General IDs/numbers and null department/service values remain unchanged absent verified source data.
7. Invite rejects unauthenticated/non-admin callers. A controlled test invitation uses configured Auth SMTP/template and staff role is assigned only through the guarded RPC.
8. After approved SQL, refresh PostgREST schema cache (migration 11 and later already include NOTIFY pgrst, 'reload schema'), then smoke-test each dashboard. Do not replace backend errors with mock data.

## Unresolved live-only dependencies and risks

- Production facts supplied for the current review include the migration versions named above. This handoff does not establish complete migration parity or end-to-end production behavior.
- No actual department/service catalog, operational rules, cancellation policy, or priority proof policy is invented here. An administrator must provide approved values.
- Reconcile historic migration prerequisites (including patient terminology history) before selecting a deployment subset.
- Invitation email needs valid Auth redirect/template/SMTP configuration and a dedicated test.
- The isolated SQL workflow suite was previously reported as passing; this handoff does not claim it was rerun for this documentation pass or that production workflows passed.
- This document contains an archived 14-migration SQL snapshot; it is not the current canonical manifest and must not be used instead of the current migration directory.
