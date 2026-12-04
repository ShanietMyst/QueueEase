# QueueEase Supabase Frontend Contract (Implementation and Verification Boundary)

This document describes the frontend/backend boundary and what remains to verify. It does not define or prove live hosted behavior. The active frontend defaults to the Supabase-backed LiveApp path; demo mode is opt-in.

## Current connection and implementation status

src/main.jsx mounts src/ActiveApp.jsx. ActiveApp selects src/demo/LiveApp.jsx unless VITE_QUEUEEASE_DATA_MODE=demo is set. The active app creates the Supabase client from VITE_SUPABASE_URL and VITE_SUPABASE_PUBLISHABLE_KEY and calls backend operations through src/lib/integration/supabaseAdapters.js. Source wiring does not prove deployed public configuration values are valid, nor that production grants, RLS, or end-to-end operations work.

The patient calendar uses src/lib/appointmentAvailability.js as its gateway and the Supabase adapter for get_patient_booking_catalog, get_booking_calendar, and book_department_appointment. Other active adapters call patient_appointment_history, patient_live_queue_snapshot, admin_portal_snapshot, admin_hospital_queue_snapshot, staff_portal_snapshot, and the staff queue/check-in RPCs. Direct adapter table operations include users, appointments, queue_records, notifications, system_settings, and activity_logs. See supabase/RPC_CONTRACT_AUDIT.md and src/lib/integration/supabaseAdapters.js for the full current mapping. Adapter tests mock Supabase responses; classifier tests use labeled fixtures. Neither test group queries production, and the live path does not silently fall back to synthetic schedule fixtures.

Production facts supplied for this review establish project reference thwuxazrlrkcfjjvozab and the existence of calendar-related migrations and tables. They do not verify current published schedules, live availability responses, patient booking, or browser end-to-end behavior.

## Frontend adapter architecture

The current implementation uses these layers:

1. **Portal components:** preserve `PatientPortal`, `AdminPortal`, `StaffPortal`, `PublicDisplay`, layouts, navigation, form fields, and compact calendar. Components request domain operations and render normalized states; they do not know Supabase table/RPC details.
2. **Application services / repositories:** expose domain operations to portal components, validate presentation input, map normalized data, and centralize loading/error behavior. A demo implementation may remain for explicit demo mode only; production mode must never fall back to it.
3. **Supabase adapter:** active RPC mapping is implemented in `src/lib/integration/supabaseAdapters.js`. Keep raw schema mapping here; test mappings with mocked responses and validate actual production contracts separately.
4. **Normalized domain types:** document stable frontend shapes for patient, department, service, appointment, schedule availability, queue position, notification, staff assignment, announcement, settings, and activity. Do not infer status enums, identifiers, nullability, or date/time semantics before contract review.

The active calendar uses the availability gateway as its seam, with Supabase RPC mapping in the adapter. Avoid a second schema or guessed RPC names. Do not import Supabase into React page components.

## Domain behavior requiring production verification

| Domain operation | Required verified contract details | Current status |
|---|---|---|
| Authentication/session | Approved sign-in/up/recovery flow, session lifecycle, user identity source, role and department assignment source, profile creation behavior, error/session-expiry behavior | **Production end-to-end behavior not verified** |
| Patient profile | Read shape, allowed editable fields, update semantics, access rule, validation and error behavior | **Production end-to-end behavior not verified** |
| Department/service catalog | Approved source, IDs, active/published semantics, department-service relationship, public/patient visibility, ordering | **Production end-to-end behavior not verified** |
| Availability load | Exact request selection and month/date convention, booking window/deadline rules, schedule publication/enabled rules, capacity aggregation policy, time zone, availability response shape, stale-data behavior | **Production end-to-end behavior not verified** |
| Appointment booking | Required patient/department/service/schedule inputs, allowed statuses, transaction and concurrency behavior, duplicate/idempotency behavior, returned appointment shape, validation errors | **Production end-to-end behavior not verified** |
| Appointment history/cancel/decision | Patient/admin read scopes, paging/filter support, allowed transitions, cancellation boundary, decision audit/notification effects, response/error semantics | **Production end-to-end behavior not verified** |
| Check-in and queue lifecycle | Eligible appointment rule, role/department enforcement, queue number allocation and uniqueness, allowed state transitions, ordering, transaction boundaries, audit effects | **Production end-to-end behavior not verified** |
| Queue read/public display | Patient-specific queue response; department-wide public-safe snapshot; fields allowed for anonymous display; refresh/realtime strategy and staleness | **Production end-to-end behavior not verified** |
| Notifications | Read/mark-read permissions, event source, delivery/persistence behavior, paging and timestamps | **Production end-to-end behavior not verified** |
| Admin management | Supported department/service/staff/assignment/schedule/booking-period/announcement/settings operations, authorization scopes, validation and audit semantics | **Production end-to-end behavior not verified** |
| Reports and activity | Approved metrics, time zone/window conventions, scopes, pagination/aggregation and protected fields | **Production end-to-end behavior not verified** |

## Normalized frontend port (conceptual, not a committed RPC specification)

These are conceptual frontend responsibilities, not a list of missing implementation work. Current active RPC mappings are in the Supabase adapter; use source and the RPC audit for exact calls. The application-level responsibilities are:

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
- The active LiveApp connects these flows to Supabase RPCs, but production availability, persistence, and end-to-end outcomes remain unverified. Demo mode is opt-in and must not be presented as production behavior.
- Availability is advisory for display; the backend must be authoritative at booking time and enforce capacity atomically. Exact capacity statuses are not assumed by this document.
- Enforce role/department access, patient ownership, allowed transitions, and write validation on the backend. A role picker or disabled/enabled control is not an authorization boundary.
- Expose only the public fields approved for the waiting-room display. Do not surface names or sensitive appointment details in public queue responses.
- Handle session expiry, authorization denial, network failure, stale availability, conflict/capacity loss, validation errors, and empty results distinctly. Do not convert errors to success toasts.
- Keep environment credentials out of source and logs. Use only the approved public client credential in the browser; privileged keys must never be shipped to Vite client code.
- Fixture tests cover presentation/classification rules and mocked adapter tests cover response mapping. Local SQL assertions are separate. None should be represented as live production or browser end-to-end verification.

## Production verification checklist

Before asserting production behavior, verify: exact entities and field mappings; exact operation or RPC names and parameters (if applicable); auth/role/assignment claims; RLS and grants; status/transition rules; Manila date and timestamp conventions; capacity and transaction behavior; public display allowlist; pagination/realtime behavior; error codes; and permitted read/write scope. Map every item to a frontend method and test plan. Do not apply migrations or write hosted data from this frontend task.
