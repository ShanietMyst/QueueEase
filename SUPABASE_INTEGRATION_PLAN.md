# Supabase Calendar Integration Status and Plan

## Current status

The active frontend is the browser-only demo shell in `src/demo/DemoApp.jsx`. Its patient booking screen does not use browser demo schedules as production availability. The separate gateway in `src/lib/appointmentAvailability.js` is unconfigured; the calendar fails closed and submission is disabled.

Read-only API inspection returned HTTP 401. No authenticated database session, hosted migration ledger, schema, RPC signature, or RLS policy was verified. No hosted data or migrations were changed. The local demo portals do not establish Supabase integration.

## Local interface contract

`createAppointmentAvailabilityGateway(adapter)` expects `loadAvailability({ departmentId, serviceId, month })` to return normalized published schedules with trusted reservation counts and `bookAppointment(...)` to complete only after a database-confirmed transaction. No adapter is currently connected. `src/components/AppointmentCalendarPreview.jsx` uses isolated labeled test fixtures only.

## Required before connecting an adapter

1. Restore authorized Supabase access and inspect the exact hosted schema and migration history.
2. Obtain the hospital-approved department/service catalog.
3. Verify schedule, booking-period, appointment, capacity, RPC, and RLS contracts.
4. Implement an adapter behind the gateway without exposing privileged credentials.
5. Verify transactional capacity enforcement, authorization boundaries, persistence, Manila date boundaries, and concurrent booking behavior before enabling submission.

Do not apply local migration drafts without reconciling them against the verified hosted migration history. Do not infer real departments or services from fixtures or local drafts. Until authorization, schema, and the approved catalog are available, availability remains unavailable and booking remains disabled.
