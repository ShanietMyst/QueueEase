# Defense Demonstration Guide

The default frontend is Supabase-backed. Run the walkthrough against a configured staging project only after the [operations preflight](supabase/OPERATIONS.md), local SQL workflow tests, and test-account permissions are verified. Never show real patient data. If staging is not ready, use the explicitly labeled `VITE_QUEUEEASE_DATA_MODE=demo` build for visual navigation only and state that its data is browser-local.

## Suggested staging walkthrough

1. Open the public display at `#/display`. Show department/service names, current serving and waiting numbers, and the absence of patient identities.
2. Register/sign in as a patient. Show that role and account profile come from Supabase Auth and the `users` profile, not a role selector.
3. Browse the active department/service catalog. Open the booking calendar and explain: selectable green dates have remaining capacity; red dates are published but full or disabled; gray dates are unpublished, closed, or unavailable. Show remaining capacity and submit a request.
4. In the administrator portal, review the pending appointment and confirm it. Explain that confirmation does not create a queue record. Show the department/service management, schedule publication, booking-period, staff assignment, and check-in setting controls.
5. In the matching assigned staff portal, check in the confirmed appointment. Show that an unauthorized department account cannot check it in. Register a walk-in and note that it receives Regular priority.
6. Advance the department queue. Explain that verified Senior and PWD have equal priority over Regular, FIFO applies within each priority group, and the priority value is snapshotted at check-in. Complete or skip a serving patient and show the database status update.
7. Return to the patient portal. Show the patient's own queue number, current serving number, people ahead, and status. Explain that this view refreshes every five seconds.
8. Return to the public display and show the updated queue numbers. Explain its ten-second polling interval and public field allowlist.
9. Show recent administrator activity and explain that database functions enforce roles, ownership, department assignments, capacity, and queue transitions.

Use approved test accounts for each role. Do not create a first administrator from the browser; first-admin provisioning is described in the operations runbook. Do not configure Senior/PWD proof requirements without a hospital-approved policy. No online payment or QR workflow is part of this defense scope.

## If hosted validation is incomplete

Do not describe the staging sequence as a completed live workflow. Demonstrate the visual experience in demo mode, clearly label its sample records as fictitious/local, and explain that hosted migration and SQL validation are still pending. The [readiness report](DEFENSE_READINESS.md) records the checks that have actually run.
