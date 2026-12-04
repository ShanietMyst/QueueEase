# Verified Facts for Thesis Preparation

This file separates repository-verifiable implementation facts from research claims that still require student evidence.

## Facts supported by the local project

- The project is named QueueEase and is a React 19/Vite web application.
- The active browser client is configured from `VITE_SUPABASE_URL` and `VITE_SUPABASE_PUBLISHABLE_KEY` and uses `@supabase/supabase-js`.
- Active authentication is email/password through Supabase Auth. Registration also collects a name and contact number. Mobile-number authentication is deferred and is not in the active login interface.
- The application source includes patient appointment calendar/availability, booking, appointment status and cancellation, queue views, notifications, and patient account settings.
- The application source includes administrator appointment decisions, schedule and queue management, patient-account views, reports, announcements, activity, and account settings. The system-settings backend design currently has no approved keys, so that operation is disabled by its local definition.
- The local SQL design uses PostgreSQL tables, RPC functions, RLS, and Auth profile triggers. Local migration files explicitly state that they have not necessarily been applied; hosted implementation is unverified.
- The local base schema defines `users`, `administrators`, `schedules`, `appointments`, `queue_records`, `activity_logs`, `notifications`, and `system_settings`.
- Development dependencies include Vite, ESLint, and Vitest. The documented Node requirement is 20.19+ or 22.12+.
- The repository retains PHP/MySQL files as inactive legacy material; the current frontend does not call those files.

## System objectives supported by implementation

The application is designed to let patients request appointments and monitor their status/queue information, while allowing administrators to manage appointment requests, schedules, and queue operations. These are system-purpose statements, not measured outcomes.

## Scope and limitations supported by source

- The active UI collects mobile numbers as patient contact details but does not currently authenticate with them.
- The UI and local SQL design depend on Supabase Auth, database objects, RPCs, grants, and RLS. Their current hosted state is not established by this repository review.
- The project includes automated unit tests, but no automated live integration or end-to-end workflow suite was identified.
- Current academic evidence contains no validated user study, respondent data, performance benchmark, or comparative result.

## Information required from the student

Before drafting final academic chapters, obtain and verify:

1. Official school, department, degree/program, required manuscript template, citation style, and approved chapter structure.
2. Official study title, author names, adviser/panel details, institution, and submission term/year.
3. The selected clinic/organization and the authorized description of its workflow and study setting.
4. Evidence for the problem statement, including approved sources, baseline process data, and any documented stakeholder needs. Do not use application marketing text as research evidence.
5. Research/development methodology, study design, dates, instruments, participant/respondent counts, inclusion criteria, consent/ethics approvals, and data-handling rules.
6. Acceptance criteria and validation protocol, plus actual test records or evaluator results if the paper claims system evaluation.
7. Which local migrations/functions were actually approved and applied to the intended Supabase project, with an authorized schema snapshot that contains no patient data or secrets.
8. Intended deployment environment, supported devices/browsers, operational owner, and confirmed project limitations.
9. Any required related literature and citation sources. No citations or research findings are invented in these documents.
