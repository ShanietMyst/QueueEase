# QueueEase System Workflows

The sequences below are reconstructed from the active frontend and local SQL definitions. They have not been exercised against a hosted Supabase project in this documentation task.

## Registration and email/password login

1. A visitor opens the registration form and provides name, email, contact number, and password.
2. The frontend submits the email/password to Supabase Auth and sends name/contact values as user metadata.
3. The local initial SQL migration defines an Auth-user trigger that creates the corresponding `public.users` profile. Email confirmation/session behavior depends on Supabase Auth configuration.
4. The application returns to the login form after successful signup handling.
5. Login calls `signInWithPassword` with the normalized email and password. Mobile-number login is deferred.
6. On Auth state change, the frontend reads the application profile. Admin access additionally depends on the administrator profile/membership checks. Protected screens load only after the app profile is accepted.

## Appointment booking

1. A signed-in patient opens booking. The calendar loads availability through `get_available_slots`.
2. The patient chooses a date and an available slot, enters purpose and optional notes, and submits.
3. The frontend calls `book_appointment` with date, time slot, purpose, and notes.
4. The local SQL design re-checks schedule availability and capacity while locking the schedule row, then creates a Pending appointment and a notification/activity record.
5. The frontend displays success and refreshes the patient's appointment, queue, and notification data.

The client availability result is advisory; the server-side booking RPC is intended to make the authoritative capacity check.

## Appointment approval or rejection

1. An administrator opens pending appointment requests.
2. The frontend calls `admin_decide_appointment` with the appointment ID and `Confirmed` or `Rejected`.
3. In the local SQL design, confirming allocates a General queue number and records the decision; either outcome creates a patient notification and activity event.
4. The admin data, queue, and notification views refresh.

## Appointment cancellation

1. A patient selects an eligible appointment and confirms the cancellation prompt.
2. The frontend calls `cancel_appointment` with the appointment ID.
3. The local SQL design checks ownership and status, disallows cancellation while being served, marks the appointment cancelled, and cancels a waiting queue record if present.
4. The patient appointment, queue, and notification views refresh.

## Queue management

- The patient dashboard and queue screen request `public_queue_snapshot` and display the user's queue position plus current public serving/waiting information returned by that RPC.
- The admin queue screen reads the day's General queue and related appointment display details. Actions call `admin_set_queue_status`, `admin_skip_current_queue`, or `admin_advance_queue`.
- The local SQL design ties queue records to appointments and records status changes through trusted RPCs. Service-specific queue drafts are not assumed active.

## Schedule management

The administrator schedule screen lists schedules and submits date, time, capacity, and availability changes through `admin_upsert_schedule`. Patient booking displays the schedule data returned by the availability RPC. No live schedule was read or modified for this documentation.

## Notifications and activity

The app reads in-app notifications for the signed-in recipient and marks selected/all unread notifications as read. Administrator activity uses a bounded activity-log read. The local SQL describes recipient/admin RLS and helper-generated activity/notification records; hosted policy/function behavior is unverified.
