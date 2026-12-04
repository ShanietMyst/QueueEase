# QueueEase End-to-End Workflow Audit

This describes the recovered local frontend and the integration work remaining. The active app is `src/demo/DemoApp.jsx`, mounted by `src/main.jsx`. **Every current portal workflow uses browser demo state.** No workflow below is a confirmed connection to the hospital's Supabase project.

## Status labels

- **Real and connected** — active frontend operation is connected to the verified production backend.
- **Local-only** — a frontend preference/form/navigation state works only in memory or browser storage.
- **Simulated** — seeded sample data or a local reducer imitates the business operation.
- **Not implemented** — there is no active frontend operation for the production behavior.
- **Blocked by backend contract** — UI/data need exists, but implementation awaits Maya's verified contract, approved catalog, and authorization mapping.

## Current end-to-end workflows

| Workflow | Current path and data flow | Status |
|---|---|---|
| Patient entry | Choose a hard-coded demo patient in `DemoLogin`; actor stored in React state. Registration runs local `REGISTER_PATIENT`. No password, Supabase Auth, or real account exists in this route. | **Simulated** |
| Patient profile | Dashboard/profile read demo `patients`; profile save dispatches `PROFILE` to `demoReducer`; entire state is written to localStorage. | **Local-only** |
| Patient appointment discovery | Booking page shows name/contact/email, disabled department and service selectors, purpose/notes fields, preferred-time placeholder, compact calendar, and disabled submit. `AppointmentCalendar` currently gets no schedule response and displays unavailable dates. | **Blocked by backend contract** |
| Patient booking | Visible form cannot submit. Demo reducer contains an isolated `BOOK` action that can construct a sample appointment from demo schedules, but the active form does not call it. Do not mistake reducer tests or sample capacity logic for real booking. | **Blocked by backend contract** |
| Patient appointment history | Filter local appointments; appointment cards and date/time/status derive from demo state; cancel button calls local `CANCEL_APPOINTMENT`. | **Simulated** |
| Patient arrival and queue view | Patient queue section reads demo queue status and local department projections. No live check-in or queue feed. | **Simulated** |
| Patient notifications | Local notifications are displayed; mark-one/all-read calls local `MARK_READ`. Messages are created by the demo reducer. | **Simulated** |
| Staff arrival check-in | Staff selects a confirmed appointment in the assigned demo department; `CHECK_IN` locally creates a queue record and sample notification/activity. | **Simulated** |
| Staff queue service | Staff dashboard/queue reads local department queues; `QUEUE_ACTION` locally calls next, recalls, skips, marks no-show, completes, or returns a record to waiting. Local history/status/notifications update together. | **Simulated** |
| Administrator appointment review | Admin filters local appointments; confirm/reject dispatches `APPOINTMENT_STATUS`, mutating local status and notification/activity records. | **Simulated** |
| Administrator catalog and access management | Department, service, staff, and assignment screens use local `SAVE_*`/toggle actions. Demo validations do not enforce production authorization. | **Simulated** |
| Administrator schedules | Admin prepares local schedules, edits capacity/enabled/published fields, and opens/closes periods. These records are persisted in browser storage and do not drive the active patient calendar. | **Simulated** |
| Reports and activity | Admin/staff statistics and logs are browser-side calculations over sample/demo arrays. | **Simulated** |
| Announcements and settings | Admin announcement/title changes update local demo state and appear on the sample display. | **Simulated** |
| Public queue display | `PublicDisplay` reads a local privacy-shaped snapshot helper, sample announcement, and browser clock. It is not live and the sample data must not be shown as hospital queue state. | **Simulated** |
| Production sign-in/authorization | No active Supabase Auth/session guard/role enforcement in the recovered shell. | **Not implemented** |
| Production notifications/realtime | No active Supabase read, subscription, or delivery integration. | **Not implemented** |

## End-to-end target after contract handoff

The following target flow preserves the current UI. Each backend-dependent transition remains **Blocked by backend contract** until mapped and verified.

1. **Patient authentication — Blocked by backend contract.** Replace demo account selection with approved authentication. Resolve the real user profile and patient authorization from the verified source; do not trust a browser role selector.
2. **Catalog load — Blocked by backend contract.** Load only approved active/published departments and services, preserving their verified relationship and empty/error states.
3. **Availability selection — Blocked by backend contract.** After department/service selection, invoke the existing availability gateway for the chosen month. Map only verified schedule data to normalized dates and slots. Preserve compact layout and green (eligible capacity), red (eligible slots exist and all full), gray (unavailable) presentation. On error or stale data, fail closed.
4. **Booking submit — Blocked by backend contract.** Submit selected schedule/slot and visit details through the gateway. Backend must revalidate eligibility/capacity atomically. Show confirmation only on a confirmed backend result; handle a lost slot as a recoverable conflict.
5. **Patient history/queue/notifications — Blocked by backend contract.** Load records scoped to the authenticated patient. Reflect server transitions, cancellation rules, queue updates, and notification read state. Never infer a queue number from a client-generated sequence.
6. **Administrator review and operations — Blocked by backend contract.** Load authorized dashboard and management data. Confirm/reject appointments, manage catalog/staff/schedules/periods/announcements/settings, and retrieve reports only through verified operations. Backend enforces admin scope and records audit history.
7. **Staff check-in and service — Blocked by backend contract.** Resolve staff's assigned department from authorization claims/data. Check in only eligible appointments and use authoritative queue transitions/number allocation with server-side ordering, locking, and auditing.
8. **Public display — Blocked by backend contract.** Fetch only an explicitly approved, privacy-safe department queue projection and announcement feed. Do not expose patient names, appointment purposes, or private notification content.
9. **Cross-portal consistency — Blocked by backend contract.** Define polling/realtime policy, freshness indicators, retry behavior, and reconciliation from server state. Browser localStorage must not be the shared production source of truth.

## Mapping current data/actions to future operations

`useDemoStore` and `demoReducer` are the present local provider. Their action names below are frontend simulation names, **not** backend RPC suggestions.

| Current local data/action | Future backend responsibility | Status |
|---|---|---|
| Demo account selection / `REGISTER_PATIENT` | Authentication, registration/profile provisioning, actor/role resolution | **Blocked by backend contract** |
| `patients`, `PROFILE` | Authorized profile read/update | **Blocked by backend contract** |
| `departments`, `services`, `SAVE_DEPARTMENT`, `SAVE_SERVICE`, toggle actions | Approved catalog read and authorized management | **Blocked by backend contract** |
| `schedules`, `bookingPeriods`, `SAVE_SCHEDULE`, `CREATE_SCHEDULE`, `SAVE_PERIOD`, `CREATE_PERIOD` | Authoritative availability and authorized schedule/window management | **Blocked by backend contract** |
| `appointments`, `BOOK`, `CANCEL_APPOINTMENT`, `APPOINTMENT_STATUS` | Transactional booking, patient read/cancel, admin decision | **Blocked by backend contract** |
| `queues`, `CHECK_IN`, `QUEUE_ACTION` | Authorized check-in, atomic queue number allocation and lifecycle transitions | **Blocked by backend contract** |
| `notifications`, `MARK_READ` | Persisted notifications, authorized read state, event creation/delivery | **Blocked by backend contract** |
| `activity` | Protected audit/event history | **Blocked by backend contract** |
| `announcements`, `SETTINGS` | Authorized announcement/configuration persistence and public projection | **Blocked by backend contract** |
| In-browser aggregation helpers | Contract-approved server aggregates or bounded reads | **Blocked by backend contract** |

## Non-negotiable integration boundaries

- Keep `src/demo/DemoApp.jsx` active and preserve the recovered portal layouts, nav, original booking form, and compact calendar.
- Do not derive a hospital catalog or backend contract from demo records, the inactive `src/App.jsx`, or local migration drafts.
- Keep UI components independent from raw Supabase schema and operation names; map contract DTOs in an adapter/repository layer.
- Do not claim any feature is **Real and connected** until an implemented active call has been verified against Maya's contract and authorization rules. At this audit, none qualify.
- Do not apply migrations, reset hosted data, push, or deploy from this frontend audit.
- Local unit tests, lint, and build verify local code quality only; they do not establish hospital integration or production readiness.

See [FRONTEND_INTEGRATION_AUDIT.md](FRONTEND_INTEGRATION_AUDIT.md) for page-by-page source mapping and [SUPABASE_FRONTEND_CONTRACT.md](SUPABASE_FRONTEND_CONTRACT.md) for the adapter handoff checklist.

For Maya's requested workflow-by-workflow mapping, frontend state gaps, and approved business invariants, see [QUEUEEASE_FRONTEND_BACKEND_MAPPING.md](QUEUEEASE_FRONTEND_BACKEND_MAPPING.md). It records the `Asia/Manila` timezone, approval/check-in separation, independent queues, assigned-department access, Senior/PWD-before-FIFO policy pending exact backend semantics, history preservation, public display privacy, and QR as future scope only.
