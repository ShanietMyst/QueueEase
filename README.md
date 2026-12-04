# QueueEase

QueueEase is a React 19 and Vite application for outpatient appointments and department queues. `src/main.jsx` mounts `src/ActiveApp.jsx`, which runs the Supabase-backed `LiveApp` by default. Set `VITE_QUEUEEASE_DATA_MODE=demo` only to opt into the explicitly local browser demo. The live app never falls back to demo data when the backend is unavailable.

## Local development

Configure the Supabase project URL and publishable key in the local Vite environment, then run:

```powershell
npm.cmd ci
npm.cmd run dev
```

The browser uses only the Supabase publishable key. Keep database passwords, service-role keys, and other privileged credentials out of Vite variables and frontend code. If no Supabase configuration is present, the live app disables sign-in and workflows.

## Portals and workflow

- **Patient:** Auth registration/sign-in, active department/service catalog, published calendar and capacity, appointment requests/history/cancellation, notifications, personal live queue.
- **Staff:** Active assigned departments, confirmed appointment check-in, regular-priority walk-ins, and permission-scoped queue actions.
- **Administrator:** Appointment review, department/service/schedule/booking-period management, staff roles and assignments, check-in settings, hospital-wide queue monitor, announcements, account settings, and activity history.
- **Public display:** Department/service queue numbers only, refreshed by polling; it does not display patient identities.

Queue entry is created only by authorized check-in. Senior and PWD have equal priority over Regular; FIFO applies within each priority group. Priority verification is disabled until the hospital supplies an approved policy. There is no online payment workflow; QR is outside the required scope.

See [the integration checklist](QUEUEEASE_FRONTEND_BACKEND_CHECKLIST.md), [Supabase operations runbook](supabase/OPERATIONS.md), and [defense readiness](DEFENSE_READINESS.md) for the exact RPC map, migration sequence, verified limits, and pre-deployment checks.

## Checks

```powershell
npm.cmd run lint
npm.cmd run build
npm.cmd test
powershell -NoProfile -ExecutionPolicy Bypass -File .\supabase\tests\run_local_workflow_tests.ps1
```

For a GitHub Pages build artifact without deploying, use `npm.cmd run build -- --mode github-pages`.

The SQL workflow command requires Docker Desktop's Linux engine. Build and unit test success do not prove hosted migration status or RLS behavior. The local SQL suite must complete before representing the database workflow as validated.

The `backend/` PHP/MySQL files are legacy material, not used by the active React app. Do not migrate, remove, or deploy them as part of the Supabase workflow.
