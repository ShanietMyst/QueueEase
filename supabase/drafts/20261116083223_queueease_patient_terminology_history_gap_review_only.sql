-- QueueEase hospital patient terminology alignment.
-- Replaces only the existing slot RPC's patient-facing authorization message.
-- The database role remains `user` for normal patient accounts; no records,
-- tables, RLS policies, or administrator authorization are changed.
-- REVIEW LOCALLY. Do not apply without explicit approval.

begin;

create or replace function public.get_available_slots(
  p_service_date date default null
)
returns table (
  schedule_id bigint,
  service_date date,
  time_slot text,
  capacity integer,
  booked integer,
  remaining integer,
  is_available boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or not private.is_queueease_active_user() then
    raise exception using
      errcode = '42501',
      message = 'An active QueueEase patient account is required.';
  end if;

  if p_service_date is not null
     and p_service_date < private.queueease_today() then
    raise exception using
      errcode = '22023',
      message = 'Choose a date that is today or later in the QueueEase timezone.';
  end if;

  return query
  select
    s.id,
    s.service_date,
    s.time_slot::text,
    s.capacity,
    count(a.id)::integer as booked,
    greatest(s.capacity - count(a.id)::integer, 0) as remaining,
    s.is_available
  from public.schedules as s
  left join public.appointments as a
    on a.schedule_id = s.id
   and a.status in ('Pending', 'Confirmed')
  where s.is_available
    and s.service_date >= private.queueease_today()
    and (p_service_date is null or s.service_date = p_service_date)
  group by s.id, s.service_date, s.time_slot, s.capacity, s.is_available
  order by s.service_date, s.time_slot;
end;
$$;

-- CREATE OR REPLACE preserves the existing function owner and ACL; reassert the
-- reviewed owner and intended authenticated-only execution grants explicitly.
alter function public.get_available_slots(date) owner to postgres;
revoke all on function public.get_available_slots(date)
  from public, anon, authenticated;
grant execute on function public.get_available_slots(date) to authenticated;

commit;

-- Rollback (separate approval required): restore the original function body from
-- 20261116013759_queueease_phase_b_user_operations.sql, including its original
-- message, while retaining SECURITY DEFINER, empty search_path, postgres owner,
-- and authenticated-only EXECUTE grant.