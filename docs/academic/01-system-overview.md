# QueueEase System Overview

## System name and purpose

QueueEase is a browser-based appointment and queue-management application. Its stated purpose is to help patients request appointments, follow their appointment status and queue position, and help administrators manage schedules, appointment decisions, and queues.

## Problem addressed

The implemented workflows address the coordination tasks represented in the application: selecting an available appointment time, submitting a request for approval, receiving status updates, and viewing queue progress. The repository does not contain a needs assessment or measured evidence that quantifies the problem or the system's effect. Such claims require student research evidence.

## Target users

- **Patients:** register with an email address and password, provide contact information, request and manage appointments, and view queue and notification information.
- **Administrators:** access administrative appointment, schedule, queue, patient-account, reporting, announcement, activity, and account screens. Database authorization is intended to require both an administrator profile role and an active administrator record.

The UI calls ordinary accounts “patients”; the local schema uses the role value `user` for these accounts.

## Scope

The frontend includes account registration and email/password login, appointment calendar and request flows, cancellation, status and queue displays, notifications, patient profile settings, and administrator screens. This is an application scope statement based on local source code. It does not establish that the hosted backend currently supports every screen.

QueueEase is not documented as a clinical decision, diagnosis, medical-record, payment, SMS, or email-notification delivery system. The local schema describes in-app notifications; no external messaging integration was found in the active frontend.

## Major features

- Email/password account registration and authentication through Supabase Auth.
- Patient appointment availability, booking, appointment history, and eligible cancellation.
- Administrator appointment approval or rejection, schedule management, and queue controls.
- Patient and public queue snapshots, in-app notifications, profile/password settings, and administrative activity/report screens.
- Responsive React interface built with Vite.

## Implementation status caveat

The local Supabase SQL files include explicit review-only/unapplied notices, and the repository does not prove which definitions exist in the hosted project. The workflows above are therefore described as source-level capabilities and design dependencies, not verified live services. Mobile-number login is deferred; mobile numbers remain contact data.
