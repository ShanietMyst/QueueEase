# Database Migration Guide

**No migration was applied to the live Supabase project.** Do not run a blanket production push.

## Local migration sequence

1. Inspect hosted `supabase_migrations.schema_migrations`, schema objects, function signatures, grants, and RLS policies read-only.
2. Reconcile the initial QueueEase schema and Phase B user-operation migrations with the hosted database. The Phase 1 calendar migration explicitly requires `get_available_slots(date)`, `book_appointment(date,text,text,text)`, and `admin_upsert_schedule(date,text,integer,boolean)`.
3. Review `supabase/migrations/20261202120000_queueease_patient_booking_calendar.sql`. It adds the `is_published` schedule field and `booking_periods` table; it preserves existing schedule/appointment rows and defaults existing/new schedules to unpublished.
4. Review `supabase/migrations/20261202130000_queueease_checkin_manila_time.sql`. It updates business-day calculation, removes queue creation from appointment decisions, and adds an admin-only same-day check-in RPC.
5. Apply only to a disposable/non-production Supabase project after the SQL has been reviewed. Run migration-specific integration tests there.

## Compatibility and recovery notes

- The check-in migration depends on the initial schema and Phase 1 migration. It must not be applied if hosted signatures or objects differ without reconciliation.
- Existing approved appointments are not automatically assigned a queue number by the new approval function. Existing historical queue rows remain untouched.
- `appointment_id` is already unique in `queue_records`; this supports duplicate admission prevention. The new RPC also locks the queue day before generating a number.
- `private.queueease_today()` previously used Asia/Taipei. The new definition uses Asia/Manila; this affects later RPC business-date checks, not stored timestamps.
- The migration only supports `General`, matching the active schema. It does not add staff or department authorization.
- Rollback should be performed only by a DBA after backup and review. Reverting the approval RPC to its previous body would restore the unwanted approval-time queue creation; prefer forward correction over casual rollback.
