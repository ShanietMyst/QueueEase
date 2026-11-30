-- REVIEW-ONLY DRAFT: normalized Philippine mobile numbers for QueueEase login.
-- DEFERRED: mobile-number login is not part of the active frontend.
-- NOT an applied migration. Do not run this entire file.
--
-- The local migration files are design artifacts, not proof of the hosted
-- Supabase schema. Run the read-only hosted preflight queries first and compare
-- the results with the assumptions below. Pause if the live definitions differ.
--
-- This draft does not resolve duplicate numbers, update profile values, delete
-- or merge accounts, change Auth identities, or alter appointment/queue/
-- notification data. It does not change RLS policies or existing foreign keys.
-- Review each phase and obtain explicit approval before running any DDL.
--
-- Local references inspected:
--   supabase/migrations/20261115154936_queueease_initial_schema.sql
--   supabase/migrations/20261116013759_queueease_phase_b_user_operations.sql
--   supabase/functions/_shared/normalizePhilippineMobile.js
--   supabase/functions/_shared/normalizePhilippineMobile.test.js

-- =============================================================================
-- 0. READ-ONLY HOSTED SCHEMA PREFLIGHT
-- Run privately in the Supabase SQL Editor. Do not proceed unless the live
-- definitions of public.users and the named functions/triggers have been
-- reviewed. These queries are not a substitute for checking migration history.
-- Require UTF8 server encoding before applying any DDL in this draft.
-- =============================================================================

-- Do not apply DDL unless utf8_required_before_ddl is true.
select
  current_setting('server_encoding') as server_encoding,
  current_setting('server_encoding') = 'UTF8' as utf8_required_before_ddl;

-- Current users columns, including any pre-existing normalized field.
select
  column_name,
  data_type,
  is_nullable,
  character_maximum_length,
  is_generated,
  generation_expression
from information_schema.columns
where table_schema = 'public'
  and table_name = 'users'
order by ordinal_position;

-- Constraints and indexes on public.users.
select
  con.conname,
  con.contype,
  pg_catalog.pg_get_constraintdef(con.oid) as definition
from pg_catalog.pg_constraint as con
join pg_catalog.pg_class as rel on rel.oid = con.conrelid
join pg_catalog.pg_namespace as ns on ns.oid = rel.relnamespace
where ns.nspname = 'public'
  and rel.relname = 'users'
order by con.conname;

select indexname, indexdef
from pg_catalog.pg_indexes
where schemaname = 'public'
  and tablename = 'users'
order by indexname;

-- Triggers on public.users and auth.users (the latter requires sufficient
-- Dashboard SQL Editor privileges to inspect).
select
  ns.nspname as table_schema,
  rel.relname as table_name,
  trigger_row.tgname,
  pg_catalog.pg_get_triggerdef(trigger_row.oid, true) as definition
from pg_catalog.pg_trigger as trigger_row
join pg_catalog.pg_class as rel on rel.oid = trigger_row.tgrelid
join pg_catalog.pg_namespace as ns on ns.oid = rel.relnamespace
where not trigger_row.tgisinternal
  and ((ns.nspname = 'public' and rel.relname = 'users')
    or (ns.nspname = 'auth' and rel.relname = 'users'))
order by ns.nspname, trigger_row.tgname;

-- Exact live definitions for the profile creation and profile update functions.
select
  ns.nspname as function_schema,
  proc.proname,
  pg_catalog.pg_get_function_identity_arguments(proc.oid) as arguments,
  pg_catalog.pg_get_functiondef(proc.oid) as definition
from pg_catalog.pg_proc as proc
join pg_catalog.pg_namespace as ns on ns.oid = proc.pronamespace
where (ns.nspname = 'public' and proc.proname in (
    'handle_queueease_auth_user_created',
    'update_queueease_profile'
  ))
   or (ns.nspname = 'private'
       and proc.proname = 'normalize_queueease_ph_mobile')
order by proc.proname, arguments;

-- Current users RLS state and policies; this draft must leave them unchanged.
select
  rel.relrowsecurity as rls_enabled,
  rel.relforcerowsecurity as rls_forced
from pg_catalog.pg_class as rel
join pg_catalog.pg_namespace as ns on ns.oid = rel.relnamespace
where ns.nspname = 'public'
  and rel.relname = 'users';

select schemaname, tablename, policyname, permissive, roles, cmd, qual, with_check
from pg_catalog.pg_policies
where schemaname = 'public'
  and tablename = 'users'
order by policyname;

-- =============================================================================
-- 1. READ-ONLY PRE-MIGRATION INVALID-NUMBER DETECTION
-- The expression below mirrors the current JS helper: remove ECMAScript
-- whitespace, parentheses, dots, and hyphens; accept only the supported
-- Philippine mobile forms; return canonical E.164 (+639XXXXXXXXX).
-- Unsupported values return NULL.
-- Output is limited to profile ID, name, and a masked value.
-- =============================================================================

with compacted as (
  select
    id,
    full_name,
    pg_catalog.translate(
      contact_number,
      U&' \0009\000A\000B\000C\000D\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000\FEFF().-',
      ''
    ) as compact
  from public.users
),
normalized as (
  select
    id,
    full_name,
    compact,
    case
      when compact collate pg_catalog."C" ~ '^09[0123456789]{9}$' then '+63' || pg_catalog.substr(compact, 2)
      when compact collate pg_catalog."C" ~ '^9[0123456789]{9}$' then '+63' || compact
      when compact collate pg_catalog."C" ~ '^639[0123456789]{9}$' then '+' || compact
      when compact collate pg_catalog."C" ~ '^\+639[0123456789]{9}$' then compact
      else null
    end as normalized
  from compacted
)
select
  id as profile_id,
  full_name,
  pg_catalog.repeat('*', greatest(pg_catalog.char_length(compact) - 4, 0))
    || pg_catalog.right(compact, 4) as mobile_masked
from normalized
where normalized is null
order by id;

-- =============================================================================
-- 2. READ-ONLY PRE-MIGRATION DUPLICATE DETECTION
-- Includes active and inactive profiles. A duplicate is not automatically
-- resolved or assigned to a preferred account by this query or this draft.
-- =============================================================================

with compacted as (
  select
    id,
    full_name,
    pg_catalog.translate(
      contact_number,
      U&' \0009\000A\000B\000C\000D\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000\FEFF().-',
      ''
    ) as compact
  from public.users
),
normalized as (
  select
    id,
    full_name,
    case
      when compact collate pg_catalog."C" ~ '^09[0123456789]{9}$' then '+63' || pg_catalog.substr(compact, 2)
      when compact collate pg_catalog."C" ~ '^9[0123456789]{9}$' then '+63' || compact
      when compact collate pg_catalog."C" ~ '^639[0123456789]{9}$' then '+' || compact
      when compact collate pg_catalog."C" ~ '^\+639[0123456789]{9}$' then compact
      else null
    end as normalized
  from compacted
),
duplicate_groups as (
  select
    normalized,
    pg_catalog.count(*) as profile_count,
    pg_catalog.array_agg(id order by id) as profile_ids,
    pg_catalog.array_agg(full_name order by id) as profile_names
  from normalized
  where normalized is not null
  group by normalized
  having pg_catalog.count(*) > 1
)
select
  pg_catalog.repeat(
    '*',
    greatest(pg_catalog.char_length(normalized) - 4, 0)
  ) || pg_catalog.right(normalized, 4) as mobile_masked,
  profile_count,
  profile_ids,
  profile_names
from duplicate_groups
order by mobile_masked;

-- =============================================================================
-- 3. ADDITIVE PHASE (REQUIRES SEPARATE APPROVAL)
-- Review the two preflight result sets first. Do not proceed if the live schema
-- differs, if contact_number is not the expected source, or if the private
-- schema/permissions differ from the inspected local design.
--
-- The generated STORED column computes/backfills existing rows as part of
-- ALTER TABLE. It also recomputes on profile inserts/updates, so the existing
-- Auth-user-created trigger and update_queueease_profile() need no replacement.
-- This avoids a table UPDATE that would fire users_set_updated_at and change
-- existing profile timestamps. Invalid values produce NULL and remain visible
-- to the validation query; they are never silently converted into a number.
-- Adding a STORED column may rewrite/lock public.users; assess table size and
-- schedule this additive phase during an approved maintenance window.
--
-- Supported inputs match the existing helper:
--   09123456789, 9123456789, 639123456789, +639123456789
-- Formatting whitespace, parentheses, dots, and hyphens may separate digits.
-- =============================================================================

begin;

-- Stop if this helper already exists; inspect it rather than replacing it.
create function private.normalize_queueease_ph_mobile(p_contact_number text)
returns text
language sql
immutable
parallel safe
strict
set search_path = ''
as $function$
  with compacted as (
    select pg_catalog.translate(
      p_contact_number,
      U&' \0009\000A\000B\000C\000D\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000\FEFF().-',
      ''
    ) as compact
  )
  select case
    when compact collate pg_catalog."C" ~ '^09[0123456789]{9}$' then '+63' || pg_catalog.substr(compact, 2)
    when compact collate pg_catalog."C" ~ '^9[0123456789]{9}$' then '+63' || compact
    when compact collate pg_catalog."C" ~ '^639[0123456789]{9}$' then '+' || compact
    when compact collate pg_catalog."C" ~ '^\+639[0123456789]{9}$' then compact
    else null
  end
  from compacted
$function$;

alter function private.normalize_queueease_ph_mobile(text) owner to postgres;
revoke all on function private.normalize_queueease_ph_mobile(text)
  from public, anon, authenticated;

-- Adding a STORED generated column computes the canonical value for every
-- existing public.users row and maintains it from contact_number thereafter.
-- Do not add IF NOT EXISTS: an existing column must be inspected before use.
alter table public.users
  add column contact_number_normalized text collate pg_catalog."C"
  generated always as (
    private.normalize_queueease_ph_mobile(contact_number)
  ) stored;

commit;

-- =============================================================================
-- 4. POST-BACKFILL VALIDATION (READ ONLY)
-- Both queries must return no invalid rows and no duplicate groups before the
-- final uniqueness phase is approved.
-- The final gate applies to every row, including inactive profiles and admins.
-- =============================================================================

select
  id as profile_id,
  full_name,
  pg_catalog.repeat(
    '*',
    greatest(pg_catalog.char_length(contact_number_normalized) - 4, 0)
  ) || pg_catalog.right(contact_number_normalized, 4) as mobile_masked
from public.users
where contact_number_normalized is null
order by id;

select
  pg_catalog.repeat(
    '*',
    greatest(pg_catalog.char_length(contact_number_normalized) - 4, 0)
  ) || pg_catalog.right(contact_number_normalized, 4) as mobile_masked,
  pg_catalog.count(*) as profile_count,
  pg_catalog.array_agg(id order by id) as profile_ids,
  pg_catalog.array_agg(full_name order by id) as profile_names
from public.users
where contact_number_normalized is not null
group by contact_number_normalized
having pg_catalog.count(*) > 1
order by mobile_masked;

-- Confirm stored values equal the canonicalizer for every profile.
select id as profile_id
from public.users
where contact_number_normalized is distinct from
      private.normalize_queueease_ph_mobile(contact_number)
order by id;

-- Verify canonicalization examples against the frontend helper's supported
-- input/output behavior. Every row must have passed = true.
with samples(input_value, expected_value) as (
  values
    ('0912 345 6789', '+639123456789'),
    ('912-345-6789', '+639123456789'),
    ('639123456789', '+639123456789'),
    ('+63 (912) 345-6789', '+639123456789'),
    ('+09123456789', null),
    ('123', null)
)
select
  input_value,
  expected_value,
  private.normalize_queueease_ph_mobile(input_value) as actual_value,
  private.normalize_queueease_ph_mobile(input_value)
    is not distinct from expected_value as passed
from samples;

-- =============================================================================
-- 5. FINAL UNIQUENESS PHASE (COMMENTED; REQUIRES MANUAL APPROVAL)
-- Do not uncomment or run until:
--   * hosted schema/function/trigger preflight has been reviewed;
--   * every invalid/unsupported number has been corrected through an approved
--     account-owner/support process;
--   * every duplicate group has been reviewed privately and each affected
--     owner has chosen/confirmed their own distinct number;
--   * post-backfill invalid and duplicate queries both return zero rows;
--   * a maintenance window is approved.
--
-- This deliberately makes no account choice and contains no account-update,
-- merge, delete, deactivation, or identity-change statement. The table lock
-- closes the race between the final checks and index creation. It can block
-- writes, so assess table size and schedule the operation accordingly.
-- =============================================================================

-- begin;
-- set transaction isolation level read committed;
-- lock table public.users in access exclusive mode;
--
-- do $gate$
-- begin
--   if exists (
--     select 1
--     from public.users
--     where contact_number_normalized is null
--   ) then
--     raise exception
--       'Mobile uniqueness gate failed: resolve all invalid/unsupported numbers first.';
--   end if;
--
--   if exists (
--     select 1
--     from public.users
--     group by contact_number_normalized
--     having pg_catalog.count(*) > 1
--   ) then
--     raise exception
--       'Mobile uniqueness gate failed: manually resolve duplicate numbers first.';
--   end if;
-- end
-- $gate$;
--
-- alter table public.users
--   alter column contact_number_normalized set not null;
--
-- create unique index users_contact_number_normalized_uidx
--   on public.users (contact_number_normalized);
--
-- commit;

-- =============================================================================
-- 6. ROLLBACK CONSIDERATIONS (COMMENTED; SEPARATE APPROVAL REQUIRED)
-- Removing the index removes uniqueness enforcement. Removing the generated
-- column/helper breaks mobile login and deletes only derived normalization data.
-- First disable/revert every deployed caller, inspect dependencies, and obtain
-- explicit approval. Do not use CASCADE.
-- =============================================================================

-- begin;
-- drop index if exists public.users_contact_number_normalized_uidx;
-- alter table public.users drop column contact_number_normalized;
-- drop function private.normalize_queueease_ph_mobile(text);
-- commit;
