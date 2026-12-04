# QueueEase Verified System Facts

**Audit date:** 2026-11-29 (Asia/Taipei)  
**Audit scope:** Read-only review of repository documentation, frontend source, tracked Supabase SQL, staged SQL drafts, deployment workflow, and the hosted Supabase inspection results supplied in the task (inspection date: November 29, 2026). The hosted results are attributed to that supplied inspection; this session did not independently reconnect to Supabase.  
**Evidence rule:** “Live-verified” refers only to facts explicitly present in the supplied hosted inspection summary. “Source-verified” refers to repository code or SQL and does not by itself prove deployment. No patient rows, credentials, or personal data are included.

## A. System overview

QueueEase is a browser-based appointment-request and queue-monitoring application. The active application is a React single-page frontend that uses Supabase Auth and a Supabase PostgreSQL backend through the Supabase JavaScript client. Source files implement patient registration/login, appointment booking and cancellation, patient queue and notification views, and administrator appointment, schedule, queue, account, reporting, announcement, activity, and settings screens.

The supplied live inspection confirms an active, healthy Supabase project in `ap-southeast-1`, running PostgreSQL 17.11, with eight named public tables, RLS enabled on each, three migration-history entries, and no deployed Edge Functions returned. It corroborates the broad React/Vite + Supabase/PostgreSQL architecture. It does not include the complete live column catalog, exact policy expressions, function definitions/ACLs, or workflow test evidence. No respondents, clinical outcomes, hospital approval, measured impact, or usability results are evidenced in this audit.

**Evidence:** `README.md`; `package.json`; `src/main.jsx`; `src/App.jsx` (screen components, data loaders, action handlers); supplied hosted inspection summary dated 2026-11-29. The README predates or does not include the supplied live inspection and should be revised to reflect the available live evidence while retaining column/function-level caveats.

## B. Actual technology stack

| Layer              | Repository evidence                                                                                                        | Status                                                                                  |
| ------------------ | -------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------- |
| Browser UI         | React 19, JSX/JavaScript, Vite 8; Tailwind CSS 4 is declared and configured                                                | Verified in repository configuration (`package.json`, `vite.config.js`, `src/main.jsx`) |
| Client/backend SDK | `@supabase/supabase-js` 2.x; client created only when `VITE_SUPABASE_URL` and `VITE_SUPABASE_PUBLISHABLE_KEY` are present  | Verified in `src/lib/supabase.js`                                                       |
| Identity           | Supabase Auth email/password methods in `src/App.jsx`                                                                      | Source verified; hosted Auth configuration not verified                                 |
| Data/backend       | Supabase PostgREST reads/notification read updates and PostgreSQL RPC calls; PostgreSQL schema is described by tracked SQL | Client calls verified; hosted objects not verified                                      |
| Styling/build      | CSS files; Vite React and Tailwind plugins                                                                                 | Verified in `package.json`, `vite.config.js`                                            |
| Tests              | Vitest is declared; repository includes unit tests for calendar/formatting and helper functions                            | Files/config verified; no tests were run for this audit and no test result is claimed   |

The repository also contains `backend/` PHP/MySQL artifacts, including a legacy API, schema, and migrations. `README.md` expressly identifies these as inactive legacy material. They are not imported by the active React client and are not evidence of the present architecture. Do not document PHP/MySQL/XAMPP as the active system unless separate deployment evidence overturns the README and source findings.

## C. Actual architecture and deployment

The evidenced application path is:

```text
Browser (React/Vite SPA)
  ├─ Supabase Auth: email/password identity and browser session
  └─ Supabase JS client using project URL + publishable key
       ├─ PostgREST: scoped reads and recipient-scoped notification read updates
       └─ PostgreSQL RPC: booking, cancellation, queue snapshot, and admin operations
```

The application is not a PHP API deployment in its active path. The source configures persistent Auth sessions, token refresh, and redirect-session detection. The GitHub Actions workflow `.github/workflows/deploy-pages.yml` builds and deploys a static frontend to GitHub Pages when configured; the workflow is evidence of deployment automation, not proof that a site is currently deployed. The README says backend, Auth, database, and RPC services are hosted by Supabase. No server-side application API or active Edge Function call is present in `src/App.jsx`.

**Evidence:** `src/lib/supabase.js`; `src/App.jsx`; `vite.config.js`; `README.md`; `.github/workflows/deploy-pages.yml`. Actual GitHub Pages URL/state, Supabase project region/status, Auth URL settings, and the production build's configured target are not independently verified. The repository's `.env.local` was not read or reproduced.

## D. Database structure and relationships

### Live-confirmed table inventory and relationships

The supplied hosted inspection lists these eight public tables and reports RLS enabled on all eight: `users`, `administrators`, `schedules`, `appointments`, `queue_records`, `activity_logs`, `notifications`, and `system_settings`. It confirms the following foreign-key relationships: `users.id` → `auth.users.id`; `administrators.id` → `users.id`; `appointments.user_id` → `users.id`; `appointments.schedule_id` → `schedules.id`; `queue_records.appointment_id` → `appointments.id`; and `notifications.user_id` → `users.id`.

The supplied summary says live columns/types/keys/defaults/constraints were inspected but does not include their actual per-column output. Accordingly, table names and relationships above are live-verified by the supplied inspection, while the detailed dictionary below is transcribed from the repository's baseline migration and remains to be reconciled column-by-column against that live catalog before being described as a fully verified live data dictionary. This report does not infer unprovided live metadata.

### Baseline data dictionary (local migration definition; live column comparison pending)

The tracked initial migration `supabase/migrations/20261115154936_queueease_initial_schema.sql` defines eight `public` application tables:

In the compact dictionary below, columns are `NOT NULL` unless explicitly marked nullable; primary-key columns are inherently non-null. Defaults and table-level constraints are stated explicitly. These are migration-defined properties pending live column-level comparison.

| Table             | Key columns/role in local migration                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| ----------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `users`           | `id uuid` PK/FK to `auth.users(id)`; `full_name varchar(150)`; `email varchar(190)` unique; `contact_number varchar(30)`; `role text` default `user`, check `user`/`admin`; `is_active boolean` default true; `created_at`, `updated_at timestamptz` default `now()`                                                                                                                                                                                                                              |
| `administrators`  | `id uuid` PK/FK to `users(id)`; `is_active boolean` default true; `created_at timestamptz` default `now()`                                                                                                                                                                                                                                                                                                                                                                                        |
| `schedules`       | `id bigint` identity PK; `service_date date`; `time_slot varchar(80)`; `capacity integer` check 1–500; `is_available boolean` default true; nullable `schedule_date date`, `start_time time`, `end_time time`; `created_at timestamptz`; unique `(service_date,time_slot)`                                                                                                                                                                                                                        |
| `appointments`    | `id bigint` identity PK; nullable `user_id uuid` FK to users with `ON DELETE SET NULL`; `schedule_id bigint` FK to schedules; `full_name varchar(150)`; `contact_number varchar(30)` default empty; `email varchar(190)`; `purpose text`; `notes varchar(1000)` default empty; nullable `appointment_date date`, `time_slot varchar(50)`, `details text`; `status text` default `Pending`, checked against Pending/Confirmed/Rejected/Completed/Cancelled; `created_at`, `updated_at timestamptz` |
| `queue_records`   | `id bigint` identity PK; `appointment_id bigint` unique FK to appointments; `queue_number varchar(20)`; `queue_number_int integer` check ≥0; `service_date date`; `service_name varchar(80)` default `General`; nullable `queue_date date`; `status text` default `Waiting`, checked against Waiting/Serving/Completed/Skipped/Cancelled; timestamps; unique `(service_date,service_name,queue_number_int)`                                                                                       |
| `activity_logs`   | `id bigint` identity PK; `actor_type text` checked against user/administrator/system; nullable `actor_id uuid` (no FK in baseline); `action varchar(80)`; `entity_type varchar(40)`; nullable `entity_id bigint`, `details jsonb`; `created_at timestamptz`                                                                                                                                                                                                                                       |
| `notifications`   | `id bigint` identity PK; nullable `user_id uuid` FK to users with `ON DELETE SET NULL`; `recipient_role text` default user and checked; `category text` default system and checked; `title varchar(120)`; `message text`; nullable unique `event_key varchar(190)`; `is_read boolean` default false; `created_at timestamptz`; recipient consistency check                                                                                                                                        |
| `system_settings` | `id integer` identity PK; `setting_name varchar(100)` unique; `setting_value varchar(255)` default empty                                                                                                                                                                                                                                                                                                                                                                                          |

Local relationships: `users.id` → `auth.users.id`; `administrators.id` → `users.id`; `appointments.user_id` → `users.id`; `appointments.schedule_id` → `schedules.id`; `queue_records.appointment_id` → `appointments.id`; and `notifications.user_id` → `users.id`. The local SQL also defines checks, uniqueness, and indexes; refer to that migration for exact definitions. The base queue uniqueness is `(service_date, service_name, queue_number_int)`. The baseline queue model uses service name `General`.

The tracked migrations present in the repository and their relation to the supplied live migration history are:

1. `20261115154936_queueease_initial_schema.sql`
2. `20261116013759_queueease_phase_b_user_operations.sql`
3. `20261116083223_queueease_patient_terminology.sql`
4. `20261116085254_queueease_admin_operations.sql`

| Local file                                             | Supplied live migration-history entry                                             | Reconciliation                                                                                    |
| ------------------------------------------------------ | --------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------- |
| `20261115154936_queueease_initial_schema.sql`          | version `20261115163846`, name `queueease_initial_schema_20261115154936`          | Name suffix points to the local migration; live history version differs from local file timestamp |
| `20261116013759_queueease_phase_b_user_operations.sql` | version `20261115174955`, name `queueease_phase_b_user_operations_20261116013759` | Name suffix points to the local migration; live history version differs                           |
| `20261116083223_queueease_patient_terminology.sql`     | No corresponding entry supplied                                                   | Not present in the three-entry live history; deployment is unverified and should not be assumed   |
| `20261116085254_queueease_admin_operations.sql`        | version `20261116011513`, name `queueease_admin_operations_20261116085254`        | Name suffix points to local migration; live history version differs                               |

The three supplied live history entries indicate that the initial schema, Phase B user operations, and admin operations are recorded as applied under versions that differ from local filenames. The patient-terminology migration is absent from the supplied list. Confirm with the project owner whether it was intentionally omitted or its behavior is otherwise present. SQL drafts under `supabase/drafts/` remain staged alternatives/proposals, not evidence of deployment. The supplied inspection confirms five extensions: `pg_stat_statements`, `pgcrypto`, `plpgsql`, `supabase_vault`, and `uuid-ossp`.

**Evidence:** supplied hosted inspection summary dated 2026-11-29 (engine, tables, FKs, extensions, migration history); `supabase/migrations/20261115154936_queueease_initial_schema.sql` (dictionary definitions); three other local migration files. Full live column/constraint output was not included, so exact column-level live parity remains to be confirmed.

## E. Authentication and authorization

The UI registers using `supabase.auth.signUp` with email/password and full-name/contact metadata; login uses `signInWithPassword` with email/password. Password changes reauthenticate with the current password before calling `updateUser`. Logout calls Supabase Auth sign-out. Mobile number is collected as contact data but is not used for login in the active UI. The Edge Function `supabase/functions/login-with-mobile/index.ts` and mobile-related SQL are not called by the frontend and are explicitly deferred/review-only in repository documentation.

On session changes, `loadQueueEaseUser` loads the matching `users` profile, rejects missing/inactive profiles, and verifies a role of `admin` against an active `administrators` row. Admin mutations also call `requireAdminSession`. These are UI-side checks; database-side enforcement depends on hosted RLS/RPC definitions and is not live-verified here.

The local initial migration defines profile-creation/email-sync/history triggers and helper checks for active users/admins. Its RPCs contain identity/role/ownership checks and expose selected operations to authenticated clients; the public queue snapshot is granted to anon/authenticated in that local definition. These claims describe SQL source only.

**Evidence:** `src/App.jsx` (`loadQueueEaseUser`, `requireSessionFor`, `requireAdminSession`, auth listener, `submitAuth`, `changePassword`, `logout`); `src/lib/supabase.js`; initial migration functions/triggers/grants; Phase B migration; `supabase/functions/login-with-mobile/index.ts`.

## F. RLS and security controls

The initial migration enables RLS for the eight baseline public tables and defines policies for self/admin profile access, administrator access, schedule reads, appointment owner/admin reads, queue owner/admin reads, admin activity/settings reads, and recipient-scoped notification reads/updates. The Phase B migration restricts direct profile writes and grants profile edits through an RPC. Admin operation migration revokes direct table access to settings and supplies guarded read/write RPCs. Local `SECURITY DEFINER` functions use restricted search paths and helper authorization checks in several critical paths.

The supplied hosted inspection reports RLS enabled on all eight public tables and summarizes live policy intent as follows: profile self/admin reads and active-account-constrained self/admin updates; owner/admin appointment reads; owner/admin queue reads; anonymous available-schedule reads and authenticated available-schedule/admin-visible reads; recipient-scoped notification access plus administrator announcement access; and administrator-only activity-log and system-settings reads. Exact live policy expressions and effective grants were not included. RLS being enabled does not by itself establish that every access path is appropriately restricted. The detailed local policy definitions are in the initial migration, but must not be substituted for the unavailable exact hosted expressions.

The supplied security advisor reported two anon-callable `SECURITY DEFINER` functions (`public_queue_snapshot` and `rls_auto_enable`), 18 authenticated-callable `SECURITY DEFINER` functions, and disabled leaked-password protection. These are advisor findings requiring review, not proof of an exploitable vulnerability. `rls_auto_enable` was not found in the tracked baseline migrations, so its owner, body, trigger role, and necessity remain to be inspected in the hosted project. The frontend publishable key is intended to be public; no key or secret is reproduced here.

The supplied live inspection also reports timestamp-update triggers on `users`, `appointments`, and `queue_records`, plus a user-deletion history-preservation trigger. The local initial migration defines these timestamp and history-preservation mechanisms. Exact live trigger bodies and firing conditions were not included, so behavior beyond their reported purpose remains unverified. The local migration also defines Auth profile creation/email synchronization triggers; their live presence was not specified in the supplied trigger summary.

The admin settings migration's allow-list is empty, so the local settings RPC does not enable meaningful setting updates. Although a settings screen/control is present, operational settings changes should not be claimed without confirming the live allow-list and behavior.

**Evidence:** supplied hosted inspection summary dated 2026-11-29 (RLS status/policy summary/advisor findings); `20261115154936_queueease_initial_schema.sql` (local policies/grants); `20261116013759_queueease_phase_b_user_operations.sql`; `20261116085254_queueease_admin_operations.sql` (empty local settings allow-list). Exact live policy and ACL output still required.

## G. Database functions and workflows

### Booking and schedule capacity

The UI requests availability through `get_available_slots` and submits bookings through `book_appointment`. In the tracked initial SQL, booking requires an active ordinary user, validates purpose/notes/date/time, locks the selected schedule row, checks availability and date, and counts `Pending` plus `Confirmed` requests against capacity. It inserts a `Pending` appointment and writes an in-app notification and activity event. The availability result is advisory; booking repeats the capacity check.

### Approval/rejection and queue creation

The supplied live inspection confirms that the current queue workflow creates a queue record when an administrator confirms an appointment, using `General`. This agrees with tracked baseline `admin_decide_appointment`: it checks administrator status and pending state, allocates the next `General` number, inserts the queue row as part of approval, updates appointment status, and writes an in-app notification/activity event. Rejection updates status and writes corresponding records without a queue insert. Queue operations and public queue display also use `General` in the supplied live workflow summary. Queue-at-check-in is a proposed future design, not current behavior. The live confirmation is supplied inspection evidence; no workflow was exercised in this session.

### Queue operations

The local SQL defines admin queue status changes, skip-current, and advance operations; queue numbering helpers lock by day/service and the default service is `General`. The UI calls `public_queue_snapshot` and filters administrator queue reads to today's `General` records. The patient queue view can display the linked queue number when available. No active UI call for service-specific queue RPCs was found.

### Cancellation

The UI calls `cancel_appointment`. Local SQL permits the owner to cancel only a `Pending` or `Confirmed` appointment, rejects cancellation if its queue record is `Serving`, marks the appointment cancelled, cancels a waiting queue row, and writes an in-app notification/activity event.

### Other locally defined workflows

The tracked baseline SQL defines schedule upsert, profile update, user activation, administrator management, and announcement publication. The admin operations migration defines dashboard summary, patient list, and system-settings RPCs. Frontend code invokes schedule, user activation, announcement, and settings RPCs, but only the SQL migration source (not live service) has been reviewed. Admin `admin_set_user_active` represents application-profile access; repository operations documentation notes it is not equivalent to banning a Supabase Auth identity or revoking sessions.

**Evidence:** supplied live workflow summary dated 2026-11-29; `src/App.jsx` (availability loaders, admin data loader, `submitBooking`, `cancelAppointment`, `adminAction`, `saveProfile`); initial migration (`book_appointment`, `cancel_appointment`, `admin_decide_appointment`, queue RPCs/helpers); Phase B and admin operations migrations. Hosted function bodies, signatures, owners, and grants were not included in the supplied inspection facts.

## H. Patient and administrator features

**Patient-side source features:** public landing page/queue snapshot; email/password registration/login; appointment availability and request; appointment list and cancellation; queue view; schedule view; in-app notification list/read state; profile/contact and password settings; help/support screen. Queue/notification refresh is implemented by polling intervals in `src/App.jsx` (queue every 10 seconds; user/admin data and notifications every 15 seconds). This is polling, not evidence of Supabase Realtime subscriptions or external push delivery.

**Administrator-side source features:** dashboard/summary; appointment review/decision; schedule management; queue status/advance/skip; patient-account list/activation; reports; announcement publishing/history; activity listing; account settings; system-settings view/action. The app reads several admin tables directly and calls summary/RPCs. Availability of the corresponding hosted operations is not verified.

**Not supported by active UI/source inspection:** SMS/email delivery integration, walk-in registration, check-in flow, service selection/catalog workflow, service-specific patient queues, medical records/diagnosis, payments, or confirmed hospital-specific operations. A notification record in the database/UI is an in-app notification; it does not prove external delivery.

## I. Deployment architecture

The project contains GitHub Pages build/deployment automation for a static Vite frontend. The README describes Supabase as the active hosted backend; supplied inspection confirms an active/healthy Supabase project in `ap-southeast-1`. This establishes the reported backend project state, but not the live GitHub Pages URL, the deployed frontend build, production uptime, or the exact environment variables used. No active Edge Function invocation was found in frontend source; the supplied live project inspection returned no deployed Edge Functions. The mobile login Edge Function exists locally but is deferred and not deployed according to the supplied inspection.

**Evidence:** `.github/workflows/deploy-pages.yml`; `README.md`; `vite.config.js`; frontend source and `supabase/functions/` inventory; supplied live inspection summary dated 2026-11-29 (no deployed Edge Functions returned). GitHub Pages deployment state remains unverified.

## J. Implementation classification

| Capability                                                                                                                               | Required classification                                   | Evidence/status                                                                                                                   |
| ---------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------- |
| Eight public tables, their names, six supplied FK relationships, RLS enabled, PostgreSQL 17.11, region and active/healthy project status | Implemented and live-verified                             | Supplied hosted inspection summary (2026-11-29); full column catalog not supplied                                                 |
| Appointment, availability, cancellation, confirmation/queue, `General` queue operations                                                  | Implemented and live-verified (definition/workflow facts) | Supplied live workflow summary; no user-facing end-to-end test in this audit                                                      |
| Email/password auth as the active UI flow                                                                                                | Implemented in source but not live-workflow-tested        | `src/App.jsx`; live Auth configuration and manual login/signup testing not provided                                               |
| Patient/admin screens and polling                                                                                                        | Implemented in source but not live-workflow-tested        | `src/App.jsx`; frontend runtime/build deployment not verified                                                                     |
| RLS policy intent, migration-history entries, extension inventory, advisor findings, zero deployed Edge Functions                        | Implemented and live-verified (inspection result only)    | Supplied hosted inspection summary; exact policies/metadata not all provided                                                      |
| Full live data dictionary, exact function ACL/body security, live workflow outcomes, GitHub Pages deployment                             | Unable to verify                                          | Required inspection output or manual test not supplied                                                                            |
| Admin settings changes                                                                                                                   | Partially implemented                                     | UI and RPC call exist, but local admin migration has an empty allow-list and rejects updates until approved keys/validators exist |
| Mobile number as registration/profile contact                                                                                            | Implemented in source but not live-workflow-tested        | Registration/profile UI; it is not an active login method                                                                         |
| Mobile-number login                                                                                                                      | Proposed only / deferred                                  | Not in active UI; local Edge Function exists, supplied project inspection returned no deployed Edge Functions                     |
| Service catalog/service-specific queues; walk-in/check-in; queue creation at check-in                                                    | Proposed only                                             | Staged SQL drafts; not current live workflow per supplied inspection                                                              |
| SMS/email/push notification delivery, medical records/diagnosis, payments                                                                | Not implemented in active source                          | No relevant integration/calls found                                                                                               |
| PHP/MySQL/XAMPP backend                                                                                                                  | Not implemented as active system; inactive legacy         | README; `backend/` files retained but not used by active frontend                                                                 |
| Research findings, hospital approvals, measured impact                                                                                   | Unable to verify / not evidenced                          | No documentary research evidence supplied                                                                                         |

## K. Documentation corrections needed

The existing files `01-system-overview.md` through `07-thesis-writing-facts.md` are QueueEase-specific support documents. They are not the final academic manuscript or the instructor's sample. No instructor sample was present in the files provided for this audit; the format in the task (long bond, Times New Roman 12 pt, 1-inch margins, black text, APA 7) is a future manuscript constraint and does not change this Markdown report. No other QueueEase academic paper or architecture diagram was identified in the inspected repository inventory. Legacy PHP/MySQL files and staged SQL drafts must not be treated as current deployed capabilities.

The following statements should be retained or sharpened when the paper is revised:

1. State React/Vite + Supabase/PostgreSQL, not PHP/MySQL/XAMPP, as the active architecture. Explain PHP files as inactive legacy artifacts based on README and active imports.
2. State the approval workflow accurately: in the tracked baseline SQL, confirming an appointment creates a `General` queue entry immediately. Separate this from the proposed future check-in model.
3. State that booking checks capacity against both pending and confirmed appointments; do not imply requests consume no capacity until approval.
4. Do not claim implemented walk-ins, check-in queue creation, service-specific queues, service catalog, or mobile login based on drafts alone.
5. Describe notifications as in-app database/UI records and queue refresh as polling; do not claim SMS, email, push, or Realtime delivery.
6. Use live-inspected table names, six FK relationships, RLS-enabled status, PostgreSQL version/region, migration history, extension inventory, and advisor findings with explicit attribution to the November 29 hosted inspection. For complete column-level dictionary accuracy, obtain and compare the omitted live catalog output. Do not present local migration files as the migration history; reconcile the three live version IDs and note the missing patient-terminology entry.
7. Treat GitHub Pages workflow as deployment automation, not proof of a deployed production system. Avoid hospital identity/approval and evaluation claims without documentary evidence.
8. Clarify that ordinary patient role is stored as `user` in local schema, while UI labels the person “patient.”
9. Qualify the settings screen: local RPC definition has an empty allowed-key list; functional settings changes are not established.
10. Label existing requirements/workflows and test documentation as source-derived documentation, not observed/validated operational results. Cite actual test records only when available.

Specific review of documents 01–07 found that 01 (overview), 02 (architecture), and 03 (requirements) describe PHP/MySQL as legacy and correctly qualify host-dependent features; update their hosted-verification caveats to reflect supplied live evidence. Document 04 (database) currently presents only the local migration design and says hosted schema/history/policies are unverified; update to include live-confirmed table inventory, relationships and migration versions, while keeping the detailed columns explicitly provisional until the actual column output is attached. Document 05 (workflows) says no hosted workflow was exercised; retain that test caveat but update the appointment-confirmation queue behavior as live-inspected, not merely a possibility. Document 06 (testing) contains historical claims of 5 test files/21 tests, a successful build and lint errors; this audit did not rerun them, so retain only with dated evidence/logs and do not characterize them as current results. Document 07 (thesis facts) says hosted implementation is unverified; revise to identify what the supplied live inspection did verify and list remaining gaps. These corrections should be made during the later paper/documentation revision, not by changing those files in this assignment.

## L. Security and performance observations requiring review

The following source-level items warrant review; they are not individually confirmed vulnerabilities:

- Several admin screens issue direct table reads alongside guarded summary RPC calls. Confirm live RLS and grants for `appointments`, `schedules`, `queue_records`, `activity_logs`, `notifications`, and `users` match the intended caller and exposed columns.
- Verify every live `SECURITY DEFINER` function's owner, ACL, `search_path`, identity/role checks, and relevant `EXECUTE` grants. The local definitions are not proof of live settings.
- The public queue snapshot is designed to be callable by unauthenticated clients. Inspect its actual returned fields and confirm it exposes no unnecessary personal data.
- The browser requires only a publishable key; verify no secret was included in deployment variables or client bundles. No env-file contents or key values were inspected or included here.
- Verify Auth email-confirmation, password policy, redirect/site URL, rate-limit, and account/session controls in the hosted Auth configuration. Source alone does not establish them.
- The admin loader fetches up to 200 appointments, 100 schedules, 100 activity rows, and up to 500 announcement-category notifications, then makes additional relationship lookups. Review query/index plans and pagination needs if deployed data grows.
- Polling every 10 seconds for queue and every 15 seconds for patient/admin data and notifications may increase API/database traffic with concurrent users. Measure actual load before asserting scalability or performance.
- The initial local schema allows a nullable appointment `user_id` and `notifications.user_id`, but the active booking path requires an account. Confirm intended historical/deletion semantics and policy behavior in hosted schema.
- `admin_set_user_active` changes QueueEase profile access only; it does not itself ban the Auth identity or revoke sessions, as documented in `supabase/OPERATIONS.md`.

The supplied security advisor findings are: two anon-callable `SECURITY DEFINER` functions (`public_queue_snapshot`, `rls_auto_enable`); 18 authenticated-callable `SECURITY DEFINER` functions; leaked-password protection disabled. The supplied performance advisor findings are: no covering index reported for `notifications.user_id`; `idx_queue_legacy_number` and `idx_activity_entity` reported unused. Treat these as review signals rather than confirmed vulnerabilities or reasons to make unreviewed changes. The unused index findings are workload/advisor observations, not proof that the indexes should be dropped. No remediation was requested or performed.

## M. Unresolved facts requiring manual/hosted verification

1. The supplied inspection reports project status active/healthy, PostgreSQL 17.11, region `ap-southeast-1`; retain the authorized dashboard evidence in the project record.
2. Obtain the actual live column metadata output (types, nullability, defaults, keys, constraints, indexes and sequence ownership) and reconcile each entry in §D against the provisional migration-derived dictionary.
3. Obtain exact live policy expressions, RLS enabled/forced flags, table/schema grants, and effective role access; the supplied policy summary is not a substitute for exact definitions.
4. Capture live RPC signatures/bodies/owners/`SECURITY DEFINER`/search paths/ACLs, especially `rls_auto_enable` and admin RPCs. The supplied workflow summary verifies queue timing and `General`, but not function security metadata.
5. Obtain exact trigger definitions, including timestamp and user-deletion history-preservation triggers; the supplied summary confirms their presence but not full behavior. Check whether the local Auth profile creation/email-sync triggers are deployed and inspect event triggers separately.
6. Reconcile live migration versions `20261115163846`, `20261115174955`, `20261116011513` and their names with local migration filenames; resolve the absent `20261116083223` patient-terminology entry.
7. The supplied inspection returned no deployed Edge Functions; retain the inspection timestamp and confirm if deployment state changes. Do not infer deployment from `supabase/functions/login-with-mobile/index.ts`.
8. Retain full security/performance advisor output and reassess after review. Never treat findings as confirmed exploits or remediate without a separately approved change.
9. Confirm GitHub Pages deployment URL/state and deployed build configuration; project region/status do not establish frontend deployment. Confirm Auth site/redirect settings and leaked-password-protection decision.
10. Manually exercise the workflows in an authorized test environment and preserve actual test evidence before making end-to-end or acceptance claims. Live SQL inspection is not workflow testing.
11. Obtain the instructor's sample, original academic paper, approved study-site description, and properly sourced research/testing evidence before full paper revision. Apply the stated long-bond, TNR 12 pt, 1-inch, black-text and APA 7 constraints to that manuscript.

The broad hosted architecture, eight-table inventory, listed relationships, RLS-enabled status, project version/region, migration-history entries, extensions, advisor findings, Edge Function inventory, and key appointment/queue workflow facts are live-verified only through the inspection results supplied in the task. Exact column-level schema parity, policy expressions/grants, function security metadata, full trigger semantics, user-facing end-to-end behavior, and frontend deployment remain **unverified**. This report does not claim that every live definition matches the local migrations.
