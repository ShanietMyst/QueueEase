# QueueEase Supabase operations

## Current local application and migration path

The active React entry point (`src/ActiveApp.jsx`) defaults to Supabase-backed `LiveApp`; browser demo mode is opt-in. Local migration filenames have been reconciled to supplied remote versions where the remote migration name explicitly identifies the original local migration. The current local files, sorted in execution order, are:

1. `20261115163846_queueease_initial_schema_20261115154936.sql`
2. `20261115174955_queueease_phase_b_user_operations_20261116013759.sql`
3. `20261116011513_queueease_admin_operations_20261116085254.sql`
4. `20261203051316_queueease_patient_booking_calendar_20261202120000.sql`
5. `20261203051332_queueease_checkin_manila_time_20261202130000.sql`
6. `20261203051422_queueease_department_checkin_workflows_20261203100000.sql`
7. `20261203051451_queueease_portal_read_operations_20261203110000.sql`
8. `20261203051541_queueease_patient_live_queue_20261203120000.sql`
9. `20261203051603_queueease_training_catalog_descriptions_20261203130000.sql`
10. `20261203051628_queueease_admin_queue_snapshot_activity_20261203140000.sql`
11. `20261203051652_queueease_snapshot_scope_corrections_20261203150000.sql`
12. `20261203051717_queueease_staff_account_management_20261203160000.sql`
13. `20261203051757_queueease_patient_appointment_history_20261203170000.sql`
14. `20261203154136_queueease_revoke_legacy_staff_role_rpc.sql`
15. `20261203180000_queueease_admin_staff_invitation_workflow.sql` (local equivalent of production version `20261204051736`; do not replay as pending)
16. `20261204060410_queueease_admin_hospital_queue_snapshot.sql` (production records this version as applied)
17. `20261204100000_queueease_admin_staff_inventory_filter_forward.sql` (separate local forward correction; production status not asserted)
18. `20261205153242_queueease_walkin_priority_request_idempotency.sql` (walk-in requested-priority and idempotency contract; pending production application)

The walk-in idempotency migration was validated against the separate `queueease-test` project under migration version `20261205153242`. It is pending production application and has not been applied to production by this branch update. Do not use `db push` or apply it without the separate production review and approval.

Production records remote-only applied version `20261203051949_queueease_admin_snapshot_staff_role_filter`; its original local SQL source was not recovered. Do not fabricate it or alter its migration registry entry. Production also records the staff invitation workflow as version `20261204051736`, while this local branch contains the equivalent migration under version `20261203180000`. Do not treat the local filename as another pending production migration or replay it without an explicitly approved history reconciliation. The local `20261204100000_queueease_admin_staff_inventory_filter_forward.sql` is a separate forward correction; its production application status is not asserted here. The production hospital-wide queue snapshot is recorded as `20261204060410`. The latest read-only production check on 2026-12-06 observed `queueease_checkin_enabled=true` and a blank `queueease_priority_proof_policy`. The check-in value is an observed live setting and is not changed by migration `20261205153242`; this branch update did not change it. Production has `admin-invite-staff` deployed and ACTIVE at version 2 with JWT verification enabled; `login-with-mobile` is not deployed. Auth SMTP/template settings and actual invitation delivery remain unverified. These facts do not constitute a complete live/local migration-list reconciliation. Do not use migration repair, placeholder files, `--include-all`, or blanket `db push` to bypass discrepancies.

The local patient-terminology SQL is preserved outside the CLI migration directory at `supabase/drafts/20261116083223_queueease_patient_terminology_history_gap_review_only.sql`. Its version is absent from remote history. It changes only `public.get_available_slots(date)`. The local Phase B version says “student”; the terminology draft changes that to “patient” and changes the past-date message to mention the QueueEase timezone. The later booking-calendar migration replaces the same function, retains the patient wording, but uses a different past-date message and adds published-period/capacity behavior. Replaying the terminology file after that later migration would regress the function, so do not put it back into `supabase/migrations/` or apply it as-is. The exact current hosted `get_available_slots(date)` definition still needs read-only comparison before this history discrepancy can be closed. Other files under `supabase/drafts/` are an alternative historical migration design; **do not combine them with this chain**.

The local hotfix uses the verified remote version/name `20261203154136_queueease_revoke_legacy_staff_role_rpc`. It retains the function and user rows while revoking EXECUTE from PUBLIC/anon/authenticated/service_role. Version/name correspondence does not prove its SQL body matches the applied remote artifact. Staff deactivation remains in `admin_set_staff_account_active`; the frontend does not call the legacy role RPC.

The locally corresponding portal and admin snapshot files (remote versions `20261203051451` and `20261203051628`) create/refine the no-argument `admin_portal_snapshot()` used by the UI. Local snapshot-scope file `20261203051652` corresponds to original local source `20261203150000`; it scopes staff appointment snapshots to confirmed appointments and adds a multi-department projection to legacy `public_queue_snapshot()` while preserving its old fields. The separately named local forward correction at item 16 aligns fresh local installs with the verified active-staff-only inventory behavior without claiming to recover the remote-only migration.

Remote version `20261203051717` (local source suffix `20261203160000`) adds an administrator-only account inventory and staff account activation RPC. It preserves assignment rows when a staff role is removed or an account is deactivated; deactivation suspends assignments, and reactivation does not restore department access. It creates no departments, services, staff identities, or hospital policy data. Its preflight requires the exact local account, assignment, activity, and authorization helpers.

Remote version `20261203051757` (local source suffix `20261203170000`) adds `patient_appointment_history()`, an authenticated, no-argument history projection that derives ownership from `auth.uid()` and follows only the existing appointment-to-schedule-to-service/department relationships. Historical rows without those links remain unassigned in the result; this migration does not backfill them. Queue number/status are included only for a queue row linked to the patient's own appointment.

The `admin-invite-staff` Edge Function accepts only a staged invitation UUID. The authenticated administrator stages name, normalized email, contact, department, and explicit department permissions before Auth is called. The function validates the JWT and active administrator, then sends the Auth invitation with the service key held only in Edge Function secrets. Service-role-only RPCs associate the newly invited Auth identity with the staged request and atomically set its staff role and department assignment. The helper checks the invitation ledger after an Auth timeout/unexpected response and after activation errors; it does not claim success or safe retry unless the current ledger state is verified. Failed activation remains retryable as an invitation; an email conflict does not change an existing account. The former `admin_set_staff_role` RPC is revoked from API roles and fails closed. Configure the Auth Site URL and invitation email template before deployment.

The department migration defines the structure but does not populate a real hospital catalog. Fixture departments/services in `supabase/tests/` are isolated test data. Any training catalog must remain labeled as training data and must not be treated as approved hospital configuration.

### Staff account migration review and verification

`20261203051717_queueease_staff_account_management_20261203160000.sql` and `20261203180000_queueease_admin_staff_invitation_workflow.sql` are additive with respect to patient, appointment, queue, and assignment records. The latter adds a staged invitation ledger, closes the patient-to-staff promotion RPC, and replaces assignment upsert logic with an audited before/after record. Auth invitation identities are inserted as inactive `user` profiles. Staff role activation and the department assignment occur only after trusted Auth values show both confirmed email and a non-empty password; the trigger performs those database changes atomically. A failed activation rolls back that Auth update and remains retryable. A token lease serializes send attempts; row locking orders the send claim against cancellation, and a failed Auth request releases only its own claim. Deactivation suspends assignments without deleting them; reactivation does not automatically restore assignments. The migration also changes the existing `staff_department_assignments.user_id` FK from `ON DELETE CASCADE` to `ON DELETE RESTRICT` and makes invitation identity history restrictive. Do not roll back by deleting invitation or activity history or by restoring dangerous cascade behavior.

The isolated SQL suite checks RPC signatures/grants, rejection of patient role promotion, inactive pending identities, email-only non-activation, confirmed-email-plus-password activation, department permission assignment, idempotent retry, cancellation state, deactivation, restricted hard deletion, preserved invitation/assignment history, and audit rows. Edge send/cancel and recovery behavior has mocked tests only. Do not send a real invitation or claim email delivery works without the separate live email configuration and approved test identity.

Read-only hosted verification queries for this migration:

```sql
select p.proname, pg_catalog.pg_get_function_identity_arguments(p.oid) as arguments,
       r.rolname as owner, p.prosecdef as security_definer, p.proconfig, p.proacl
from pg_catalog.pg_proc p
join pg_catalog.pg_namespace n on n.oid=p.pronamespace
join pg_catalog.pg_roles r on r.oid=p.proowner
where n.nspname='public'
  and p.proname in ('admin_staff_accounts','admin_set_staff_account_active','admin_set_staff_role',
    'admin_stage_staff_invitation','admin_staff_invitation_details','admin_cancel_staff_invitation',
    'admin_claim_staff_invitation','admin_release_staff_invitation_claim',
    'admin_process_staff_invitation','admin_assign_department_staff')
order by p.proname;

select status, count(*) as staff_invitation_requests
from public.staff_invitation_requests group by status order by status;

select conname, pg_catalog.pg_get_constraintdef(oid) as definition
from pg_catalog.pg_constraint
where conrelid='public.staff_invitation_requests'::regclass and contype='f'
order by conname;

select has_function_privilege('authenticated','public.admin_set_staff_role(uuid,boolean)','EXECUTE') as authenticated_can_promote,
       has_function_privilege('service_role','public.admin_process_staff_invitation(uuid,uuid,uuid)','EXECUTE') as edge_can_activate;

select role, is_active, count(*) as accounts
from public.users where role in ('user','staff') group by role,is_active order by role,is_active;

select is_active, count(*) as assignments
from public.staff_department_assignments group by is_active order by is_active;

select count(*) as general_rows,
       count(*) filter (where department_id is null and service_id is null) as unassigned_general_rows,
       count(distinct id) as distinct_ids,
       count(distinct (service_date,service_name,queue_number_int)) as distinct_numbers
from public.queue_records where service_name='General';

select count(*) as appointments,
       count(distinct id) as distinct_appointment_ids,
       count(*) filter (where status='Pending') as pending,
       count(*) filter (where status='Confirmed') as confirmed
from public.appointments;
```

Compare these results with the saved pre-migration baseline. Do not expect a fixed account or assignment count on a live hospital project. The General queue query should show that existing legacy rows remain unassigned; compare their IDs and queue numbers against the baseline, not only aggregate counts.

Run local SQL validation after starting Docker Desktop's Linux engine:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\supabase\tests\run_local_workflow_tests.ps1
```

Before any hosted mutation, complete the read-only history/catalog baseline below, compare every migration precondition and data-preservation check, and obtain explicit deployment approval. For a read-only history review, use an authorized migration-list inspection and compare every version/name with the local directory. Do not run `supabase db push` or its dry-run option while the missing historical source and invitation version mismatch remain unreconciled.

These notes are not authorization to mutate production. The supplied production facts include applied versions `20261203051949`, `20261204051736`, and `20261204060410`; no SQL was applied as part of this documentation review.

These procedures are for the local initial schema file `supabase/migrations/20261115163846_queueease_initial_schema_20261115154936.sql` (remote version `20261115163846`). Do not run them until the migration has been approved and applied. Use the Supabase Dashboard SQL Editor as the project owner; never put a database owner credential or Supabase `service_role` key in the frontend.

## Provision the first administrator once

1. Create a normal QueueEase Auth account through the approved signup flow. Confirm its email, full name, and mobile number are correct.
2. In **Authentication → Users**, copy the account's exact UUID. Confirm it is the intended person and that it is not banned. Do not use an email-only lookup or a UUID supplied by a browser request.
3. Replace `00000000-0000-0000-0000-000000000000` below with that exact UUID, then execute the complete block once in SQL Editor. It refuses to proceed if the Auth identity is absent, anonymous, banned, missing its QueueEase profile, inactive, or if any active administrator already exists. Its transaction-scoped advisory lock prevents two simultaneous initial provisioning attempts.

```sql
begin;
select pg_advisory_xact_lock(hashtextextended('queueease:first-admin-provisioning', 0));
do $provision_first_admin$
declare
  target_id constant uuid := '00000000-0000-0000-0000-000000000000'; -- replace
  auth_row auth.users%rowtype;
  profile public.users%rowtype;
begin
  select * into auth_row from auth.users where id = target_id for update;
  if not found or auth_row.is_anonymous or auth_row.email is null
     or auth_row.email_confirmed_at is null
     or (auth_row.banned_until is not null and auth_row.banned_until > now()) then
    raise exception 'The specified Auth UUID must identify an existing, email-confirmed, non-anonymous, non-banned account.';
  end if;

  select * into profile from public.users where id = target_id for update;
  if not found or not profile.is_active or profile.role <> 'user' then
    raise exception 'The specified account must have an active normal QueueEase profile.';
  end if;
  if exists (
    select 1 from public.users u
    join public.administrators a on a.id = u.id
    where u.role = 'admin' and u.is_active and a.is_active
  ) then
    raise exception 'An active administrator already exists; use the authenticated admin management RPC for later admins.';
  end if;

  update public.users set role = 'admin' where id = target_id;
  insert into public.administrators (id, is_active) values (target_id, true);
end;
$provision_first_admin$;
commit;
```

4. Verify in SQL Editor by checking that the exact UUID appears once in both tables, with `users.role = 'admin'`, and both `is_active` values true. Then sign in as that account and verify an admin-only read or admin RPC succeeds. Verify a normal account cannot execute an admin operation. Never expose a public signup option, profile update, or frontend RPC that assigns a role. After setup, only the migration's authenticated `admin_set_administrator` RPC can manage subsequent admins; it checks the caller's active administrator status and disallows self-promotion.

## Deactivation, Auth bans, and reactivation

`admin_set_user_active(user_uuid, false)` changes **QueueEase database application access only**. It sets `public.users.is_active` false. The active-user RLS helper and user RPCs then deny private QueueEase reads and writes. It does **not** ban the Supabase Auth identity, prevent future Auth login, revoke refresh tokens, or invalidate an already issued JWT. Therefore database denial is not equivalent to Supabase Auth account banning/session revocation.

For a security incident or a requested full disable, an authorized administrator should:

1. Call the authenticated `admin_set_user_active` RPC with the target UUID and `false`; verify the profile is inactive and private QueueEase access is denied.
2. Separately use the Supabase Dashboard's Auth user controls, or a trusted server-side Admin API using a secret held only on that server, to ban the Auth identity and revoke its refresh sessions. Do not expose the `service_role` key or Auth admin credentials to the browser. Existing access JWTs may remain cryptographically valid until expiry, but the database `is_active` checks continue to deny QueueEase operations.
3. Record the reason and time in the approved operational/audit process.

To reactivate, first investigate and authorize the request. Use `admin_set_user_active(user_uuid, true)` to restore QueueEase database access, then separately remove the Auth ban through the Dashboard or trusted server-side Admin API. Revoke old sessions as policy requires and have the user sign in again. Confirm both the Auth status and QueueEase profile state; one does not automatically change the other.

The SQL migration does not perform Auth bans, token revocation, or session management. Those are separate Auth administration operations and must never be delegated to a frontend RPC.

## Selected QueueEase service migration sequence (review only)

The files below are local drafts, not evidence of changes in the hosted project. First compare Supabase's migration history and live schema with the tracked files. Do not apply a draft until its exact preflight, grants, row counts, constraints, function owners, and dependent callers have been reviewed for that project. Do not execute multiple drafts together as one paste.

The supplied remote history records these baseline files under the indicated version/name pairs:

1. `20261115163846_queueease_initial_schema_20261115154936.sql`
2. `20261115174955_queueease_phase_b_user_operations_20261116013759.sql`
3. `20261116011513_queueease_admin_operations_20261116085254.sql`

The terminology history-gap SQL is kept only in `supabase/drafts/`; it is not part of this ordered chain because it would replace the later booking-calendar function if run after that applied migration.

The selected draft sequence and dependencies are:

1. `phase_0_6_2_safe_approval_manila_timezone.sql` — uses baseline approval and Manila helper signatures.
2. `phase_0_6_service_catalog_structure.sql` — nullable service associations, service tables, indexes, and counters; its exact constraint preflights must pass.
3. `phase_0_6_3_capacity_consistency_queue_locking.sql` — requires 0.6.2 semantics and the 0.6 service columns; verify its required callers and lock/data preflights.
4. `phase_0_7_service_catalog_admin_rpcs.sql` — depends on the 0.6 catalog tables and helpers.
5. `phase_0_8_service_schedules_booking_periods.sql` — depends on service structure, Manila date, safe approval, and capacity locking.
6. `phase_0_9_walkins_checkin_queue.sql` — depends on 0.6, 0.6.2, 0.6.3, and 0.8; it relaxes the appointment email constraint for accountless walk-ins.
7. `phase_1_0_admin_reports_activity_hospital_information.sql` — depends on the service queue, priority snapshot, check-in policy, activity, and service tables.
8. `phase_1_1_predeployment_safety_corrections.sql` — applies the additional schedule privacy, legacy RPC isolation, same-day walk-in, and multi-service queue snapshot corrections; requires the complete preceding selected sequence.

The following drafts are explicitly excluded from that path and must not be applied alongside it:

- `phase_0_4_5_additive_schema.sql` assigns legacy schedules to General, sets service IDs non-null, and adds a different patient registry/priority-rank/queue-trigger model. The selected design preserves historical unassigned schedules and uses check-in priority snapshots.
- `phase_0_5_4_service_catalog.sql` creates overlapping service tables, columns, counters, indexes, and policies with different schema details from Phase 0.6.
- `phase_b_user_operations.sql` duplicates RPCs already in the tracked Phase B migration.

No migration order here is authorization to apply SQL. The hosted project must be checked independently, because local migration files and drafts do not show its applied state.

## Prior migration reconciliation notes (not a current remote snapshot)

The history facts near the top of this document supersede older version expectations below. The older schema examples and checklist are retained as historical guidance only, not as fresh evidence. A read-only migration-history and schema capture is still required before any production change. Do not infer a version as applied from a local file or assume that a later version proves an earlier one ran.

### 1. Establish actual migration state

Run this read-only query in the authorized target project and retain the output with the change record:

```sql
select version, name
from supabase_migrations.schema_migrations
order by version;
```

The supplied remote facts establish that `20261116083223` is absent. The terminology file has been moved out of the migration directory because applying it after the already-applied booking-calendar version would replace `get_available_slots(date)` with an older implementation. Compare the live function's body, result signature, owner, SECURITY DEFINER setting, search_path, and effective grants against the final local booking-calendar definition. Retain the missing version as a history discrepancy; do not mark it applied with migration repair. Obtain the original SQL for remote-only `20261203051949` from an authoritative deployment artifact; no replacement SQL is provided here.

### 2. Read-only baseline and security checks

Run catalog queries before deployment; do not use RPC calls for preflight. At minimum, capture:

```sql
select table_name, column_name, data_type, udt_name, is_nullable, column_default
from information_schema.columns
where table_schema = 'public'
  and table_name in ('users','administrators','schedules','appointments',
    'queue_records','activity_logs','notifications','system_settings')
order by table_name, ordinal_position;

select c.relname as table_name, c.relrowsecurity as rls_enabled,
       c.relforcerowsecurity as rls_forced
from pg_catalog.pg_class c
join pg_catalog.pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public'
  and c.relname in ('schedules','appointments','queue_records');

select p.proname, pg_catalog.pg_get_function_identity_arguments(p.oid) as arguments,
       pg_catalog.pg_get_function_result(p.oid) as result,
       r.rolname as owner, p.prosecdef as security_definer,
       p.proconfig as function_settings, p.proacl
from pg_catalog.pg_proc p
join pg_catalog.pg_namespace n on n.oid = p.pronamespace
join pg_catalog.pg_roles r on r.oid = p.proowner
where n.nspname = 'public'
  and (p.prosecdef or p.proname in ('rls_auto_enable','admin_decide_appointment',
    'admin_upsert_schedule','admin_register_walk_in','check_in_appointment'))
order by p.proname, arguments;

select count(*) as general_queue_rows,
       count(distinct id) as distinct_ids,
       count(distinct (service_date, service_name, queue_number_int)) as distinct_legacy_numbers
from public.queue_records where service_name = 'General';

select count(*) as appointment_rows,
       count(*) filter (where email is null) as null_email_rows,
       count(*) filter (where appointment_reference is not null) as referenced_rows
from public.appointments;

select service_id, service_date, count(*) as serving_rows
from public.queue_records where status = 'Serving'
group by service_id, service_date having count(*) > 1;
```

Also inspect `pg_constraint`, `pg_indexes`, `pg_policy`, `information_schema.role_table_grants`, sequence ownership/ACLs, event-trigger definitions, appointment-reference duplicates, and schedule date/time duplicates. Avoid selecting patient names, contacts, notes, or email addresses. The reported baseline expectations are exactly seven General queue rows and `appointments.email` NOT NULL; any mismatch blocks deployment. Save the seven General `id`, `queue_number`, `queue_number_int`, and `service_date` values in the authorized change record so they can be compared after each DDL migration.

### 3. Ordered deployment, prerequisites, and expected effects

Apply one migration at a time through the authorized migration process. After each, verify the migration-history row, expected object definitions/grants, and preservation checks before continuing.

1. **Baseline already present:** do not rerun the initial schema, Phase B, or admin operations migration when history says applied. If any are absent, treat this as a separate baseline reconciliation; do not replay an initial schema into populated tables.
2. **Patient terminology history gap (`20261116083223`; review-only file in `supabase/drafts/`):** do not apply this old function replacement. Compare the remote function with the final local booking-calendar definition and retain the missing history version as a discrepancy. Do not mark it applied with migration repair.
3. **Phase 0.6.2:** require `admin_decide_appointment(bigint,text) RETURNS jsonb`, the expected private helper signatures, and a postgres-owned approval function. It replaces Manila date and approval behavior, reserves existing Pending capacity, and never inserts queue rows. No rows are changed.
4. **Phase 0.6:** require the expected global unique constraints, exact column types/nullability, no dependent foreign keys, and exactly the seven reported General queue rows. Check for service/date/slot and service/date/queue-number collisions before replacing global uniqueness. Adds nullable service associations/catalog/counters and partial unique indexes; does not assign service IDs, alter appointment IDs, or change queue numbers.
5. **Phase 0.6.3:** require Phase 0.6 objects and the 0.6.2 function semantics. Review all replacement function owners, effective grants, lock protocol, duplicate-serving preflight, and existing status values. It also restricts the date/time-only legacy schedule RPC to `service_id IS NULL` before Phase 0.8 can create service schedules. Replaces RPC bodies/ACLs; does not reassign historical queues or create approval queues.
6. **Phase 0.7:** require Phase 0.6 catalog/RLS and helpers. Adds authenticated admin service RPCs; inserts no service data and changes no appointment/queue rows.
7. **Phase 0.8:** require service tables, Manila helper, and capacity locking. Check uniqueness, schedule FK dependencies, and existing schedule rows before applying. Adds nullable time fields, booking periods, reference sequence/columns, and RPCs. Historical times and appointment references remain NULL; no references are backfilled.
8. **Phase 0.9:** require 0.8 reference/service columns and the existing `appointments.email NOT NULL` definition. Its preflight verifies that definition and absence of existing NULL values before permitting NULL for new accountless walk-ins. No placeholder emails or historical email updates. Check queue status values, appointment uniqueness, priority constraint compatibility, and duplicate service/day Serving rows. Existing seven General rows remain unassigned; only successful check-in inserts service queue rows.
9. **Phase 1.0:** require activity/service/check-in schema. Inspect any existing public-information/announcement tables and column types before `IF NOT EXISTS`/`ALTER`; check announcement title lengths and history-trigger dependencies. Creates history/settings/report structures and RPCs; it does not update appointments or queues. A blank unpublished profile seed is not approved hospital content.
10. **Phase 1.1:** require every prior selected object and exact RPC signatures. Review all schedule RLS policies and grants, `rls_auto_enable()` owner/return type/event-trigger dependency, and all SECURITY DEFINER ACLs. It restricts schedule reads to the safe calendar RPC for patients, reasserts legacy RPC isolation, enforces same-day Manila walk-in registration, returns every active service queue, and removes client execution from `rls_auto_enable` without dropping its event trigger. Patient schedule UI already uses the filtered calendar RPC; the admin UI's direct schedule reads remain covered by the authenticated admin-only RLS policy. It changes definitions/ACLs only, not records.

After each migration, compare appointment row count/IDs/statuses/references and all seven General queue IDs/numbers against the saved baseline. Do not expect historical appointments to acquire references or historical queues/schedules to acquire service assignments or inferred times.

### 4. Recovery and rollback limits

All drafts use transactions, so a failed migration should roll back its own incomplete transaction. Stop after any error and inspect migration history and catalog state before retrying. Do not blindly rerun a partially recorded migration.

- Function-only corrections can be reversed only by restoring the exact prior function body, owner, `search_path`, and ACL after callers are coordinated. Restoring unsafe approval/permissions is not recommended.
- Phase 0.6 uniqueness changes cannot be reversed to global uniqueness after different services have legitimately reused dates/queue numbers; check for conflicts before considering rollback.
- Phase 0.8 data/sequence additions should be retained. Dropping them can lose newly created references and booking-period history.
- Phase 0.9 `email DROP NOT NULL` cannot be reversed while accountless appointments have NULL email. Do not add placeholder email values to enable rollback.
- Phase 1.0 history is append-only recovery material. Do not remove it or overwrite current hospital information to reverse a change.
- Phase 1.1 access changes should be restored only from a reviewed ACL/policy snapshot. Reopening direct schedule reads or client execution on `rls_auto_enable` is not an acceptable rollback.

### 5. Remaining deployment blockers

- The original source for production-only `20261203051949` remains unrecovered; do not recreate it.
- The production invitation migration version `20261204051736` differs from the local equivalent version `20261203180000`. Establish an approved history reconciliation before any CLI migration operation.
- The full current hosted migration list has not been reconciled against all local files in this document.
- Production object presence does not verify current booking availability, booking success, invitation email delivery, or full browser workflows.
- The local SQL suite is isolated testing evidence, not production parity evidence.

Run the selected migrations in a controlled maintenance window. Keep booking, walk-in registration, and queue mutations paused until Phase 1.1 and the post-migration checks have completed; intermediate drafts intentionally establish prerequisites in stages and are not a substitute for the final access rules.
