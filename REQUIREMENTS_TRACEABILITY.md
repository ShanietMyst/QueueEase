# Requirements Traceability

This is the overall integrated-system matrix carried forward from the earlier assessment. The new frontend-only phase implements many workflows against a shared browser demo; consult [FRONTEND_FEATURE_INVENTORY.md](FRONTEND_FEATURE_INVENTORY.md) for current frontend status. Statuses below focus on the integrated/hosted system: local demo behavior does not satisfy backend persistence, real authentication, or RLS. No hosted migration was applied or verified.

| Chapter | Requirement | Existing implementation | Gap | Target behavior | Implemented component / DB support | Test case | Status |
|---|---|---|---|---|---|---|---|
| 1 | Patient journey; appointment and queue states separate | Patient booking, appointment list, queue view; local approval/check-in migration | Check-in migration is unapplied; lifecycle integration unverified | Approval does not admit; check-in does | `src/App.jsx`; local SQL migration | Confirm then assert no queue; check in and assert one queue | PARTIALLY IMPLEMENTED; NOT INTEGRATION-TESTED |
| 2 | Registration, arrival verification, routing | Supabase Auth; admin appointment check-in UI in local source | No verified department/service routing | Authorized arrival routes to selected service | Auth/profile and local check-in RPC | Valid/invalid appointment check-in | PARTIALLY IMPLEMENTED |
| 3 | Outpatient appointments; no clinical diagnosis replacement | Appointment request/review | Service association absent | Appointment linked to service without clinical recordkeeping | `appointments`, `schedules`; no service table in active schema | Appointment lifecycle | PARTIALLY IMPLEMENTED |
| 4 | Multiple independent department queues | Single `General` queue | Department tables and controls absent | Independent authorized department queues | `queue_records` only; no department DB support | Two departments advance independently | NOT IMPLEMENTED |
| 5 | Clear arrival; QR optional | Admin check-in path prepared locally | Not deployed; one queue only | Staff-verified check-in without QR | Local check-in SQL/UI | Admission requires authorized check-in | PARTIALLY IMPLEMENTED |
| 6 | Call next; valid transitions | Existing admin Next, skip and queue status RPCs | Integration unverified; recall/no-show lifecycle absent | Backend validates every transition and logs it | Initial migration queue RPCs | Next, skip, complete, invalid transition | IMPLEMENTED IN SOURCE; DB UNVERIFIED |
| 7 | Patient, staff, admin roles and permissions | Patient/admin roles and admin records | Staff role and department assignment absent | Database-enforced role and department authorization | Initial migration RLS/RPC checks | Cross-role and cross-department denial | PARTIALLY IMPLEMENTED |
| 8 | React/Supabase integration | React 19, Vite, Supabase Auth/PostgREST/RPC client | Hosted schema and migration ledger not available | Verified deployed API/schema matches client | `src/lib/supabase.js`, SQL migrations | Run real workflow against verified project | IMPLEMENTED LOCALLY; HOSTED STATE UNVERIFIED |
| 9 | Verified Senior Citizen/PWD priority; clinical emergency triage | No approved priority ordering in active workflow | Policy not verified | Apply only approved policy; snapshot priority at admission | No active DB implementation | Policy-backed ordering test | NOT IMPLEMENTED; POLICY EVIDENCE REQUIRED |
| 10 | Skip/no-show recovery and history | Skip action and activity log source | Recall/requeue/no-show policy not implemented | Audited recovery transitions | Existing queue RPCs/activity log | Skip and approved recovery test | PARTIALLY IMPLEMENTED |
| 11 | Cancellation/rescheduling/walk-ins | Patient cancel; local drafts mention walk-ins | Reschedule and authorized walk-in are not active | Validated exceptions with audit history | Existing cancel RPC; no verified walk-in flow | Cancellation and duplicate/invalid arrival | PARTIALLY IMPLEMENTED |
| 12 | Appointment and queue notifications | Notification table, RPC writes, UI | Hosted behavior unverified; event coverage needs integration checks | Idempotent patient notifications for lifecycle events | `notifications`, private helper, UI | Each event once; patient isolation | IMPLEMENTED IN SOURCE; DB UNVERIFIED |
| 13 | Shift and handover continuity | No staff operations | Staff and handover model absent | Handover where approved workflow requires it | No DB/UI support | Authorized handover audit test | NOT IMPLEMENTED |
| 14 | Services under departments | Appointment purpose is free text | Service catalog and references absent | Appointment/queue linked to service and department | No active service tables | Prevent inactive service booking | NOT IMPLEMENTED |
| 15 | QR out of current scope | Core flow has no QR dependency | None for defense scope | Staff check-in works without QR | Existing/local check-in flow | Verify no QR required | OPTIONAL / FUTURE |
| 16 | Hospital-wide monitoring and reports | Admin dashboard, reports for current schema | Aggregation limited to General queue | Actual per-department counts and drilldown | Existing admin RPC; no departments | Compare aggregates to records across departments | PARTIALLY IMPLEMENTED |
| 17 | RLS, privacy, audit, reliability | Initial migration includes RLS/RPC checks/activity log | Hosted policies and new local functions unverified | Enforce all access in DB; append-only audit | Initial schema and local migrations | Role/RLS matrix and immutable history checks | PARTIALLY IMPLEMENTED; HOSTED UNVERIFIED |
| 18 | Full workflow simulation | Unit tests for calendar and Manila date helper | No actual database integration evidence | Test patient-to-service lifecycle end to end | `npm.cmd test`; SQL source | Register/book/approve/check-in/call/complete | PARTIALLY IMPLEMENTED |
| 19 | Consolidated requirements | This matrix and feature inventory | Original thesis chapters unavailable | Link each requirement to implementation and test evidence | This file; `RESEARCH_CHAPTERS_1_TO_20.md` | Review evidence/status per requirement | IMPLEMENTED AS DOCUMENTATION |
| 20 | Existing-system inventory | Existing React app and SQL history reviewed | Hosted schema not inspected | Compare baseline and final deployed system | `SYSTEM_FEATURE_INVENTORY.md`, architecture doc | Compare deployed state after verified connection | PARTIALLY IMPLEMENTED |

## Cross-cutting acceptance requirements

| Requirement | Evidence | Verification status |
|---|---|---|
| Calendar availability colors/capacity and appointment capacity rules | `src/lib/bookingCalendar.js`, local booking calendar migration, Vitest | Local helper behavior tested; hosted capacity/concurrency NOT VERIFIED |
| Booking period close preserves appointments | Local booking calendar migration | Source reviewed; hosted test NOT RUN |
| Department-specific staff authorization | No active staff/department schema | NOT IMPLEMENTED |
| Public multi-department display without private data | Current public snapshot is single General queue | PARTIAL; no multi-department UI or live verification |
| Demo accounts and sample data | No verified seeded demo data or safe credentials in source | NOT IMPLEMENTED |
| Full reports from real deployed records | Existing schema reports only | PARTIAL; hosted query results unavailable |

## Verification evidence and limitations

- Local checks: `npm.cmd test` passed 25 tests across 6 files; `npm.cmd run lint` passed; `npm.cmd run build` passed with a Vite advisory for the 532.75 kB main JavaScript chunk.
- The configured Supabase URL reference matched `thwuxazrlrkcfjjvozab`. This confirms only the local URL target, not that usable credentials connect to that project.
- No hosted schema/history inspection, backup, migration application, seeded demo data, or integration test occurred. The Supabase CLI/database connection was unavailable.
- Existing local edits were present before this work and were preserved. No PHP/MySQL legacy files were edited.
