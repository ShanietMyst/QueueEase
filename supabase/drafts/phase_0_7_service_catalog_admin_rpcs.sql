-- QueueEase Phase 0.7: admin RPCs for the service catalog.
-- LOCAL REVIEW DRAFT ONLY. NOT APPLIED.
--
-- Dependency: apply and verify phase_0_6_service_catalog_structure.sql first.
-- This draft adds only catalog reads/writes. It does not add service rows,
-- assign legacy schedules or queue records, or modify appointment history.
-- Deactivation/unpublishing prevents future patient booking but leaves existing
-- schedules and confirmed appointments intact.

begin;

create function public.admin_list_hospital_services()
returns table (
  id bigint,
  service_code text,
  service_name text,
  description text,
  display_order integer,
  is_active boolean,
  is_bookable boolean,
  is_published boolean,
  created_at timestamptz,
  updated_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $function$
begin
  if not private.is_queueease_admin() then
    raise exception using errcode = '42501',
      message = 'Administrator access is required.';
  end if;

  return query
  select hs.id, hs.service_code::text, hs.service_name::text,
         hs.description::text, hs.display_order, hs.is_active,
         hs.is_bookable, hs.is_published, hs.created_at, hs.updated_at
    from public.hospital_services hs
   order by hs.display_order, hs.service_name, hs.id;
end;
$function$;

alter function public.admin_list_hospital_services() owner to postgres;
revoke all on function public.admin_list_hospital_services()
  from public, anon, authenticated;
grant execute on function public.admin_list_hospital_services()
  to authenticated;

create function public.admin_upsert_hospital_service(
  p_service_id bigint,
  p_service_code text,
  p_service_name text,
  p_description text,
  p_display_order integer,
  p_is_active boolean,
  p_is_bookable boolean,
  p_is_published boolean
)
returns table (
  id bigint,
  service_code text,
  service_name text,
  description text,
  display_order integer,
  is_active boolean,
  is_bookable boolean,
  is_published boolean,
  created_at timestamptz,
  updated_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_code text := pg_catalog.lower(pg_catalog.btrim(coalesce(p_service_code, '')));
  v_name text := pg_catalog.regexp_replace(
    pg_catalog.btrim(coalesce(p_service_name, '')), '[[:space:]]+', ' ', 'g'
  );
  v_description text := coalesce(p_description, '');
  v_service public.hospital_services%rowtype;
begin
  if auth.uid() is null or not private.is_queueease_admin() then
    raise exception using errcode = '42501',
      message = 'Administrator access is required.';
  end if;

  if v_code !~ '^[a-z0-9][a-z0-9_-]{0,79}$'
     or v_name = '' or pg_catalog.char_length(v_name) > 120
     or pg_catalog.char_length(v_description) > 2000
     or p_display_order is null or p_display_order < 0
     or p_is_active is null or p_is_bookable is null or p_is_published is null
     or (p_is_bookable and not p_is_active)
     or (p_is_published and not p_is_active) then
    raise exception using errcode = '22023',
      message = 'Provide a valid service name, code, display order, and status.';
  end if;

  if p_service_id is null then
    insert into public.hospital_services (
      service_code, service_name, description, display_order,
      is_active, is_bookable, is_published
    ) values (
      v_code, v_name, v_description, p_display_order,
      p_is_active, p_is_bookable, p_is_published
    ) returning * into v_service;
  else
    select hs.* into v_service
      from public.hospital_services hs
     where hs.id = p_service_id
     for update;
    if not found then
      raise exception using errcode = 'P0002',
        message = 'Hospital service not found.';
    end if;

    update public.hospital_services hs
       set service_code = v_code,
           service_name = v_name,
           description = v_description,
           display_order = p_display_order,
           is_active = p_is_active,
           is_bookable = p_is_bookable,
           is_published = p_is_published
     where hs.id = p_service_id
     returning hs.* into v_service;
  end if;

  perform private.write_activity(
    auth.uid(), 'administrator',
    case when p_service_id is null then 'hospital_service_created'
         else 'hospital_service_updated' end,
    'hospital_service', v_service.id,
    pg_catalog.jsonb_build_object(
      'service_code', v_service.service_code,
      'is_active', v_service.is_active,
      'is_bookable', v_service.is_bookable,
      'is_published', v_service.is_published
    )
  );

  return query select v_service.id, v_service.service_code::text,
    v_service.service_name::text, v_service.description::text,
    v_service.display_order, v_service.is_active, v_service.is_bookable,
    v_service.is_published, v_service.created_at, v_service.updated_at;
end;
$function$;

alter function public.admin_upsert_hospital_service(
  bigint, text, text, text, integer, boolean, boolean, boolean
) owner to postgres;
revoke all on function public.admin_upsert_hospital_service(
  bigint, text, text, text, integer, boolean, boolean, boolean
) from public, anon, authenticated;
grant execute on function public.admin_upsert_hospital_service(
  bigint, text, text, text, integer, boolean, boolean, boolean
) to authenticated;

commit;

-- Review notes:
-- * Unique service_code conflicts fail through the catalog's unique constraint.
-- * There is intentionally no delete RPC; catalog rows may be referenced by
--   schedules and must be deactivated/unpublished instead.
-- * This is not a deployment migration until the dependency and live object
--   signatures, owner, grants, constraints, and RLS state are verified.
