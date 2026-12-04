# Patient appointment calendar implementation

## Active application path

`src/main.jsx` mounts `src/ActiveApp.jsx`. `ActiveApp` selects `src/demo/LiveApp.jsx` by default; it selects `src/demo/DemoApp.jsx` only when `VITE_QUEUEEASE_DATA_MODE=demo` is explicitly set. The normal patient calendar is therefore part of the Supabase-backed LiveApp path, not the browser demo.

`src/components/AppointmentCalendar.jsx` renders the patient-facing monthly grid. `src/demo/LiveApp.jsx` loads the booking catalog and availability through the adapters in `src/lib/integration/supabaseAdapters.js`, then passes normalized availability to the calendar. There is no synthetic schedule fallback in this path. If requests fail or return no schedules, the UI reports the error or shows no selectable availability.

## Calendar data and booking flow

The live booking flow reads:

- `get_patient_booking_catalog()` for active departments and active, bookable services.
- `get_booking_calendar(p_department_id, p_service_id, p_month)` for the selected department, service, and month. The adapter maps returned schedule ID, date, time slot, capacity, booked and remaining counts, schedule publication/enabled flags, and booking-period publication/open flags.
- The signed-in patient's profile for the read-only patient details shown on the form.

The calendar RPC's migration source selects current/future dates in the Asia/Manila business date, active departments, and active bookable services. It counts `Pending` and `Confirmed` appointments as reservations. Published schedules in published, open booking periods return slot and capacity data. Hidden or closed dates return date-level state without exposing schedule IDs, times, capacity, or booking counts.

A date is selectable when at least one returned schedule is published and enabled, its booking period is published and open, and capacity remains. Submitting requires a selected schedule and purpose. `book_department_appointment(...)` rechecks the matching department, service, and schedule; schedule and period publication/open state; that the schedule is enabled and not in the past; service and department activity; and remaining capacity. It inserts a `Pending` appointment. It does not create a queue record.

The relevant local SQL sources are [`20261203051316_queueease_patient_booking_calendar_20261202120000.sql`](supabase/migrations/20261203051316_queueease_patient_booking_calendar_20261202120000.sql) and [`20261203051422_queueease_department_checkin_workflows_20261203100000.sql`](supabase/migrations/20261203051422_queueease_department_checkin_workflows_20261203100000.sql). The latter defines the department-aware catalog, calendar, and booking RPCs.

## Availability states

The frontend classifier uses Asia/Manila's current business date and the normalized RPC response:

- **Green / available:** at least one enabled, published slot has capacity remaining.
- **Red / full:** all eligible enabled slots are full, or the published/open date has an explicitly disabled schedule. The classifier distinguishes `capacity_full` from `administrator_disabled`, although both use the red state.
- **Gray / unavailable:** a past date, no qualifying schedule, unpublished schedule, unpublished or closed booking period, or an unknown/incomplete state. Hidden-date responses contain no selectable slot.

A green date can contain both a full slot and a slot with capacity; only eligible slots are offered in the time selector. When loading, dates cannot be selected.

The pure classifier also supports optional booking-deadline and period start/end values. However, the current Supabase adapter does not map a booking deadline. It fills the classifier period start/end with the requested month boundaries; these are not a server-reported sub-month booking window. The fixture tests for expired deadlines and dates outside a period are not evidence that production currently enforces those cases. The booking RPC source does not check a deadline field.

## What is verified

### Source and automated tests

`src/lib/appointmentAvailability.js` contains the gateway and state classifier. `src/lib/integration/supabaseAdapters.js` maps the calendar RPC response and calls the department-aware booking RPC. `src/components/AppointmentCalendar.jsx` renders the resulting statuses.

`src/lib/appointmentAvailability.test.js` uses explicitly labeled `TEST FIXTURES ONLY` schedules to test green, red, and gray states, department/service isolation, reservation counting, Manila date handling, and fail-closed gateway behavior. `src/lib/integration/supabaseAdapters.test.js` uses mocked Supabase responses to test response mapping, hidden-date state, RPC names/arguments, and propagation of backend errors. These tests verify frontend rules and adapter contracts; they do not query Supabase or prove live availability, permissions, persistence, or successful booking.

### Production facts

The verified production project is `thwuxazrlrkcfjjvozab`. Production contains the appointment-calendar and related backend migrations, and its schema includes `schedules`, `booking_periods`, `appointments`, `departments`, and `services`. These facts establish the presence of the calendar backend objects and data tables; they do not establish that a particular schedule is published or available now, or that a booking succeeds end-to-end.

This note does not claim a live browser booking, current RPC response, current grants/RLS check, or production transaction test. Existing production data must be preserved. The GitHub Pages workflow builds and deploys the frontend; it does not apply database migrations. Its required Actions variable names are `VITE_SUPABASE_URL` and `VITE_SUPABASE_PUBLISHABLE_KEY`; the presence of those names in workflow configuration does not verify that their values are configured or correct.

## Remaining verification limits

- No production availability response or patient booking was exercised as part of this implementation note.
- The mocked adapter tests do not verify the deployed RPC signatures, grants, RLS behavior, live catalog, or current booking capacity.
- The preview component [`src/components/AppointmentCalendarPreview.jsx`](src/components/AppointmentCalendarPreview.jsx) is separate from the normal booking flow and uses synthetic fixtures only.
- End-to-end browser interaction and concurrent production booking behavior have not been established by these frontend tests.
- [`SUPABASE_FRONTEND_CONTRACT.md`](SUPABASE_FRONTEND_CONTRACT.md) and [`SUPABASE_INTEGRATION_PLAN.md`](SUPABASE_INTEGRATION_PLAN.md) still describe an earlier unconnected calendar state; they are stale for the current release candidate's adapter wiring.
