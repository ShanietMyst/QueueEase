# Research Chapters 1–20: Consolidated Requirements Themes

This file preserves the themes and system implications supplied in the QueueEase implementation request. The thesis chapter text, citations, study results, and instructor remarks were not present in the workspace. The entries below are requirements mappings, not quotations or claims about research findings.

| Chapter | Consolidated theme | System requirement / implication |
|---|---|---|
| 1 | Patient journey | Model request through service completion; keep appointment and queue states separate. |
| 2 | Entrance, routing, registration | Support patient registration, authorized arrival verification, and routing to the correct service. |
| 3 | Assessment and consultation | Support outpatient appointments and consultation workflow without replacing clinical assessment or diagnosis. |
| 4 | Department operations | Support multiple departments, independent queues, and department monitoring. |
| 5 | Patient journey and QR models | Provide a clear staff-verified arrival workflow; QR is optional. |
| 6 | Queue calling | Call the next eligible patient and validate queue state transitions. |
| 7 | Roles and permissions | Support patients, staff, and administrators with role and department authorization. |
| 8 | System integration and architecture | Integrate the React client, Supabase Auth, PostgreSQL, and RPC operations. |
| 9 | Priority and urgent cases | Respect verified Senior Citizen/PWD policy; emergency triage remains with clinical personnel. |
| 10 | Skipped patients and no-show recovery | Support approved recovery actions and preserve queue action history. |
| 11 | Cancellation, rescheduling, walk-ins | Handle approved exceptions and authorized walk-ins when policy is defined. |
| 12 | Notifications | Notify patients about appointment and queue events. |
| 13 | Staff shifts and handover | Support operational continuity and handover where the approved workflow requires it. |
| 14 | Services and service requests | Organize services under departments and associate bookings/queues with the appropriate service. |
| 15 | QR automation | Treat QR as a future enhancement outside the current defense scope. |
| 16 | Administration and monitoring | Provide hospital-wide monitoring and operational summaries/reports. |
| 17 | Security and reliability | Enforce authentication, authorization, RLS, privacy, and audit logging. |
| 18 | Complete workflow simulation | Verify the patient-to-queue workflow end to end. |
| 19 | Requirements consolidation | Maintain a unified functional and nonfunctional requirements list. |
| 20 | Existing-system inventory | Compare the original system with the delivered implementation and document gaps. |

For implementation evidence and verification status, see [REQUIREMENTS_TRACEABILITY.md](REQUIREMENTS_TRACEABILITY.md). No feature is marked verified solely because a page or migration exists.
