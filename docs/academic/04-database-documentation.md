# QueueEase Database Documentation

## Evidence and limits

The descriptions below are transcribed from the local initial schema migration (`supabase/migrations/20261115154936_queueease_initial_schema.sql`) and the locally stored Phase B/admin migration files. The initial schema states that it has not been run against Supabase. The repository does not contain a verified hosted catalog snapshot, so this is documentation of the local SQL design, not confirmation of the current hosted database. The Phase B/admin migration files also require review; do not infer that their definitions are live.

The base schema defines eight application tables in `public`. Auth identities are held in Supabase's `auth.users`, outside this application schema. Status fields are text with check constraints in the local definitions; no PostgreSQL enum types are created by the base migration.

## Tables and columns in the local base schema

### `public.users`

| Column | Local definition and purpose |
|---|---|
| `id` | UUID primary key; references `auth.users(id)` with `ON DELETE CASCADE`. |
| `full_name` | `varchar(150) NOT NULL`; profile/display name. |
| `email` | `varchar(190) NOT NULL UNIQUE`; profile email. |
| `contact_number` | `varchar(30) NOT NULL`; patient contact information. |
| `role` | `text NOT NULL DEFAULT 'user'`; check permits `user` or `admin`. |
| `is_active` | `boolean NOT NULL DEFAULT true`; QueueEase application access state. |
| `created_at`, `updated_at` | `timestamptz NOT NULL DEFAULT now()`; profile timestamps. |

The normalized contact column used by the deferred mobile-login function is **not** in this base table definition; it appears only in `phase_b_mobile_login_prerequisites_review_only.sql`, which is explicitly review-only.

### `public.administrators`

| Column | Local definition and purpose |
|---|---|
| `id` | UUID primary key and FK to `public.users(id)` with `ON DELETE CASCADE`. |
| `is_active` | `boolean NOT NULL DEFAULT true`. |
| `created_at` | `timestamptz NOT NULL DEFAULT now()`. |

### `public.schedules`

| Column | Local definition and purpose |
|---|---|
| `id` | Identity `bigint` primary key. |
| `service_date` | `date NOT NULL`; date used by the booking flow. |
| `time_slot` | `varchar(80) NOT NULL`. |
| `capacity` | `integer NOT NULL`, constrained to 1–500. |
| `is_available` | `boolean NOT NULL DEFAULT true`. |
| `schedule_date` | Nullable legacy/compatibility date column. |
| `start_time`, `end_time` | Nullable time columns. |
| `created_at` | `timestamptz NOT NULL DEFAULT now()`. |

The local schema has a unique constraint on `(service_date, time_slot)` and an index on `(is_available, service_date)`.

### `public.appointments`

| Column | Local definition and purpose |
|---|---|
| `id` | Identity `bigint` primary key. |
| `user_id` | Nullable UUID FK to `public.users(id)` with `ON DELETE SET NULL`. |
| `schedule_id` | Required `bigint` FK to `public.schedules(id)`. |
| `full_name` | `varchar(150) NOT NULL`; request-time name snapshot. |
| `contact_number` | `varchar(30) NOT NULL DEFAULT ''`; request-time contact snapshot. |
| `email` | `varchar(190) NOT NULL`; request-time email snapshot. |
| `purpose` | `text NOT NULL`. |
| `notes` | `varchar(1000) NOT NULL DEFAULT ''`. |
| `appointment_date` | Nullable `date`. |
| `time_slot` | Nullable `varchar(50)`. |
| `details` | Nullable `text`; the base booking RPC stores the purpose here as well. |
| `status` | `text NOT NULL DEFAULT 'Pending'`; check permits `Pending`, `Confirmed`, `Rejected`, `Completed`, `Cancelled`. |
| `created_at`, `updated_at` | `timestamptz NOT NULL DEFAULT now()`. |

The base schema indexes `(user_id, created_at)` and `(schedule_id, status)`.

### `public.queue_records`

| Column | Local definition and purpose |
|---|---|
| `id` | Identity `bigint` primary key. |
| `appointment_id` | Required unique `bigint` FK to `public.appointments(id)`. |
| `queue_number` | `varchar(20) NOT NULL`; display number. |
| `queue_number_int` | `integer NOT NULL`, constrained to be non-negative. |
| `service_date` | `date NOT NULL`. |
| `service_name` | `varchar(80) NOT NULL DEFAULT 'General'`. |
| `queue_date` | Nullable legacy/compatibility date column. |
| `status` | `text NOT NULL DEFAULT 'Waiting'`; check permits `Waiting`, `Serving`, `Completed`, `Skipped`, `Cancelled`. |
| `created_at`, `updated_at` | `timestamptz NOT NULL DEFAULT now()`. |

The local schema enforces unique `(service_date, service_name, queue_number_int)` and includes queue-order and legacy-number indexes.

### `public.activity_logs`

| Column | Local definition and purpose |
|---|---|
| `id` | Identity `bigint` primary key. |
| `actor_type` | `text NOT NULL`; check permits `user`, `administrator`, `system`. |
| `actor_id` | Nullable UUID; no FK is declared in this table definition. |
| `action` | `varchar(80) NOT NULL`. |
| `entity_type` | `varchar(40) NOT NULL`. |
| `entity_id` | Nullable `bigint`. |
| `details` | Nullable `jsonb`. |
| `created_at` | `timestamptz NOT NULL DEFAULT now()`. |

### `public.notifications`

| Column | Local definition and purpose |
|---|---|
| `id` | Identity `bigint` primary key. |
| `user_id` | Nullable UUID FK to `public.users(id)` with `ON DELETE SET NULL`. |
| `recipient_role` | `text NOT NULL DEFAULT 'user'`; check permits `user` or `admin`. |
| `category` | `text NOT NULL DEFAULT 'system'`; check permits `appointments`, `queue_updates`, `announcements`, `system`. |
| `title` | `varchar(120) NOT NULL`. |
| `message` | `text NOT NULL`. |
| `event_key` | Nullable `varchar(190) UNIQUE`, used for event deduplication in the local design. |
| `is_read` | `boolean NOT NULL DEFAULT false`. |
| `created_at` | `timestamptz NOT NULL DEFAULT now()`. |

### `public.system_settings`

| Column | Local definition and purpose |
|---|---|
| `id` | Identity `integer` primary key. |
| `setting_name` | `varchar(100) NOT NULL UNIQUE`. |
| `setting_value` | `varchar(255) NOT NULL DEFAULT ''`. |

The local admin-operations SQL defines an empty setting-key allow-list. It therefore does not establish any active operational setting or a usable settings-update workflow.

## Relationships in the local base schema

- `public.users.id` references `auth.users.id`.
- `public.administrators.id` references `public.users.id`.
- `public.appointments.user_id` references `public.users.id`; `schedule_id` references `public.schedules.id`.
- `public.queue_records.appointment_id` references `public.appointments.id`.
- `public.notifications.user_id` references `public.users.id`.
- `activity_logs.actor_id` is not declared as a foreign key in the local base definition.

## RPC functions defined in local SQL

The following public RPC signatures are defined across the local base and related migration files. Their deployment is not confirmed:

- Patient/queue: `book_appointment(date, text, text, text)`, `cancel_appointment(bigint)`, `get_available_slots(date)`, `public_queue_snapshot()`.
- Profile: `update_queueease_profile(text, text)` (Phase B file).
- Appointment/schedule/queue administration: `admin_decide_appointment(bigint, text)`, `admin_upsert_schedule(date, text, integer, boolean)`, `admin_set_queue_status(bigint, text)`, `admin_skip_current_queue()`, `admin_advance_queue()`.
- Account/announcement administration: `admin_publish_announcement(text, text)`, `admin_set_user_active(uuid, boolean)`, `admin_set_administrator(uuid, boolean)`.
- Admin reporting: `admin_dashboard_summary()`, `admin_patient_list()`, `admin_list_system_settings()`, `admin_update_system_setting(text, text)` (admin-operations migration file).

Private helpers in the local base include administrator/active-user checks, Manila date and queue-number helpers, notification/activity writers, Auth profile triggers, and timestamp/history triggers. Do not describe local SQL in `supabase/drafts/` as the deployed database. Some drafts define additional service-catalog, booking-period, check-in, reporting, and mobile-normalization objects; those are staged designs and are not included in the base-table list above.

## RLS and access-control design

The base migration enables RLS on all eight listed `public` tables. Its policies describe self/admin profile reads and updates; admin-only administrator and activity reads; available schedule reads; owner/admin appointment reads; owner/admin queue reads; recipient-scoped notification reads/updates; and admin-only settings reads. Its authenticated write RPCs are granted individually and perform their own identity, role, or ownership checks. These are local SQL design statements only. The hosted project's current RLS, grants, function owners, and definitions require a read-only catalog audit.
