# QueueEase Supabase Frontend Contract (Pending Verification)

This document defines the frontend integration boundary and the contract questions that must be answered before implementation. It does **not** define a database schema, table, RPC, SQL migration, or hosted behavior. Maya is handling hosted inspection and database verification; use her verified contract as the source of truth before connecting calls.

## Current connection status

**Real and connected: none in the active app.** `src/main.jsx` mounts `src/demo/DemoApp.jsx`, whose data comes from `src/demo/demoStore.js` and browser storage. `src/lib/supabase.js` constructs a Supabase JS client from `VITE_SUPABASE_URL` and `VITE_SUPABASE_PUBLISHABLE_KEY` when configured, but only the inactive `src/App.jsx` imports it. The client config does not prove successful authentication, project authorization, RLS correctness, or any database contract. No environment values are reproduced here.

The only active calendar integration boundary is currently the contract-like gateway in `src/lib/appointmentAvailability.js`:

```js
createAppointmentAvailabilityGateway({
  loadAvailability(request),
  bookAppointment(request),
})
```

The `unconfiguredAppointmentAvailability` implementation rejects both methods. The normal patient calendar is not yet wired to this gateway, uses no browser schedules, and fails closed. The green/red/gray evaluator is tested using labeled fixtures only.

`src/lib/integration/adapterRegistry.js` provides an additional contract-neutral composition point for isolated domain adapter objects. It declares frontend domains only, accepts injected implementations, and rejects missing operations. It has no Supabase dependency and is not imported by `DemoApp`; no backend implementation is registered or called. The registry does not determine domain method names, so those remain for contract review.

## Frontend adapter architecture

Keep the following layers separate when the verified contract arrives:

1. **Portal components:** preserve `PatientPortal`, `AdminPortal`, `StaffPortal`, `PublicDisplay`, layouts, navigation, form fields, and compact calendar. Components request domain operations and render normalized states; they do not know Supabase table/RPC details.
2. **Application services / repositories:** expose domain operations to portal components, validate presentation input, map normalized data, and centralize loading/error behavior. A demo implementation may remain for explicit demo mode only; production mode must never fall back to it.
3. **Supabase adapter:** implement those operations from Maya's verified contract, auth/RLS rules, payloads, and response shapes. Keep raw schema mapping here and compose isolated implementations through the registry if useful.
4. **Normalized domain types:** document stable frontend shapes for patient, department, service, appointment, schedule availability, queue position, notification, staff assignment, announcement, settings, and activity. Do not infer status enums, identifiers, nullability, or date/time semantics before contract review.

The existing availability gateway is the exception already prepared for the calendar; keep it as the seam and connect it only after its mapping is verified. Avoid a second schema or guessed RPC names. Do not import Supabase into React page components.

## Domain contract required before calls are implemented

| Domain operation | Required verified contract details | Current status |
|---|---|---|
| Authentication/session | Approved sign-in/up/recovery flow, session lifecycle, user identity source, role and department assignment source, profile creation behavior, error/session-expiry behavior | **Blocked by backend contract** |
| Patient profile | Read shape, allowed editable fields, update semantics, access rule, validation and error behavior | **Blocked by backend contract** |
| Department/service catalog | Approved source, IDs, active/published semantics, department-service relationship, public/patient visibility, ordering | **Blocked by backend contract** |
| Availability load | Exact request selection and month/date convention, booking window/deadline rules, schedule publication/enabled rules, capacity aggregation policy, time zone, availability response shape, stale-data behavior | **Blocked by backend contract** |
| Appointment booking | Required patient/department/service/schedule inputs, allowed statuses, transaction and concurrency behavior, duplicate/idempotency behavior, returned appointment shape, validation errors | **Blocked by backend contract** |
| Appointment history/cancel/decision | Patient/admin read scopes, paging/filter support, allowed transitions, cancellation boundary, decision audit/notification effects, response/error semantics | **Blocked by backend contract** |
| Check-in and queue lifecycle | Eligible appointment rule, role/department enforcement, queue number allocation and uniqueness, allowed state transitions, ordering, transaction boundaries, audit effects | **Blocked by backend contract** |
| Queue read/public display | Patient-specific queue response; department-wide public-safe snapshot; fields allowed for anonymous display; refresh/realtime strategy and staleness | **Blocked by backend contract** |
| Notifications | Read/mark-read permissions, event source, delivery/persistence behavior, paging and timestamps | **Blocked by backend contract** |
| Admin management | Supported department/service/staff/assignment/schedule/booking-period/announcement/settings operations, authorization scopes, validation and audit semantics | **Blocked by backend contract** |
| Reports and activity | Approved metrics, time zone/window conventions, scopes, pagination/aggregation and protected fields | **Blocked by backend contract** |

## Normalized frontend port (conceptual, not a committed RPC specification)

Implement repository methods only after their exact mapping is approved. The application-level responsibilities are:

- `auth`: establish/end a real session and obtain the authorized actor context.
- `patient`: load/update own profile; list own appointments; request/cancel an appointment; read own queue and notifications; update notification state.
- `catalog`: list approved departments/services for the relevant actor.
- `availability`: load availability for a selected department/service/month and submit a booking through the existing calendar gateway.
- `staff`: load only the assigned department's eligible check-ins/queue and request authorized queue transitions.
- `admin`: load authorized dashboard/report data and manage only the verified resources/actions.
- `publicDisplay`: load a privacy-filtered queue projection and approved announcement/display configuration.

These names describe frontend responsibilities only; they are not Supabase RPC names or table suggestions. Final method signatures and operation granularity depend on the verified backend contract. Use discriminated result/error states or a consistent thrown-error convention after the contract is reviewed; do not return fake success for an unconnected operation.

## Required UI and security behavior

- Preserve layouts, navigation, booking fields, and compact calendar while replacing demo providers.
- Until the contract is mapped and the catalog is approved, booking, catalog selection, and live queue claims remain visibly unavailable. No local demo data may be used as a production fallback.
- Availability is advisory for display; the backend must be authoritative at booking time and enforce capacity atomically. Exact capacity statuses are not assumed by this document.
- Enforce role/department access, patient ownership, allowed transitions, and write validation on the backend. A role picker or disabled/enabled control is not an authorization boundary.
- Expose only the public fields approved for the waiting-room display. Do not surface names or sensitive appointment details in public queue responses.
- Handle session expiry, authorization denial, network failure, stale availability, conflict/capacity loss, validation errors, and empty results distinctly. Do not convert errors to success toasts.
- Keep environment credentials out of source and logs. Use only the approved public client credential in the browser; privileged keys must never be shipped to Vite client code.
- Use fixture tests for presentation and normalized mapping tests for the adapter. Integration/RLS/concurrency validation must use Maya's authorized verification plan and must not be represented by local tests.

## Contract handoff checklist

Before implementing Supabase calls, attach Maya's verified contract and confirm: exact entities and field mappings; exact operation or RPC names and parameters (if applicable); auth/role/assignment claims; RLS and grants; status/transition rules; Manila date and timestamp conventions; capacity and transaction behavior; public display allowlist; pagination/realtime behavior; error codes; and permitted read/write scope. Map every item to a frontend method and test plan. Do not apply migrations or write hosted data from this frontend task.
