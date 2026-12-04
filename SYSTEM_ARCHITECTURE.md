# QueueEase System Architecture

## Active application

The active Vite entry point (`src/main.jsx`) imports `src/demo/DemoApp.jsx`. That shell routes the Patient, Staff, Administrator, and Public Display demo experiences. Its browser-local sample data and role selection are frontend demonstrations, not production authentication or hospital records.

The patient booking page preserves its patient information, department/service controls, visit details, and compact calendar. The approved catalog and live availability backend are unavailable; controls and booking submission remain disabled. With no verified schedule response, dates fail closed as unavailable.

See [FRONTEND_ARCHITECTURE.md](FRONTEND_ARCHITECTURE.md) and [APPOINTMENT_CALENDAR_IMPLEMENTATION.md](APPOINTMENT_CALENDAR_IMPLEMENTATION.md).

## Retained code and fixtures

`src/App.jsx` remains in the worktree but is not active. Calendar behavior fixtures use clearly labeled synthetic records and are not hospital catalog or booking data. `backend/` PHP/MySQL files and migration drafts are inactive legacy material and were not modified as part of this portal recovery.

## Backend status

No Supabase calendar adapter is connected. Read-only API inspection returned HTTP 401; the hosted migration ledger, schema, catalog, RPCs, RLS policies, and capacity behavior remain unverified. No hosted data or migrations were changed.
