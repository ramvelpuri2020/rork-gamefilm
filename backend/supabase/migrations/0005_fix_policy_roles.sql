-- The project restore recreated the anon/authenticated roles with new OIDs,
-- so every policy that predates the restore references dropped roles and
-- matches nobody. Recreate each policy against the current roles.
do $$
declare
  r record;
  stmt text;
begin
  for r in
    select schemaname, tablename, policyname, permissive, cmd, qual, with_check
    from pg_policies
    where schemaname = 'public'
  loop
    execute format('drop policy %I on %I.%I', r.policyname, r.schemaname, r.tablename);
    stmt := format(
      'create policy %I on %I.%I as %s for %s to anon, authenticated',
      r.policyname, r.schemaname, r.tablename,
      case when r.permissive = 'PERMISSIVE' then 'permissive' else 'restrictive' end,
      r.cmd
    );
    if r.qual is not null then
      stmt := stmt || format(' using (%s)', r.qual);
    end if;
    if r.with_check is not null then
      stmt := stmt || format(' with check (%s)', r.with_check);
    end if;
    execute stmt;
  end loop;
end $$;
