# QueueEase Defense Readiness

## Implementation status

The default React entry selects the Supabase-backed `LiveApp`. The active UI and local SQL chain cover patient registration/sign-in, catalog and published-calendar browsing, appointment booking/review/cancellation, assigned staff check-in and walk-ins, department queue operations, patient live queue tracking, hospital-wide administration, and a privacy-limited public display. A separate local demo can be enabled with `VITE_QUEUEEASE_DATA_MODE=demo`; it is not used as an automatic backend fallback.

Database authorization is implemented in SQL functions and RLS policies: patients act on their own records; staff operations check department assignment and permissions; administrator operations check the admin role; public projections return queue numbers and public department/service names only. Appointment approval is separate from check-in. Successful check-in stores the queue priority snapshot. Senior and PWD share priority over Regular with FIFO within each group. The proof policy stays unset pending hospital approval.

## Validation status

- `npm.cmd run build`: PASS; Vite emitted a bundle-size advisory for the JavaScript chunk.
- `npm.cmd run lint`: PASS.
- `npm.cmd test`: PASS, 11 files / 82 tests.
- `supabase/tests/run_local_workflow_tests.ps1`: BLOCKED; Docker Desktop's Linux engine was not running. The SQL migrations, RLS assertions, transition/failure cases, concurrency check, and security-definer audit have not been executed in this environment.
- Hosted Supabase migration status, schema, credentials, and workflows: NOT VERIFIED.
- Hosted migrations, GitHub push, and deployment: NOT PERFORMED.

The local source is implemented and frontend-validated. It is not yet a verified hosted system or a fully SQL-validated defense deployment. The user-provided hosted baseline (three recorded migrations and eight public tables) lacks the full catalog/history needed to identify exact missing objects. Use [the operations runbook](supabase/OPERATIONS.md) for the read-only preflight, then run the isolated SQL suite before considering deployment.

## Defense walkthrough

Use a configured staging project only after its migration history, policies, and test accounts have been verified. Do not use real patient information in a defense demonstration.

1. Register/sign in as a patient and show the database-derived account role.
2. Choose an active department and service. Show published dates, remaining capacity, and disabled/unpublished date states; submit an appointment request.
3. Sign in as an administrator, confirm or reject the request, and show that approval does not create a queue number.
4. Sign in as staff assigned to the appointment's department. Check in the confirmed appointment and show the generated queue number.
5. Use the department queue controls to call next and complete/skip a queue item. Explain Senior/PWD equal priority, FIFO within each group, and the priority snapshot captured at check-in.
6. Show the patient's own live queue (current serving, people ahead, status) and the public display's department/service queue numbers without names.
7. Show that an unassigned staff account and a patient cannot perform staff/admin actions. Use test accounts and the reviewed SQL suite, not a claim based only on hidden UI controls.

If a hosted staging environment is unavailable, use demo mode only for the visual walkthrough and clearly identify its browser-local data. Do not present the demo as proof of Supabase authorization or persistence.

## Project references

- [Frontend/backend integration checklist](QUEUEEASE_FRONTEND_BACKEND_CHECKLIST.md)
- [End-to-end workflow](QUEUEEASE_END_TO_END_WORKFLOW.md)
- [Defense demonstration guide](DEFENSE_DEMO_GUIDE.md)
- [Supabase operations and migration preflight](supabase/OPERATIONS.md)
