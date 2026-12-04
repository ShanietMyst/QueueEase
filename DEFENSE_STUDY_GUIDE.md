# Defense Study Guide

## Purpose and boundaries

QueueEase is an outpatient appointment and queue coordination application. It is not an EMR, clinical decision system, payment processor, or replacement for staff judgment.

## Roles in the current schema

- Patient: uses Supabase Auth, submits appointment requests, views their own appointment/queue records, and receives notifications.
- Administrator: reviews appointments, manages schedules/booking periods, monitors the single General queue, and uses administrative reporting and account tools.
- Department staff: not represented by the active role and assignment schema.

## Core workflow

The local prepared workflow is request → administrator approval/rejection → patient arrives → administrator verifies and checks in → queue record is created → Next advances service → completion/notification/history. Queue numbers must not be assigned during approval.

## Database and security

The original schema has eight core tables: `users`, `administrators`, `schedules`, `appointments`, `queue_records`, `activity_logs`, `notifications`, and `system_settings`. The Phase 1 booking controls add `booking_periods`. RLS and narrow RPC grants protect writes. The local check-in RPC verifies active admin authority and appointment state. Review hosted migration state before claiming the hosted DB has this behavior.

## Queue and booking logic

Appointment capacity is computed independently from the queue. Pending, Confirmed, and Completed appointments consume booking capacity in the Phase 1 logic. A queue record belongs to an appointment and a queue number is generated only during check-in in the prepared migration. The existing Next operation is retained.

## Limitations and future work

The active schema supports a single General queue and admin-only operations. Department catalog, staff assignment, priority policy, public multi-department display, and approved skipped-patient recovery are not implemented. QR scanning is optional future work. Confirm department and priority policies with the instructor/hospital before adding them.
