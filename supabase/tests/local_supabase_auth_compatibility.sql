-- Compatibility helpers for public.ecr.aws/supabase/postgres:17.12.0.002.
-- This image provides Auth's legacy confirmed_at but omits the hosted project's
-- email_confirmed_at name and auth.jwt() helper. These changes run only inside
-- the isolated workflow-test container.
alter table auth.users add column if not exists email_confirmed_at timestamptz;
update auth.users set email_confirmed_at=confirmed_at where email_confirmed_at is null;

create or replace function auth.jwt()
returns jsonb
language sql stable
as $$
  select coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb
$$;
