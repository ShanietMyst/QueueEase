# QueueEase Frontend Integration Audit

Audit scope: recovered active frontend in the local worktree, December 3, 2026. This is a source-code audit only. It does not establish hosted Supabase access, schema correctness, data quality, deployment status, or production readiness.

## Active application and data boundary

**Superseding correction, December 3, 2026:** `src/main.jsx` mounts `src/ActiveApp.jsx`. `ActiveApp` mounts the Supabase-backed `src/demo/LiveApp.jsx` by default; it mounts `src/demo/DemoApp.jsx` only when `VITE_QUEUEEASE_DATA_MODE=demo`. `LiveApp` restores Supabase Auth sessions, reads the database user role, and routes patient, staff, administrator, and public display views through `createSupabaseAdapters()` in `src/lib/integration/supabaseAdapters.js`. `src/App.jsx` remains an inactive legacy shell and its RPC calls are not part of the active integration.

The rest of the original audit below describes the **optional local demo mode** (`DemoApp` / `useDemoStore`), not the default application. Demo mode uses browser `localStorage` and is deliberately not a backend fallback. Do not use the demo-specific status rows below to describe `LiveApp`.

The demo state includes sample departments, services, staff and patient accounts, appointments, queues, schedules, booking periods, notifications, activity, announcements, settings, and ID sequence state. Sample names and records are demonstration content; none are a verified hospital catalog or production data.

The existing availability boundary in `src/lib/appointmentAvailability.js` provides a fail-closed `loadAvailability`/`bookAppointment` gateway contract; the active calendar does not call it yet. `src/lib/integration/adapterRegistry.js` is a new contract-neutral composition seam for future isolated domain adapters. It has no Supabase dependency, schema/RPC names, configured implementations, or active `DemoApp` usage; absent operations reject instead of fabricating results. Its unit tests cover only registry delegation/fail-closed behavior, not database integration.

`src/lib/supabase.js` is a separate client scaffold. It reads `VITE_SUPABASE_URL` and `VITE_SUPABASE_PUBLISHABLE_KEY`, creates the Supabase client only when both are present, and enables session persistence, token refresh, and URL session detection. It does not itself verify project access. The active `DemoApp` tree does not import it. The inactive `src/App.jsx` does import it and contains older auth/query/RPC code; those calls are not active, are not evidence of a verified contract, and must not be copied into the new integration without Maya's contract.

## Portal page and source map

All rows below describe local demo UI/data unless a different status is stated. Page components receive the `state`, `actor`, `run`, `page`, and `setPage` props from `DemoApp`; page navigation is local React state, not URL routing, except for the public display hash.

| Portal / page | Component | Current source / behavior | Status |
|---|---|---|---|
| Demo login / role selection | `DemoLogin` in `src/demo/DemoApp.jsx` | Selects a hard-coded demo account from `DEMO_ACCOUNTS` or demo state; no authentication request/password. Registration calls local `REGISTER_PATIENT`. | **Simulated** |
| Patient overview | `PatientPortal` (`page=dashboard`) | Derives upcoming count, latest queue, and notifications from demo state. | **Simulated** |
| Patient booking | `PatientPortal` (`page=book`) + `AppointmentCalendar` | Form fields and compact calendar are present. Catalog and time selection are disabled; the calendar receives no schedules; submit is disabled. No appointment is created. | **Blocked by backend contract** |
| Patient appointment history | `PatientAppointmentsPage` in `PatientPortal` | Reads and filters browser demo appointments; cancel invokes local `CANCEL_APPOINTMENT`. | **Simulated** |
| Patient queue | `PatientPortal` (`page=queue`) | Reads patient's demo queue plus department queue projections from local state. | **Simulated** |
| Patient notifications | `PatientPortal` (`page=notifications`) | Reads local notifications; mark-read mutates local state with `MARK_READ`. | **Simulated** |
| Patient profile | `PatientPortal` (`page=profile`) | Reads/edits local demo patient name and phone using `PROFILE`; email is displayed from the demo actor. | **Local-only** |
| Staff overview | `StaffPortal` (`page=dashboard`) | Derives department queue counts, current/next patient, and today's demo appointments. | **Simulated** |
| Staff queue management | `StaffPortal` (`page=queue`) | Reads assigned-department demo queue; call, recall, skip, no-show, return-to-waiting, and complete operations use local `QUEUE_ACTION`. | **Simulated** |
| Staff appointment check-in | `StaffPortal` (`page=checkin`) | Lists today's local confirmed appointments; check-in uses local `CHECK_IN` and generates a demo queue record. | **Simulated** |
| Staff activity | `StaffPortal` (`page=history`) | Reads local activity records filtered by the demo staff department. | **Simulated** |
| Administrator overview | `AdminPortal` (`page=dashboard`) | Derives totals, department queue summaries, pending requests, and recent activity from demo state. | **Simulated** |
| Administrator queue monitor | `AdminPortal` (`page=queue`) | Filters local queue state and derives counts/current callers. | **Simulated** |
| Administrator appointments | `AdminPortal` (`page=appointments`) | Searches local appointments; Confirm/Reject invokes local `APPOINTMENT_STATUS`. | **Simulated** |
| Administrator departments | `AdminPortal` (`page=departments`) | Lists and locally edits/toggles demo departments. | **Simulated** |
| Administrator services | `AdminPortal` (`page=services`) | Lists and locally edits/toggles demo services. | **Simulated** |
| Administrator staff | `AdminPortal` (`page=staff`) | Lists and locally edits/toggles demo staff profiles and department assignments. | **Simulated** |
| Administrator schedules and booking periods | `AdminPortal` / `ScheduleAdminPage` (`page=schedules`) | Locally prepares schedules, adjusts capacity/enabled/publication, and opens/closes demo periods. These records do not feed the active patient calendar. | **Simulated** |
| Administrator reports | `AdminPortal` (`page=reports`) | Aggregates demo appointments, queues, and departments in the browser. | **Simulated** |
| Administrator announcements | `AdminPortal` (`page=announcements`) | Creates local announcement state shown by the demo display. | **Simulated** |
| Administrator settings | `AdminPortal` (`page=settings`) | Saves demo display title to local state; timezone field is read-only sample configuration. | **Local-only** |
| Administrator activity | `AdminPortal` (`page=activity`) | Reads local activity records. | **Simulated** |
| Public queue display | `PublicDisplay` in `DemoApp.jsx` | Reads `getPublicQueueSnapshot(state)` and first active demo announcement; clock is generated in the browser. Available at `#/display` or via the in-app shortcut. | **Simulated** |

Portal navigation definitions are in `src/demo/ui.jsx`: patient (`dashboard`, `book`, `appointments`, `queue`, `notifications`, `profile`); staff (`dashboard`, `queue`, `checkin`, `history`); administrator (`dashboard`, `queue`, `appointments`, `departments`, `services`, `staff`, `schedules`, `reports`, `announcements`, `activity`, `settings`). No route guard or server-side role enforcement exists in this demo shell.

## Browser-local data and simulated actions

`src/demo/demoData.js` seeds the browser demo with synthetic hospital-like values, including department/service names, people, appointments, queue numbers, schedule capacity/publication flags, periods, notifications, activity, an announcement, and display settings. `DEMO_ACCOUNTS` provides selectable patient/staff/admin identities without credentials. User registration creates a local profile only. `src/demo/demoStore.js` is the sole active state mutation layer and persists the entire demo state to `localStorage`.

The following reducer actions are local simulations, not backend operations:

| Demo action(s) | Simulated result |
|---|---|
| `RESET`, `REGISTER_PATIENT` | Reset seeded browser state or create a browser-only patient profile. |
| `BOOK` | Reducer can construct a local pending appointment after checking demo schedules. It is not connected to the visible booking form, whose submit button remains disabled. Do not treat this reducer capability as real booking. |
| `CANCEL_APPOINTMENT`, `APPOINTMENT_STATUS` | Mutate local appointment statuses; admin decision also creates local notification/activity entries. |
| `CHECK_IN`, `QUEUE_ACTION` | Create/update a local queue, history, notifications, and (on completion) local appointment status. |
| `MARK_READ`, `PROFILE` | Mutate local patient notification/profile values. |
| `SAVE_DEPARTMENT`, `TOGGLE_DEPARTMENT`, `SAVE_SERVICE`, `SAVE_STAFF` | Mutate local demo organization/catalog/assignment records. |
| `SAVE_SCHEDULE`, `CREATE_SCHEDULE`, `SAVE_PERIOD`, `CREATE_PERIOD` | Mutate local schedules and booking periods. |
| `ANNOUNCEMENT`, `SETTINGS` | Mutate local display messages/settings. |

Other local/simulated behavior includes role switching, in-memory page navigation, display clock ticking, client-side filtering/counts, generated IDs/timestamps, capacity checks against demo records, confirmation dialogs, toast messages, cross-tab localStorage synchronization, and sample reports. The **test-only** green/red/gray calendar fixture preview in `src/components/AppointmentCalendarPreview.jsx` is separate from normal booking. The current patient calendar deliberately receives an empty schedule list and displays unavailable gray dates.

## Supabase client inspection

The client configuration is in `src/lib/supabase.js`. It consumes the two Vite environment variable names listed above and uses the publishable key with the Supabase JS client. The active `LiveApp` imports it; this source inspection does not establish that the hosted project is reachable or that its migrations are applied.

## Frontend operations that require a verified backend contract

This table lists domain-level data needs rather than proposed table names or RPC names. Actual operations, authorization, payloads, result types, and failure semantics must come from Maya's verified contract.

| Domain operation needed by active UI | Active touchpoints | Current status |
|---|---|---|
| Sign in, sign out, session restore, registration, identity/profile loading | `DemoLogin`, profile section, actor selection in `DemoApp` | **Not implemented** in active app; demo identity only. Contract must specify the approved auth flow and role/assignment resolution. |
| Load patient profile and editable fields | Patient dashboard, booking identity, profile page | **Blocked by backend contract** |
| Load approved active departments and department-linked services | Patient booking; administrator catalog; staff assignment context | **Blocked by backend contract**. Use only the approved catalog. |
| Load month availability for a selected department/service | `AppointmentCalendar`; calendar gateway exists in `src/lib/appointmentAvailability.js` | **Blocked by backend contract**. Current component passes no schedules and does not invoke the gateway. |
| Create appointment with slot/capacity revalidation | Booking form; existing `bookAppointment` gateway method is unconfigured and form submit disabled | **Blocked by backend contract** |
| Read patient appointment history/detail and cancel eligible appointment | Patient dashboard/history/summary/cancel | **Blocked by backend contract** |
| Read patient queue status and public department queue projection | Patient queue, staff queue, administrator queue monitor, Public Display | **Blocked by backend contract**; public response must be explicitly privacy-safe. |
| Read/update patient notifications and notification preferences/status | Patient notifications and queue/appointment event feedback | **Blocked by backend contract** |
| Staff check-in and queue lifecycle commands (call, recall, skip, no-show, complete, return) | Staff check-in/queue pages | **Blocked by backend contract**; department authorization and atomic transition rules are required. |
| Administrator dashboard/report aggregates and activity history | Administrator overview, reports, activity; staff activity | **Blocked by backend contract** |
| Administrator appointment decision | Administrator appointments | **Blocked by backend contract** |
| Administrator department/service/staff/assignment management | Corresponding admin sections | **Blocked by backend contract**; exact supported management operations and authorization are contract decisions. |
| Administrator schedules and booking-period management | Admin schedules | **Blocked by backend contract**; publication/window/capacity operations require authoritative backend validation. |
| Administrator announcements and public display settings | Admin announcements/settings and Public Display | **Blocked by backend contract** |

`LiveApp` uses the mapped Supabase adapters listed in [QUEUEEASE_FRONTEND_BACKEND_CHECKLIST.md](QUEUEEASE_FRONTEND_BACKEND_CHECKLIST.md). The legacy `src/App.jsx` contains older calls and is inactive; its calls are excluded from the supported integration.

### Active function-level integration seams

These are the current frontend functions/callbacks that will need to call an application service or repository once the contract is available. The calls do not exist yet; current callbacks either manipulate React state or dispatch demo reducer actions.

| Active code seam | Current behavior | Future backend responsibility |
|---|---|---|
| `DemoApp` `onLogin`, `onRegister`, `setPage`, `syncHash` | Sets local demo actor/page/hash state; registration dispatches `REGISTER_PATIENT`. | Replace demo identity actions with session restore/authentication/registration and authorized actor resolution. Keep public display route separate. |
| `useDemoStore` `readDemoState`, `run`, `demoReducer` | Loads, persists, synchronizes, validates, and mutates browser demo state. | Production provider/repositories should fetch and mutate server-authoritative resources; do not persist production domain state through this local store. |
| `PatientPortal` `safeRun`, profile submit, notification read callbacks, appointment cancel callback | Dispatches local `PROFILE`, `MARK_READ`, and `CANCEL_APPOINTMENT`; booking form is intentionally inert. | Profile, notification, appointment list/cancel operations after authorization and contract mapping. Booking requires the separate availability gateway and transactional backend confirmation. |
| `AppointmentCalendar` month controls/render | Changes local month; calls `classifyAppointmentDate` with an empty schedule array. | Load selected department/service/month via the approved availability adapter; preserve fail-closed loading/error behavior. |
| `StaffPortal` `action` and check-in/queue modal callbacks | Dispatches local `CHECK_IN` and `QUEUE_ACTION` with the demo staff department. | Authorized department-scoped check-in and atomic queue lifecycle commands. |
| `AdminPortal` `action`, forms and `ScheduleAdminPage` callbacks | Dispatch local `SAVE_*`, `CREATE_*`, `TOGGLE_*`, `ANNOUNCEMENT`, and `SETTINGS` actions. | Authorized catalog/staff/appointment/schedule/period/announcement/settings operations and audit trail. |
| `getDepartmentQueue`, `getQueueCounts`, `getSlotUsage`, `getPublicQueueSnapshot` in `demoStore.js` | Derives local queue/capacity/public display projections. | Replace with normalized server reads or contract-approved aggregates; public projection must use an explicit allowlist. |
| `PublicDisplay` timer and announcement/snapshot reads | Updates local browser clock; reads demo announcement and queue snapshot. | Refresh/subscription to approved public queue and announcement data, subject to verified privacy and staleness rules. |

This list includes every active data-flow seam found in the recovered portal tree. It is a migration map, not a list of guessed Supabase operations.

## Integration preparation and guardrails

- Keep `DemoApp` active and preserve its portal layouts/navigation and the patient form plus compact calendar.
- Replace the active `useDemoStore` dependency behind page-level domain services/repositories, not by putting Supabase queries directly in JSX. Keep React components on normalized domain data and explicit loading/empty/error states.
- Keep the existing availability gateway (`loadAvailability` and `bookAppointment`) as the calendar boundary. Use the contract-neutral registry only to compose isolated adapters after contract review. Connect neither boundary until the verified contract defines catalog, schedule, capacity, dates/time zone, statuses, authorization, and result/error behavior.
- Define normalized interfaces and DTO mappings from the verified contract; do not add guessed table names, RPC names, schema, or enum values.
- Keep test fixtures test-only and clearly labeled. Never add localStorage fallback for production patients, appointments, schedules, queue, or permissions.
- Enforce roles, department assignments, state transitions, capacity, and privacy on the backend. UI checks are presentation only.
- Do not apply migrations or write hosted data as part of this audit. Maya owns inspection, migration design, and database verification.

## Audit conclusion

This document's original portal inventory is an audit of optional **local demo mode**. The default application has Supabase Auth and a contract-mapped adapter layer for department-aware booking, appointment review, check-in, queues, public display, and administrative operations. Local builds and unit tests still cannot establish hosted schema deployment, live project connectivity, or production readiness. The current operation-to-RPC/table map is recorded in [QUEUEEASE_FRONTEND_BACKEND_CHECKLIST.md](QUEUEEASE_FRONTEND_BACKEND_CHECKLIST.md).
