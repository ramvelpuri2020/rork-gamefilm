-- The project restore dropped table privileges for PostgREST roles.
-- RLS is enabled on every table with per-user policies, so these grants
-- only let the API roles reach rows their policies allow.
grant usage on schema public to anon, authenticated;

grant select, insert, update, delete on all tables in schema public to anon, authenticated;
grant usage, select on all sequences in schema public to anon, authenticated;

alter default privileges in schema public
  grant select, insert, update, delete on tables to anon, authenticated;
alter default privileges in schema public
  grant usage, select on sequences to anon, authenticated;
