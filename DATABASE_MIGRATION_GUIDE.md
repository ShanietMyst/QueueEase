# Database Migration Guide

This guide describes the current local migration directory and verified production history facts supplied for QueueEase. It is not authorization to apply SQL. Preserve production users, appointments, queue records, and history. Do not use blanket supabase db push, migration repair, reset, or migration replay to bypass discrepancies.

## Current local migration directory

There are 17 ordered SQL files under supabase/migrations/. Inspect that directory and supabase/OPERATIONS.md for the complete filenames and dependency notes before any change. The invitation workflow SQL is locally named 20261203180000_queueease_admin_staff_invitation_workflow.sql; production records the corresponding reviewed workflow at 20261204051736. The hospital-wide admin queue migration is locally named/versioned 20261204060410 and is recorded as applied in production. The local 20261204100000 staff-inventory forward migration remains separate; do not infer its production status from its presence.

## Migration-history discrepancies and safe handling

- Production records remote-only historical version 20261203051949_queueease_admin_snapshot_staff_role_filter; its original SQL source has not been recovered. Do not fabricate a file, delete/revert its registry entry, or mark a substitute as that migration.
- Production records the invitation workflow as version 20261204051736; the local equivalent is named/versioned 20261203180000. Do not replay the local file as another migration without an approved, reviewed history reconciliation.
- Production also records 20261204060410 for the hospital-wide admin queue snapshot.
- A complete current remote/local version comparison has not been established by this document. Obtain an authorized read-only migration list and reconcile exact versions and names before considering any future SQL deployment.

The missing historical source is a migration-history/CLI deployment blocker until an authoritative artifact or approved reconciliation strategy exists. Do not use blanket push, --include-all, repair, reset, or direct registry edits as a shortcut. A frontend-only Pages build/deployment does not apply database migrations, but requires its own review and approval.

## Data preservation and verification

Before any approved database change, capture an authorized baseline of relevant object definitions, grants, RLS, constraints, and record identities/counts. Review one migration at a time, verify exact preconditions and preservation effects, and stop on any mismatch. Never replay an applied migration. The local SQL workflow suite runs against an isolated disposable database; its pass does not prove production migration parity or behavior.

The invitation workflow migration adds invitation-ledger and activation behavior and is tested locally in isolation. Production has `admin-invite-staff` deployed and ACTIVE at version 2 with JWT verification enabled; `login-with-mobile` is not deployed. Auth SMTP/template configuration and actual email delivery are unverified; successful email delivery and staff acceptance have not been tested end-to-end. See supabase/OPERATIONS.md for current cautions and verification queries.