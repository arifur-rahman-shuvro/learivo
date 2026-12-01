-- Run against a database that was just restored from a backup (real data, so the tests in
-- supabase/tests, which expect an empty database, do not apply). It checks that the protections
-- survived and that, with real rows present, a signed-in student sees only their own and a
-- signed-out visitor sees none. Fails (non-zero) on any problem.
\set ON_ERROR_STOP on

do $$
declare
  t record; a uuid; n bigint; mine bigint; bad int := 0; unprotected text;
begin
  select string_agg(tablename, ', ') into unprotected
  from pg_tables where schemaname = 'public' and not rowsecurity;
  if unprotected is not null then
    raise exception 'Row-level security is OFF for: %', unprotected;
  end if;

  for t in
    select p.tablename from pg_tables p
    where p.schemaname = 'public'
      and exists (select 1 from information_schema.columns c
                  where c.table_schema = 'public' and c.table_name = p.tablename and c.column_name = 'user_id')
    order by 1
  loop
    execute format('select user_id from public.%I limit 1', t.tablename) into a;
    if a is null then
      raise notice '% : empty, skipped', t.tablename;
      continue;
    end if;
    -- as that student
    perform set_config('request.jwt.claims', json_build_object('sub', a, 'role', 'authenticated')::text, true);
    set local role authenticated;
    execute format('select count(*) from public.%I where user_id <> %L', t.tablename, a) into n;
    execute format('select count(*) from public.%I', t.tablename) into mine;
    reset role;
    if n > 0 then
      raise warning '% : a student can see % rows that are not theirs', t.tablename, n;
      bad := bad + 1;
    end if;
    -- as a signed-out visitor
    begin
      set local role anon;
      execute format('select count(*) from public.%I', t.tablename) into n;
      reset role;
      if n > 0 then
        raise warning '% : a signed-out visitor can see % rows', t.tablename, n;
        bad := bad + 1;
      end if;
    exception when insufficient_privilege then
      reset role;
    end;
    raise notice '% : ok (that student sees % own rows)', t.tablename, mine;
  end loop;

  if bad > 0 then
    raise exception 'Security check failed on % table(s)', bad;
  end if;
  raise notice 'Security check passed';
end $$;
