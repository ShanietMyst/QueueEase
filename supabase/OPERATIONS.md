# QueueEase Supabase operations

These procedures are for the reviewed migration in `supabase/migrations/20261115154936_queueease_initial_schema.sql`. Do not run them until that migration has been approved and applied. Use the Supabase Dashboard SQL Editor as the project owner; never put a database owner credential or Supabase `service_role` key in the frontend.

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

If not already applied, the tracked baseline migrations are ordered by their timestamps:

1. `20261115154936_queueease_initial_schema.sql`
2. `20261116013759_queueease_phase_b_user_operations.sql`
3. `20261116083223_queueease_patient_terminology.sql`
4. `20261116085254_queueease_admin_operations.sql`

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

## Final reconciliation runbook (unapplied)

The hosted preflight findings supplied for this reconciliation are treated as constraints, not as an independently re-queried catalog snapshot. They report three applied tracked migrations, a missing patient-terminology migration, seven historical General queue rows, and `appointments.email NOT NULL`. The exact three applied version IDs and the detailed catalog output were not included here. **Deployment is blocked until the read-only checks below confirm them.** Never infer an applied version from a local file or assume that a later version proves an earlier one ran.

### 1. Establish actual migration state

Run this read-only query in the authorized target project and retain the output with the change record:

```sql
select version, name
from supabase_migrations.schema_migrations
order by version;
```

Expected tracked versions are `20261115154936`, `20261116013759`, `20261116083223`, and `20261116085254`. If the reported state is initial schema + Phase B + admin operations, with `20261116083223` absent, first inspect that exact migration's `get_available_slots(date)` signature, return columns, owner, `SECURITY DEFINER`, `search_path`, and effective grants. If they match its preconditions, apply/record that missing migration through the project's approved migration process before the new drafts. Do not mark it applied without running it. If any version set differs, stop and reconcile the history before continuing.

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
2. **`20261116083223_queueease_patient_terminology.sql` if confirmed missing:** prerequisite is the exact baseline `get_available_slots(date)` function. It only replaces that function's patient-facing error text and reasserts authenticated-only execution. It changes no rows. Do not use migration-history repair to skip it.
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

- Confirm the exact three applied migration version IDs and whether the missing terminology migration can be applied out of timestamp order by the project's approved migration process.
- Obtain the full read-only catalog output for schema, policies, grants, function owners/configuration, event triggers, sequences, constraints, and data checks. The previous local-only session did not connect to Supabase.
- Confirm the hosted `public.rls_auto_enable()` signature/owner/return type/event-trigger binding matches Phase 1.1's fail-closed preflight.
- Confirm every phase's preflight against the live database and record post-migration preservation checks. Until then this sequence is **not deployment-ready**.

Run the selected migrations in a controlled maintenance window. Keep booking, walk-in registration, and queue mutations paused until Phase 1.1 and the post-migration checks have completed; intermediate drafts intentionally establish prerequisites in stages and are not a substitute for the final access rules.
