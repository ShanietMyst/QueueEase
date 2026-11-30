# QueueEase Functional and Non-Functional Requirements

These requirements describe behavior visible in the local frontend and its local SQL design. Backend-dependent requirements must be checked against the intended Supabase project before they are described as operational.

## Patient requirements

- **PAT-01 Registration:** A visitor can submit a full name, email address, mobile contact number, and password to Supabase Auth. Account creation depends on Auth configuration and the profile-creation trigger.
- **PAT-02 Login:** A user can sign in with email and password. Mobile-number login is deferred and is not offered by the active interface.
- **PAT-03 Availability:** A signed-in patient can view dates and time slots returned by the availability RPC and select an available slot.
- **PAT-04 Booking:** A patient can submit a request with appointment purpose and optional notes. The local booking function checks schedule availability and capacity and records an in-app notification/activity event.
- **PAT-05 Appointment history:** A patient can view their appointment status and associated queue number when available.
- **PAT-06 Cancellation:** A patient can request cancellation of an eligible appointment. The local RPC design rejects cancellation after the appointment is no longer eligible or is being served.
- **PAT-07 Queue and notifications:** A patient can view queue information and recipient-scoped in-app notifications and mark notifications read.
- **PAT-08 Account settings:** A patient can update profile name/contact information and change the Auth password after confirming the current password.

## Administrator requirements

- **ADM-01 Authorization:** Administrative screens and server operations require an authenticated administrator. The local schema design checks administrator role and administrator membership/activity.
- **ADM-02 Dashboard and appointments:** An administrator can view appointment summaries and requests, then approve or reject pending requests.
- **ADM-03 Schedules:** An administrator can add or update a schedule's date, time slot, capacity, and availability state.
- **ADM-04 Queue:** An administrator can inspect queue records and change queue status, skip the current queue, or advance service.
- **ADM-05 Patient accounts:** An administrator can view patient summaries and activate/deactivate application access through an RPC.
- **ADM-06 Announcements and activity:** The UI provides announcement and activity views. Publishing is backed by a locally defined RPC; live availability is unverified.
- **ADM-07 Reports/settings:** The UI displays appointment counts/reports. The local admin-settings migration has an empty allow-list, so settings reads/writes are intentionally unavailable until approved keys and validators exist.

## Non-functional requirements

- **Security:** Use Supabase Auth and a publishable browser key; do not ship service-role secrets to the client. Enforce data access with server-side authorization and RLS as specified by the approved database schema.
- **Data integrity:** Booking and queue operations should be performed by the server-side RPCs, which contain capacity checks, locking, and status validation in the local SQL design.
- **Privacy:** Patient reads should be scoped to the account owner; administrative data access should be restricted to authorized administrators. These controls require live policy verification.
- **Usability:** The frontend provides date/time availability selection, status indicators, and patient/admin navigation. Usability outcomes have not been measured.
- **Time handling:** Shared date/formatting helpers and the local SQL design use the `Asia/Manila` business timezone for relevant operations.
- **Compatibility:** The project README specifies Node.js 20.19+ or 22.12+ and a modern browser for local development.
- **Reliability:** An availability list is advisory; booking must re-check capacity server-side to handle concurrent requests. This guarantee is part of the local SQL design, not a live verification result.

## Deferred and unavailable capabilities

Mobile-number authentication is deferred. Contact numbers remain part of registration/profile data. The system-settings UI has no approved setting keys in the local backend definition and is intentionally non-operational. Features present only in staged SQL drafts must not be represented as deployed.
