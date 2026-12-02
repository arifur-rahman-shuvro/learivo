-- Run on a database that was built WITHOUT Supabase's default table privileges, which is what a
-- freshly created or rebuilt project can look like (the restore drill found this). It fails when a
-- table depends on those defaults: every table must grant signed-in students what they need,
-- explicitly, and visitors who are not signed in nothing.
-- psql -v ON_ERROR_STOP=1 -f supabase/tests/grants_check.sql
do $$
declare
  t record;
  bad text := '';
  n int := 0;
begin
  for t in
    select c.oid, c.relname
    from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind = 'r'
  loop
    n := n + 1;
    if not has_table_privilege('authenticated', t.oid, 'select') then
      bad := bad || ' ' || t.relname || ' (signed-in students cannot read it);';
    end if;
    if has_table_privilege('anon', t.oid, 'select, insert, update, delete') then
      bad := bad || ' ' || t.relname || ' (visitors have access);';
    end if;
  end loop;
  if n < 20 then
    raise exception 'Only % tables found: the migrations did not all apply', n;
  end if;
  if bad <> '' then
    raise exception 'Missing or extra table privileges:%', bad;
  end if;
  raise notice 'grants check passed';
end $$;
