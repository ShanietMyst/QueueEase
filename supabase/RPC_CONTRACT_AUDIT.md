# QueueEase RPC contract and hosted mismatch report

**Review date:** 2026-12-03 (Asia/Taipei)
**Scope:** RPCs called by `src/demo/LiveApp.jsx` through `src/lib/integration/supabaseAdapters.js`, plus the `admin-invite-staff` Edge Function. `src/App.jsx` is a legacy/inactive app and is not mounted by `src/main.jsx`.

## Findings

The two reported calls are issued as no-argument RPCs, and the local canonical migrations define those exact identities:

| Frontend call | Local definition | Local result | Intended authorization |
|---|---|---|---|
| `admin_portal_snapshot()` | `20261203110000`, refined by `20261203130000` and `20261203140000`; staff filter aligned by forward migration `20261204100000` | `jsonb` object with `departments`, `services`, `schedules`, `booking_periods`, `staff`, `assignments`, `appointments`, and `queues` arrays; `staff` includes only active `role='staff'` profiles | Existing authenticated-only EXECUTE ACL is preserved; function rejects non-active admins via `private.is_queueease_admin()` |
| `public_department_queue_snapshot()` | `20261203100000`, refined in `20261203140000` | `jsonb` array of active departments; each element has department id/name, current queue number, waiting queue-number array, and active-service queue projections | `anon` and `authenticated` EXECUTE; queue number/department/service labels only |
| `staff_portal_snapshot()` | `20261203110000`, scope corrected in `20261203150000` | `jsonb` object with `assignments`, `departments`, `services`, `appointments`, `queues` arrays | `authenticated` EXECUTE; function checks active staff and filters every department-bound projection through active assignments |
| `patient_live_queue_snapshot()` | `20261203120000` | `jsonb` array of the caller's queue projection (queue id/number, department/service labels, status, serving number, people ahead, timestamp) | `authenticated` EXECUTE; caller derives from `auth.uid()`; no patient name |

This local source comparison does **not** establish that these definitions exist in the hosted project. A read-only PostgREST OpenAPI request with the configured public client key returned HTTP 401; the sandboxed request could not connect. No database-owner connection, service-role key, or authenticated SQL session is available here. Hosted `supabase_migrations.schema_migrations`, `pg_proc`, dependent columns/tables, ACLs, and PostgREST cache therefore remain unverified. The errors are consistent with the hosted schema lacking the corresponding migration or the function not being visible in the cache; the available evidence cannot distinguish these causes. Do not run a “repair” `CREATE FUNCTION` against production based only on the UI error.

## Active frontend RPC inventory

All PostgREST calls below go through a single adapter helper. An empty argument map calls `client.rpc(name)`; named arguments are sent using the exact `p_...` names listed here.

| Operation | Exact PostgreSQL identity | Expected local result / contract | Local migration | Caller and intended authorization |
|---|---|---|---|---|
| `availability.loadAvailability` | `get_booking_calendar(bigint,bigint,date)` | rows: `schedule_id, service_date, time_slot, capacity, booked, remaining, is_available, is_published, period_published, is_open` | `20261203100000` | Public catalog availability; `anon`, `authenticated`; published/open state and live capacity only |
| `availability.bookAppointment` | `book_department_appointment(bigint,bigint,bigint,text,text)` | JSON booking result/created appointment id | `20261203100000` | `authenticated`; active patient, department/service/schedule relationship and capacity checked transactionally; booking does not create queue row |
| `catalog.loadBookingCatalog` | `get_patient_booking_catalog()` | JSON object with active `departments` and bookable `services` (including ids, names, description and department relationship) | `20261203100000`, descriptions refined `20261203130000` | `anon`, `authenticated`; public catalog only |
| `patient.cancelAppointment` | `cancel_appointment(bigint)` | JSON status/result | `20261115154936` | `authenticated`; own appointment/status/cancellation rule enforced in function |
| `patient.appointments` | `patient_appointment_history()` | JSON array of own appointment projection, linked department/service where relationships exist, optional own queue number/status | `20261203170000` | `authenticated`; owner derived from `auth.uid()` |
| `patient.liveQueues` | `patient_live_queue_snapshot()` | JSON array described above | `20261203120000` | `authenticated`; caller-owned queue only |
| `administrator.portalSnapshot` | `admin_portal_snapshot()` | JSON object described above; active staff only in `staff` | `20261203110000`, `20261203130000`, `20261203140000`, forward filter `20261204100000` | `authenticated`; active administrator checked by function |
| `administrator.decideAppointment` | `admin_decide_appointment(bigint,text)` | JSON result/status | `20261202130000` (replaces initial implementation) | `authenticated`; active administrator; valid decision/status |
| `administrator.setCheckinEnabled` | `admin_set_checkin_enabled(boolean)` | JSON/settings result | `20261203140000` | `authenticated`; active administrator |
| `administrator.verifyPatientPriority` | `admin_verify_patient_priority(uuid,bigint,text)` | JSON result | `20261203150000` | `authenticated`; active administrator; target/department and allowed priority checked |
| `administrator.setPriorityProofPolicy` | `admin_set_priority_proof_policy(text)` | JSON/settings result | `20261203140000` | `authenticated`; active administrator |
| `administrator.publishAnnouncement` | `admin_publish_announcement(text,text)` | JSON result | `20261115154936` | `authenticated`; active administrator |
| `administrator.upsertDepartment` | `admin_upsert_department_details(bigint,text,text,text,boolean,text)` | JSON department result | `20261203130000` | `authenticated`; active administrator |
| `administrator.upsertService` | `admin_upsert_service_details(bigint,bigint,text,text,boolean,boolean,text)` | JSON service result | `20261203130000` | `authenticated`; active administrator; service linked to department |
| `administrator.saveSchedule` | `admin_upsert_department_schedule(bigint,bigint,bigint,date,text,integer,boolean)` | JSON schedule result | `20261203100000` | `authenticated`; active administrator; department/service pair checked |
| `administrator.publishSchedule` | `admin_set_schedule_published(bigint,boolean)` | JSON result | `20261202120000` | `authenticated`; active administrator |
| `administrator.setBookingPeriod` | `admin_set_booking_period(date,boolean,boolean)` | JSON result | `20261202120000` | `authenticated`; active administrator; month period |
| `administrator.setStaffRole` | `admin_set_staff_role(uuid,boolean)` | Retained identity that rejects all role changes; no API role has EXECUTE | `20261203180000` | Not called by the frontend; staff creation is invitation-only and staff exit uses account deactivation |
| `administrator.setStaffAccountActive` | `admin_set_staff_account_active(uuid,boolean)` | JSON result | `20261203160000` | `authenticated`; active administrator; deactivation suspends assignments |
| `administrator.staffAccounts` | `admin_staff_accounts()` | JSON array of staff profiles and pending/invited staff requests; patient accounts excluded | `20261203180000` | `authenticated`; active administrator |
| `administrator.stageStaffInvitation` | `admin_stage_staff_invitation(text,text,text,bigint,boolean,boolean,boolean)` | UUID invitation request id | `20261203180000` | `authenticated`; active administrator; rejects existing account emails and inactive departments |
| `administrator.staffInvitationDetails` | `admin_staff_invitation_details(uuid)` | Admin-only JSON invitation details/status | `20261203180000` | `authenticated`; active administrator; called by the verified Edge Function caller |
| `administrator.cancelStaffInvitation` | `admin_cancel_staff_invitation(uuid)` | void | `20261203180000` | `authenticated`; active administrator; only unsent pending requests may be cancelled |
| `administrator.assignStaff` | `admin_assign_department_staff(uuid,bigint,boolean,boolean,boolean,boolean)` | void | `20261203100000`, audited replacement `20261203180000` | `authenticated`; active administrator; staff role and department validated; before/after permissions logged |
| `Edge Function admin-invite-staff` | `admin_staff_invitation_details(uuid)`, `admin_claim_staff_invitation(uuid,uuid)`, `admin_release_staff_invitation_claim(uuid,uuid,uuid)`, `admin_process_staff_invitation(uuid,uuid,uuid)` | Admin-only staged request/ledger lookup; claim JSON, release bool, acceptance status JSON | `20261203180000` | Detail lookup uses caller JWT and authenticated admin grant; claim/release/process are `service_role` only; Edge Function validates JWT and active administrator; row lock serializes send/cancel |
| Auth profile/acceptance triggers | `handle_queueease_auth_user_created()`, `handle_queueease_staff_invitation_acceptance()` | Auth trigger rows | `20261203180000` | Trigger-only; unaccepted invited profiles are inactive role `user`; activation requires trusted `email_confirmed_at` and non-empty `encrypted_password` |
| `staff.portalSnapshot` | `staff_portal_snapshot()` | JSON object described above | `20261203110000`, scope fix `20261203150000` | `authenticated`; active staff plus assigned departments only |
| `staff.checkInAppointment` | `staff_check_in_appointment(bigint)` | JSON queue/check-in result | `20261203100000` | `authenticated`; active staff with assignment/check-in permission for appointment department; duplicate protected |
| `staff.callNext` | `staff_advance_department_queue(bigint)` | JSON serving queue result | `20261203100000` | `authenticated`; active staff with queue permission in supplied assigned department |
| `staff.updateQueueStatus` | `staff_set_department_queue_status(bigint,text)` | JSON status result | `20261203100000` | `authenticated`; active staff authorized for queue department |
| `staff.registerWalkin` | `staff_register_walkin(bigint,text,text,text,text,uuid)` | JSON walk-in/queue result | `20261205090000` | `authenticated`; active staff authorized for service department; requested category remains separate from Regular queue priority until policy-backed verification; request UUID provides caller/payload-scoped idempotent replay |
| `publicDisplay.snapshot` | `public_department_queue_snapshot()` | JSON array of public queue projection | `20261203100000`, privacy/output refinement `20261203140000` | `anon`, `authenticated`; no patient identity or appointment detail |

Other active adapter table operations use `users`, `appointments`, `queue_records`, `notifications`, `system_settings`, and `activity_logs`; they are not PostgREST RPCs. Their behavior also depends on hosted columns and RLS. `admin-invite-staff` is an Edge Function, not an RPC: it requires a valid JWT (`verify_jwt=true`), confirms the active administrator, reads an admin-staged request, and uses the service key only to send the invite and call service-only provisioning RPCs. It must be deployed separately; this local work does not deploy it.

## Reconciled local migration dependency order

The filename version prefixes below now match the supplied remote versions where the remote history name identifies the corresponding local SQL source. The original authoring timestamps are retained in each filename suffix. This is a local reconciliation, not a claim that local SQL bytes were independently compared with production.

1. `20261115163846_queueease_initial_schema_20261115154936.sql` — base tables, RLS, initial patient/admin routines.
2. `20261115174955_queueease_phase_b_user_operations_20261116013759.sql` — user profile/slot operations.
3. `20261116011513_queueease_admin_operations_20261116085254.sql` — admin reads/settings.
4. `20261203051316_queueease_patient_booking_calendar_20261202120000.sql` — booking periods and published schedules.
5. `20261203051332_queueease_checkin_manila_time_20261202130000.sql` — timezone-aware appointment decision/check-in behavior.
6. `20261203051422_queueease_department_checkin_workflows_20261203100000.sql` — department/service/schedule relationships and staff queue operations.
7. `20261203051451_queueease_portal_read_operations_20261203110000.sql` — admin/staff snapshots.
8. `20261203051541_queueease_patient_live_queue_20261203120000.sql` — patient queue snapshot.
9. `20261203051603_queueease_training_catalog_descriptions_20261203130000.sql` — catalog descriptions and updated admin catalog projection.
10. `20261203051628_queueease_admin_queue_snapshot_activity_20261203140000.sql` — admin queue projection, public privacy-safe projection, settings/activity actions; includes `NOTIFY pgrst, 'reload schema'`.
11. `20261203051652_queueease_snapshot_scope_corrections_20261203150000.sql` — assigned-department scope and priority verification corrections.
12. `20261203051717_queueease_staff_account_management_20261203160000.sql` — staff inventory/activation and guarded role management.
13. `20261203051757_queueease_patient_appointment_history_20261203170000.sql` — patient-owned appointment history.
14. `20261203154136_queueease_revoke_legacy_staff_role_rpc.sql` — remote-recorded grant hotfix.
15. `20261203180000_queueease_admin_staff_invitation_workflow.sql` — invitation workflow; not applied remotely.

The remote-only `20261203051949_queueease_admin_snapshot_staff_role_filter` SQL source was not found. It is not represented by fabricated SQL; local snapshot definitions still include active patient (`role='user'`) profiles in the staff array, unlike the verified remote behavior. The missing terminology migration is preserved as a review-only draft outside `supabase/migrations/` because it would replace the later booking-calendar implementation of `get_available_slots(date)`. These unresolved differences mean the local directory is not yet a complete remote mirror and must not be treated as ready for a remote CLI dry-run/deployment. Do not use draft migrations as an alternate chain. Do not mark migration history with repair or reapply already-recorded migrations.

## Hosted review queries (read-only)

Run these in the Supabase SQL Editor after obtaining project-owner access. Save results with the review, and compare them against the pre-migration baseline:

```sql
select version, name
from supabase_migrations.schema_migrations
order by version;

select p.proname,
       pg_catalog.pg_get_function_identity_arguments(p.oid) as arguments,
       pg_catalog.pg_get_function_result(p.oid) as result,
       p.prosecdef as security_definer,
       p.proconfig,
       p.proacl,
       has_function_privilege('anon', p.oid, 'EXECUTE') as anon_execute,
       has_function_privilege('authenticated', p.oid, 'EXECUTE') as authenticated_execute
from pg_catalog.pg_proc p
join pg_catalog.pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in (
    'admin_portal_snapshot','public_department_queue_snapshot','staff_portal_snapshot',
    'patient_live_queue_snapshot','get_patient_booking_catalog','patient_appointment_history',
    'get_booking_calendar','book_department_appointment','cancel_appointment',
    'admin_decide_appointment','admin_set_checkin_enabled','admin_verify_patient_priority',
    'admin_set_priority_proof_policy','admin_publish_announcement',
    'admin_upsert_department_details','admin_upsert_service_details',
    'admin_upsert_department_schedule','admin_set_schedule_published','admin_set_booking_period',
    'admin_set_staff_role','admin_set_staff_account_active','admin_staff_accounts',
    'admin_assign_department_staff','staff_check_in_appointment',
    'staff_advance_department_queue','staff_set_department_queue_status','staff_register_walkin'
  )
order by p.proname, arguments;

select table_name, column_name, data_type, is_nullable
from information_schema.columns
where table_schema = 'public'
  and table_name in ('users','departments','services','staff_department_assignments',
    'schedules','booking_periods','appointments','queue_records','notifications',
    'system_settings','activity_logs')
order by table_name, ordinal_position;
```

Then compare foreign keys, unique/check constraints, RLS policies, helper function definitions, and counts/IDs for existing appointments and historical `General` queue records. The migration files contain per-chain preflights and SQL test setup/assertions under `supabase/tests/`. Never “repair” missing RPCs by adding duplicate overloads: compare `pg_get_function_identity_arguments` first.

## Production action required

No SQL migration or Edge Function deployment was performed. The hosted 401 means this review cannot identify exactly which migration versions are pending or whether a function is absent, hidden by ACL, or missing only from the PostgREST cache. Before any production change, an authorized operator must run the read-only queries above, reconcile results with the 14-file local chain, review the exact pending SQL/data checks, and approve that specific migration sequence. After approved application, refresh PostgREST schema (`NOTIFY pgrst, 'reload schema'` is already present in migration 11 and later additions) and repeat the function/result/ACL query plus dashboard smoke tests.

There is no safe new “missing RPC repair” SQL to apply without those hosted results: the local definitions already match the adapter's function identities, while a speculative create/replace can conflict with an existing hosted signature or schema version.
