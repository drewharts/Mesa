-- Minimal stand-ins for the production objects list_saves depends on (roles, auth.uid, app_uid, users, place_lists RLS).
-- Throwaway local database only. Never run against production.
create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
create schema auth;
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub', true),'')::uuid $$;
grant usage on schema auth to anon, authenticated;
grant execute on function auth.uid() to anon, authenticated;
create table public.users (id text primary key, supabase_uid text, full_name text);
create table public.place_lists (id text primary key, user_id text, name text not null, is_public boolean);
create table public.place_list_collaborators (id text primary key default gen_random_uuid()::text, list_id text, user_id text);
CREATE OR REPLACE FUNCTION public.app_uid() RETURNS text LANGUAGE sql STABLE SECURITY DEFINER AS $function$
  SELECT COALESCE(
    (SELECT id FROM users WHERE lower(supabase_uid) = lower(auth.uid()::text)),
    (SELECT id FROM users WHERE lower(id) = lower(auth.uid()::text))
  )
$function$;
CREATE OR REPLACE FUNCTION public.mesa_is_list_collaborator(p_list_id text) RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public' AS $function$
  select exists (select 1 from place_list_collaborators c where c.list_id = p_list_id and c.user_id = app_uid())
$function$;
alter table place_lists enable row level security;
create policy place_lists_select_policy on place_lists for select to anon, authenticated using ((is_public IS TRUE) OR (user_id = ( SELECT app_uid() AS app_uid)) OR mesa_is_list_collaborator(id));
grant all on place_lists, users to anon, authenticated;
-- users table in prod also readable; keep simple
insert into users values ('ALICE-ID','11111111-1111-1111-1111-111111111111','Alice'),('BOB-ID','22222222-2222-2222-2222-222222222222','Bob');
insert into place_lists values
 ('389894C6-3EE7-49D1-8D10-86DCAE238B7D','BOB-ID','Hardest Tables',true),
 ('bob-private','BOB-ID','Bob private',false),
 ('alice-public','ALICE-ID','Alice public',true);
