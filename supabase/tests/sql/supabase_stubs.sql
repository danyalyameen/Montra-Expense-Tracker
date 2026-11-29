-- Just enough of a Supabase project for the migrations and their tests:
-- the API roles, auth.users and auth.uid() (read from the JWT claim that
-- PostgREST sets), and Supabase's default grants on the public schema.
create role anon nologin;
create role authenticated nologin;
create role service_role nologin bypassrls;

create schema auth;
create table auth.users (id uuid primary key, email text);
create function auth.uid() returns uuid
language sql stable
as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;

grant usage on schema auth to anon, authenticated, service_role;
grant execute on function auth.uid() to anon, authenticated, service_role;
grant usage on schema public to anon, authenticated, service_role;
alter default privileges in schema public
  grant select, insert, update, delete on tables to anon, authenticated, service_role;
-- Supabase also lets anon and authenticated execute every new function.
alter default privileges in schema public
  grant execute on functions to anon, authenticated, service_role;
