# QueueEase Defense Readiness

## Implementation status

The active React entry mounts src/ActiveApp.jsx, which selects Supabase-backed src/demo/LiveApp.jsx by default; browser demo mode is opt-in through VITE_QUEUEEASE_DATA_MODE=demo. Source code and local tests cover patient, staff, and administrator workflows, but source-level implementation and isolated tests do not establish live production end-to-end behavior. Database operations use SQL authorization and RLS definitions. Appointment approval does not generate a queue number; check-in is separate. Production check-in remains disabled, and the priority proof policy remains unset pending hospital approval. Queue priority uses the stored snapshot, with Senior/PWD ahead of Regular and FIFO within each group.

## Validation status

Fresh local verification on 2026-12-04:

- npm.cmd test: PASS, 17 files / 116 tests.
- npm.cmd run lint: PASS.
- npm.cmd run build -- --mode github-pages: PASS.
- Isolated SQL workflow suite: previously reported PASS; not rerun for this documentation pass. This exercises a disposable local database, not production.
- Browser-based end-to-end workflow and live patient booking/availability: NOT VERIFIED.
- Production facts supplied for this review identify selected project and migration/function state; they do not establish live booking, email delivery, or end-to-end workflow success.
- GitHub Pages deployment and production changes: NOT PERFORMED in this pass.

Frontend tests include fixtures and mocked adapter responses. They do not establish production authorization, persistence, current availability, email delivery, or a successful browser workflow. Use the operations runbook for migration-history and deployment cautions.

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
