# Patient appointment calendar implementation

## Implemented locally

- Restored the active entry point to `src/main.jsx` ? `src/demo/DemoApp.jsx`, bringing the newer Patient, Staff, Administrator, and Public Display demo portals back into the active frontend.
- The active patient demo booking page preserves a full form layout: patient name/contact/email, department and service controls, purpose, a compact calendar, preferred-time area, notes, and disabled submit action.
- Department and service controls remain disabled because the approved hospital catalog is unavailable. Booking cannot submit or create a local appointment.
- `src/components/AppointmentCalendar.jsx` displays a compact monthly calendar. It has no local/demo schedule fallback and currently shows gray unavailable dates until a verified backend response exists.
- `createAppointmentAvailabilityGateway(adapter)` defines a separate availability/booking port. `unconfiguredAppointmentAvailability` fails closed.
- `src/components/AppointmentCalendarPreview.jsx` remains isolated from normal booking. Its green/red/gray behavior uses clearly labeled synthetic test fixtures only.

Green requires a published, enabled slot, a published and open booking period, a date inside that period, an unexpired deadline, and positive capacity. A date stays green if at least one eligible slot has capacity. Red means a qualifying published/open date has no remaining enabled capacity or has an explicitly disabled schedule. Gray covers dates without a qualifying published/open schedule and other unavailable cases; an unknown enabled state also fails closed to gray. This rule is tested only with labeled fixtures and does not assert hosted behavior. Fixture capacity tests count Pending and Confirmed as reserved; this is not a claim about the hosted policy.

## Backend status

No Supabase calendar adapter is connected. Hosted schema, migration history, permissions, department/service catalog, and RPCs remain unverified. No hosted data or migrations were changed. See [SUPABASE_INTEGRATION_PLAN.md](SUPABASE_INTEGRATION_PLAN.md).

## Verification

`npm.cmd test`: 8 files and 54 tests passed. `npm.cmd run lint`, `npm.cmd run build`, and `git diff --check` passed. No browser automation/inspection tool was available, and no hosted integration test was run.
