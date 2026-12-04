# QueueEase Frontend-to-Backend Mapping

Scope: active `src/demo/DemoApp.jsx` and its four portal components. This is a frontend mapping for Maya's forthcoming verified database contract. It contains no table, column, RPC, or enum names. **Real and connected: none of the active portal data workflows.** The demo state remains active until contract review and an explicit integration change.

## Workflow mapping

| Portal operation | Current frontend and source | Future adapter responsibility | Status / unresolved UI |
|---|---|---|---|
| Patient register and log in | `DemoLogin` selects `DEMO_ACCOUNTS`; registration dispatches local `REGISTER_PATIENT`; actor is React state. | Real auth/session lifecycle, registration, profile provisioning, and trusted actor/role resolution. | **Simulated** now; production auth **Not implemented**. Login/password recovery/session-expiry states are missing. |
| View departments and services | Booking controls are disabled. Admin catalog lists local demo records. | Read the approved catalog and expose only allowed active/published entries and valid relationships. | Patient selection **Blocked by backend contract**. Patient loading, empty, and recoverable error states are not implemented. |
| View published appointment availability | `AppointmentCalendar` renders compact month using empty schedules; `appointmentAvailability` has a fail-closed gateway, not wired to UI. Fixture preview is separate/test-only. | Load selected department/service/month; map verified published availability, deadlines, time zone, and capacity. | **Blocked by backend contract**. Classifier fixtures now cover green available, red full or explicitly disabled while published/open, and gray unavailable/closed/unpublished; unknown enabled state fails closed. The active component still has no catalog selection or backend schedules, so dates remain disabled. Async loading, retry/error, stale-data, and no-availability states need wiring. |
| Book appointment | Original form is present; selectors/time slot and submit are disabled. Local reducer has a separate demo `BOOK` action not called by the form. | Submit visit data and revalidate slot/capacity transactionally; confirm only from a verified server result. | **Blocked by backend contract**. Needs pending/success/conflict/validation/error feedback. |
| View appointment status | Patient list/dashboard reads local appointments; admin page uses same local array. | Patient-owned history and admin-authorized appointment views, paging/filter semantics, current server status. | **Simulated** now; backend read **Blocked by backend contract**. Loading, empty, error, and refresh states need integration. |
| Cancel or reschedule when permitted | Cancel dispatches local `CANCEL_APPOINTMENT`; no reschedule action or UI found. | Enforce allowed timing/status and ownership, preserve audit history, and return authoritative updated appointment. | Cancel **Simulated**; real cancellation **Blocked by backend contract**. Reschedule **Not implemented**; policy and UX await contract. |
| View queue number after check-in | Patient queue page reads local queue records. | Load only the signed-in patient's assigned queue and authoritative status/serving information. | **Simulated** now; backend read **Blocked by backend contract**. Empty/loading/error and update freshness states need integration. |
| Receive notifications | Local reducer creates messages and `MARK_READ` mutates read state. No realtime integration. | Load authorized notifications and persist read state; reflect verified event/delivery mechanism. | **Simulated**; backend notification feed **Not implemented**. Unread loading/error and delivery/freshness states need integration. |
| Admin manage departments/services | `AdminPortal` reads and mutates local department/service arrays. | Contract-authorized catalog reads/writes and relationship validation. | **Simulated**; server operations **Blocked by backend contract**. Save/delete/deactivate confirmations and server validation feedback need mapping. |
| Admin manage staff assignments | Admin list/forms mutate local staff assignments. | Read/manage authorized staff and assignment data; enforcement remains server-side. | **Simulated**; server operations **Blocked by backend contract**. Invitation/account activation outcome is not represented in the demo UI. |
| Admin publish/close schedules | `ScheduleAdminPage` locally creates schedules, changes capacity/enabled/published flags, and opens/closes booking periods. | Read/write authoritative schedules and booking windows with audit and conflict handling. | **Simulated**; backend operations **Blocked by backend contract**. Pending/error/conflict feedback needs integration. |
| Admin manage appointments; approve/reject | Local appointment list and `APPOINTMENT_STATUS`. Approval changes status and does not create a queue in current reducer. | Authorized appointment reads and decisions; return authoritative transition and audit effects. | **Simulated**; backend operations **Blocked by backend contract**. Preserve invariant: approval never admits to queue. |
| Admin monitor all queues | Local department aggregation across demo queues. | Authorized all-department queue projection and freshness semantics. | **Simulated**; backend reads **Blocked by backend contract**. Loading/error/stale indication needed. |
| Admin reports and activity | Browser aggregates and demo activity array. | Contract-approved aggregates and protected audit history with agreed ranges/definitions. | **Simulated**; backend operations **Blocked by backend contract**. Report date range/export requirements are not specified in current UI. |
| Staff access assigned department only | Demo actor contains `departmentId`; UI filters local queue/appointments; reducer checks demo role/department on mutations. | Resolve assignment from trusted identity and enforce access on every server read/write. | **Simulated**; production authorization **Not implemented**. UI filtering alone is not security. |
| Staff verify confirmed appointment and check in | Local check-in table/modal; `CHECK_IN` accepts confirmed, today, matching department and creates local queue. | Verify appointment and staff authority on server; create queue admission only after authorized check-in. | **Simulated**; backend operation **Blocked by backend contract**. Needs async verify/check-in result and conflict/error states. |
| Staff Call Next, Recall, Skip, Complete, No-show | Local `QUEUE_ACTION` transitions state/history; department queues are locally separated. | Apply authorized, atomic transitions with authoritative ordering, status validation, and audit effects. | **Simulated**; backend operations **Blocked by backend contract**. Senior/PWD priority ordering is not represented; control visibility must follow approved policy. |
| Public display: current and next numbers across departments | `PublicDisplay` renders local snapshot, currently serving, up to three next numbers, and sample announcement. Snapshot helper omits names. | Provide a live public-safe allowlisted projection and approved refresh/subscription behavior. | **Simulated**; backend read **Blocked by backend contract**. Keep names/private appointment details out; loading/offline/stale state needed. |

## Approved invariants to carry into integration

These rules are supplied by the project owner and must be mapped to Maya's verified contract before backend work:

1. Appointment approval does **not** create a queue record. Only authorized check-in admits a patient to a queue.
2. Department queues are independent. Staff reads and commands are scoped to their assigned department; administrators can monitor all departments.
3. Apply Senior/PWD priority according to the approved policy, then regular FIFO. The current UI/data model has no explicit Senior/PWD priority signal or policy-aware ordering. Do not invent eligibility, proof, tie-break, or bypass rules.
4. Interpret service dates, cutoffs, and displayed timestamps using the hospital timezone `Asia/Manila`, according to Maya's contract.
5. Preserve existing patient, appointment, queue, notification, and audit history. Integration must not reset, truncate, or rewrite it as a migration shortcut.
6. Public Display may show queue numbers and approved department/serving/next data only. It must never expose names or private information.
7. QR is optional future scope and is not a current implementation requirement.

## Frontend states to resolve before enabling real workflows

- **Authentication:** sign-in/register validation, duplicate account, session restore/expiry, unauthorized role, and logout states.
- **Catalog:** loading, empty catalog, disabled department/service relationship, and recoverable read failure.
- **Availability/calendar:** loading month, empty month, backend error/retry, stale availability, date rollover in Manila, and capacity lost between selection and submit. Keep compact form/calendar layout and fail closed.
- **Booking:** submitting, confirmed result, validation rejection, slot conflict/full result, network uncertainty/idempotent retry, and duplicate submit protection.
- **Appointments:** loading/empty/error, status transition refresh, cancel eligibility, reschedule eligibility and confirmation, and preservation of history. Reschedule is absent today.
- **Check-in/queues:** no eligible confirmed appointments, duplicate/late check-in conflict, action in progress, invalid transition, no waiting record, and stale concurrent updates.
- **Priority/FIFO:** render and order queue entries according to Maya's approved Senior/PWD policy; current interface has no priority marker or policy-aware ordering.
- **Notifications:** loading/empty/error, unread state persistence, and refresh/realtime freshness.
- **Admin mutations:** save/publish/close success, validation failure, permission denial, concurrent edit conflict, and audit confirmation.
- **Public display:** initial loading, no active departments, no serving/next values, offline/stale feed, safe announcement state, and reconnection. Continue omitting names/private data.

These are integration requirements, not permission to change portal layouts now. Add only the smallest state treatments needed after the contract clarifies result/error semantics.

## Adapter boundary and implementation gate

The current `src/lib/integration/adapterRegistry.js` only composes injected frontend domain adapters and fails closed when an operation is absent. `src/lib/appointmentAvailability.js` defines the separate calendar gateway. Neither is connected to `DemoApp` or a Supabase implementation. Keep `useDemoStore` as the active provider until Maya supplies the verified contract; then map each row above to an isolated adapter operation, approved request/response shape, authorization rule, and test. No schema, RPC names, enum names, or query assumptions are proposed here.
