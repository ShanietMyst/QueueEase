# QueueEase Frontend Architecture

## Active application

`src/main.jsx` mounts `src/demo/DemoApp.jsx`. `DemoApp` routes demo actors to `PatientPortal`, `StaffPortal`, and `AdminPortal`; the public display is available as `#/display` or from the demo sign-in screen. The page navigation within each portal preserves their local dashboard, scheduling, appointment, queue, notification, profile, reporting, settings, and management sections. All records and role access belong to the browser-only demo and are not production authentication or hospital records.

The patient booking page retains the full form layout and compact calendar. Patient identity fields are shown from the selected demo account. Department/service choices and booking are disabled because the approved catalog and verified backend are unavailable. The calendar receives no schedules and fails closed.

## Calendar modules

- `src/lib/appointmentAvailability.js`: green/red/gray eligibility and capacity rules, plus a normalized availability/booking gateway contract.
- `unconfiguredAppointmentAvailability`: fail-closed placeholder; it does not return sample availability or accept bookings.
- `src/components/AppointmentCalendar.jsx`: compact patient-facing calendar with no local demo schedule fallback.
- `src/components/AppointmentCalendarPreview.jsx`: isolated test-fixture preview; its synthetic department/service/schedule options are explicitly labeled and are not part of normal booking.
- `src/lib/appointmentAvailability.test.js`: green/red/gray and gateway behavior tests using test fixtures only.
- `src/App.jsx`: retained older application implementation. It is not mounted by the current entry point and is left intact as local work.

## Backend boundary

`createAppointmentAvailabilityGateway(adapter)` separates UI from Supabase RPC names and response shapes. No Supabase calendar adapter is connected. The hosted schema, migration ledger, RLS, RPC signatures, and official catalog remain unverified. No database migration or hosted record was changed.

## Demo data

`src/demo/` is active as a frontend demo only. Sample departments, appointments, queues, and accounts must not be presented as real hospital data or production functionality.
