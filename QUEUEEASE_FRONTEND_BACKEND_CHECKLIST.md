# QueueEase frontend-to-backend integration checklist

Audit date: December 3, 2026. This describes the default `LiveApp` selected by `src/ActiveApp.jsx`. `VITE_QUEUEEASE_DATA_MODE=demo` opts into a browser-local demonstration and does not act as a production fallback. This is a local source/migration audit; hosted schema state and behavior have not been verified.

## Shared identity and data boundary

| Frontend flow | Backend operation | Authorization/data boundary | State |
|---|---|---|---|
| Sign up, sign in, restore session, sign out | Supabase Auth; `users` profile read | Database-created patient role; active profile required; no client role selection | Implemented in `LiveApp` / `supabaseAdapters`; hosted auth unverified |
| Profile updates, password change | `users` update under RLS; Auth `updateUser` | Current account only; role is not updated | Implemented; hosted policy unverified |
| Load active patient catalog | `get_patient_booking_catalog()` | Public catalog fields only; active services/departments | Migration + adapter present |
| Month/date capacity calendar | `get_booking_calendar(bigint,bigint,date)` | Published schedules and booking periods only; counts and remaining capacity | Migration + adapter present |
| Create appointment | `book_department_appointment(bigint,bigint,bigint,text,text)` | `auth.uid()` supplies patient identity; transactional capacity check; no queue creation | Migration + adapter present |
| Patient history/cancellation | `appointments` read under RLS; `cancel_appointment(bigint)` | Patient-owned records; only eligible statuses | Adapter + baseline/department migration present |
| Patient notifications/read state | `notifications` read/update under RLS | Own recipient rows; UI marks one notification read | Adapter present |
| Patient live queue | `patient_live_queue_snapshot()` | Patient identity derived from `auth.uid()`; appointment ownership join; no caller-supplied patient ID | Migration + adapter present |

## Portal operations

| Portal | Reads and writes | Enforcement / notes |
|---|---|---|
| Patient | Catalog/calendar RPCs; appointment list/cancel; notifications; live queue RPC; profile | Schedule publication and capacity are backend-authoritative. Patient live queue returns queue number, department/service, status, current serving number, and people ahead for only the signed-in patient. Live queue polls every five seconds; appointment/notification data polls every fifteen seconds while online and visible. |
| Staff | `staff_portal_snapshot()`; `staff_check_in_appointment(bigint)`; `staff_register_walkin(bigint,text,text,text,text,uuid)`; `staff_advance_department_queue(bigint)`; `staff_set_department_queue_status(bigint,text)` | Snapshot and mutations must check active staff role, department assignment, and per-operation permission in SQL. Walk-in requests include requested priority and an idempotency UUID; queue numbers are allocated by the backend. Snapshot returns confirmed appointments only; department/queue data polls every ten seconds. |
| Administrator | `admin_portal_snapshot()`; appointment reads; `admin_decide_appointment(bigint,text)`; catalog, schedule, booking-period, staff-assignment and role RPCs; check-in/priority settings; announcement/activity/profile operations | Admin snapshot checks admin role and contains every active department's queue numbers without patient identity. Mutations use admin-checked RPCs or RLS-protected reads/writes. The queue monitor polls every ten seconds. Priority proof policy remains unconfigured until the hospital supplies an approved policy. |
| Public display | `public_department_queue_snapshot()`; compatibility `public_queue_snapshot()` | Anonymous-safe queue-number and department/service-name projection only. No patient fields are projected. `LiveApp` polls every ten seconds. Supabase Realtime is not currently used; polling is the active refresh mechanism. |

## Queue RPC/signature review

| RPC | Frontend call signature | Local migration source | Review result |
|---|---|---|---|
| `admin_portal_snapshot()` | no arguments | `20261203110000`, replaced in `20261203130000` and `20261203140000` | Exact no-argument signature; admin check; all active departments included |
| `staff_portal_snapshot()` | no arguments | `20261203110000`, corrected in `20261203150000` | Exact no-argument signature; active assignments only; confirmed appointments only |
| `public_department_queue_snapshot()` | no arguments | `20261203100000`, privacy projection replaced in `20261203140000` | Exact no-argument signature; safe fields, service-level display, all active departments |
| `public_queue_snapshot()` | no arguments | baseline implementation replaced in `20261203100000` and extended in `20261203150000` | Keeps legacy General fields for old callers and adds the department snapshot; identity data is excluded from public projection |
| `patient_live_queue_snapshot()` | no arguments | `20261203120000` | Exact no-argument signature; identity comes from `auth.uid()` |
| `staff_advance_department_queue(bigint)` | `p_department_id` | `20261203100000` | Assignment/queue-management checks and department-scoped advancement |
| `staff_set_department_queue_status(bigint,text)` | `p_queue_id`, `p_status` | `20261203100000` | Assignment/permission checks and transition validation |

All listed `SECURITY DEFINER` functions set a controlled `search_path` and use a privileged owner. The SQL workflow script checks function owners/search paths and denies PUBLIC execution. Public display functions intentionally grant `anon`; admin, staff, and patient-private operations grant only `authenticated` and perform role/ownership checks in the function body.

## Complete active adapter call inventory

| Adapter method / source | Exact Supabase call | Local definition / policy |
|---|---|---|
| `auth.signIn`, `auth.register`, `auth.signOut`, `auth.session`, `auth.profile` | Auth `signInWithPassword`, `signUp`, `signOut`, `getSession`; `users` select by authenticated UUID | Baseline Auth/profile trigger and user RLS |
| `auth.updateProfile`, `auth.updatePassword` | `users` update by own UUID; Auth `updateUser({password})` | Profile RLS; password handled by Supabase Auth |
| `catalog.loadBookingCatalog` | `get_patient_booking_catalog()` | `20261203130000`; public-safe active catalog |
| `availability.loadAvailability` | `get_booking_calendar(p_department_id bigint,p_service_id bigint,p_month date)` | `20261203100000`; publication-filtered calendar |
| `availability.bookAppointment` | `book_department_appointment(p_department_id bigint,p_service_id bigint,p_schedule_id bigint,p_purpose text,p_notes text)` | `20261203100000`; authenticated owner, transaction capacity lock |
| `patient.appointments`, `patient.queues`, `patient.notifications`, `patient.markNotificationRead` | RLS-protected `appointments`, `queue_records`, `notifications` select/update | Baseline/department policies; patient rows derive from current identity |
| `patient.cancelAppointment` | `cancel_appointment(p_appointment_id bigint)` | Baseline/department workflow; ownership and state checked in SQL |
| `patient.liveQueues` | `patient_live_queue_snapshot()` | `20261203120000`; owner join via `auth.uid()` |
| `administrator.portalSnapshot` | `admin_portal_snapshot()` | `20261203110000`, then replacements through `20261203140000`; admin role check |
| `administrator.appointments`, `administrator.settings`, `administrator.activityLogs` | RLS-protected reads of `appointments`, `system_settings`, `activity_logs` | Admin policies; activity read limited to latest 100 rows |
| `administrator.decideAppointment` | `admin_decide_appointment(p_appointment_id bigint,p_status text)` | Baseline/admin operation; admin role and allowed status checked |
| `administrator.setCheckinEnabled` | `admin_set_checkin_enabled(p_enabled boolean)` | `20261203100000`; admin role |
| `administrator.verifyPatientPriority` | `admin_verify_patient_priority(p_user_id uuid,p_department_id bigint,p_priority text)` | `20261203100000`; admin or permitted assigned staff; no self-verification |
| `administrator.setPriorityProofPolicy` | `admin_set_priority_proof_policy(p_policy text)` | `20261203100000`; admin only; policy is intentionally blank until hospital-approved |
| `administrator.publishAnnouncement` | `admin_publish_announcement(p_title text,p_message text)` | Admin operation / activity record |
| `administrator.upsertDepartment` | `admin_upsert_department_details(p_id bigint,p_code text,p_name text,p_prefix text,p_active boolean,p_description text)` | `20261203130000`; admin only |
| `administrator.upsertService` | `admin_upsert_service_details(p_id bigint,p_department_id bigint,p_code text,p_name text,p_active boolean,p_bookable boolean,p_description text)` | `20261203130000`; admin only; department relationship checked |
| `administrator.saveSchedule` | `admin_upsert_department_schedule(p_schedule_id bigint,p_department_id bigint,p_service_id bigint,p_service_date date,p_time_slot text,p_capacity integer,p_is_available boolean)` | `20261203100000`; admin only; department/service consistency |
| `administrator.publishSchedule` | `admin_set_schedule_published(p_schedule_id bigint,p_is_published boolean)` | `20261202120000`; admin only |
| `administrator.setBookingPeriod` | `admin_set_booking_period(p_period_month date,p_is_published boolean,p_is_open boolean)` | `20261202120000`; admin only |
| Legacy `admin_set_staff_role` | No active frontend dependency; grants are revoked in invitation migration `20261203180000` and by the already-applied remote hotfix `20261203154136` |
| `administrator.setStaffAccountActive` | `admin_set_staff_account_active(p_user_id uuid,p_active boolean)` | `20261203160000`; active administrator; use for staff deactivation/reactivation; assignment rows are preserved |
| `administrator.assignStaff` | `admin_assign_department_staff(p_user_id uuid,p_department_id bigint,p_can_check_in boolean,p_can_verify_priority boolean,p_can_manage_queue boolean,p_active boolean)` | `20261203100000`; admin only; patient role cannot be assigned as staff |
| `staff.portalSnapshot` | `staff_portal_snapshot()` | `20261203110000`, corrected in `20261203150000`; active assigned departments only |
| `staff.checkInAppointment` | `staff_check_in_appointment(p_appointment_id bigint)` | `20261203100000`; confirmed appointment, permission and assignment required |
| `staff.registerWalkin` | `staff_register_walkin(p_service_id bigint,p_full_name text,p_contact_number text,p_email text,p_requested_priority_type text,p_request_id uuid)` | `20261205090000`; authorized staff and department check-in; requested category stored separately, queue remains Regular until policy-backed verification; backend-generated queue number; request-ID replay protection |
| `staff.callNext` | `staff_advance_department_queue(p_department_id bigint)` | `20261203100000`; assigned department and queue permission |
| `staff.updateQueueStatus` | `staff_set_department_queue_status(p_queue_id bigint,p_status text)` | `20261203100000`; assigned department, permission and transition validation |
| `publicDisplay.snapshot` | `public_department_queue_snapshot()` | `20261203140000`; anon/authenticated; queue numbers and public department/service labels only |

The current active UI uses polling rather than Realtime subscriptions. Direct table reads are explicitly identified above; every other domain request listed here is an RPC with a no-argument call or named arguments matching the local function signature.

## Migration chain prepared locally

In timestamp order, the SQL workflow runner applies:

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
15. `20261203180000_queueease_admin_staff_invitation_workflow.sql`
16. `20261204060410_queueease_admin_hospital_queue_snapshot.sql`
17. `20261204100000_queueease_admin_staff_inventory_filter_forward.sql`
18. `20261205090000_queueease_walkin_priority_request_idempotency.sql` (validated on the separate `queueease-test` project; pending production review/application)

The patient-terminology file is retained as a review-only draft outside `supabase/migrations/`; do not reapply it after the booking-calendar migration. Remote history also contains `20261203051949_queueease_admin_snapshot_staff_role_filter`, whose SQL source is not present locally. These remain unresolved differences; consult `supabase/OPERATIONS.md` before any production operation. Migration 18 is local and pending a separate production review; listing it here does not mean it has been applied to production.

## Workflow and failure-case checklist

The isolated SQL assertions cover appointment approval/rejection without implicit queue creation, capacity rejection, successful check-in and duplicate-check-in denial, priority snapshot ordering, department isolation, unauthorized staff/admin actions, closed/disabled check-in behavior, public identity exclusion, owner-only patient live queues, and SECURITY DEFINER/RLS grants. The separate concurrency case expects one success and one capacity rejection for simultaneous booking.

The SQL test runner was not executable in this environment because the Docker Desktop Linux engine is unavailable. These SQL cases therefore remain **prepared but unverified here**. The hosted database has not been modified. Browser unit tests cover adapter argument/response mapping and fail-closed errors, but they do not replace hosted RLS or transaction testing.
