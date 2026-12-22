-- Checks for the AI pool router (Phase 2): candidate selection and the circuit breaker.
--   psql -v ON_ERROR_STOP=1 -f supabase/tests/ai_router_check.sql
begin;
create temporary table check_results (name text, ok boolean);
grant all on check_results to public;

insert into check_results
select 'students cannot run ' || p.proname, not has_function_privilege('authenticated', p.oid, 'execute')
                                         and not has_function_privilege('anon', p.oid, 'execute')
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.proname in ('ai_pool_candidates', 'ai_model_report');
insert into check_results
select 'the service role can run ' || p.proname, has_function_privilege('service_role', p.oid, 'execute')
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.proname in ('ai_pool_candidates', 'ai_model_report');

-- A fully valid free provider with two models (admin id is only a plain uuid).
update private.ai_providers set
  enabled = true, price_class = 'free', commercial_ok = true, human_review = false, trains_on_data = false,
  terms_url = 'https://example.test/terms', terms_verified_at = current_date, base_url = 'https://x.test/v1',
  secret_name = 'FAKE_KEY', eligible = true, eligible_by = '33333333-3333-3333-3333-333333333333', eligible_at = now()
where code = 'groq';
insert into private.ai_models (provider_id, model, tasks, priority, enabled, price_class, rpm, rpd, tpm, tpd, context_tokens)
select id, m.name, array['generate'], m.prio, true, 'free', 10, 100, 8000, 200000, 32000
  from private.ai_providers, (values ('fast-a', 10), ('fast-b', 20)) as m(name, prio) where code = 'groq';
update private.ai_features set enabled = true where id = 'qgen.create';

-- 1. Closed pool: nothing is offered even though everything else is ready.
insert into check_results values ('a closed pool offers no candidate', public.ai_pool_candidates('qgen.create') = '[]'::jsonb);

update private.system_settings set value = 'true'::jsonb where key = 'pool_enabled';
insert into check_results values ('an open pool offers both models, best first',
  (select jsonb_array_length(c) = 2 and c -> 0 ->> 'model' = 'fast-a' and c -> 1 ->> 'model' = 'fast-b'
     from (select public.ai_pool_candidates('qgen.create') c) s));
insert into check_results values ('a candidate never carries a key',
  public.ai_pool_candidates('qgen.create')::text !~* 'key_value|bearer' and
  (public.ai_pool_candidates('qgen.create') -> 0 ->> 'secret_name') = 'FAKE_KEY');
insert into check_results values ('an unknown feature offers nothing', public.ai_pool_candidates('nope.x') = '[]'::jsonb);
insert into check_results values ('a feature of another task type offers nothing', (
  select public.ai_pool_candidates('qgen.plan') = '[]'::jsonb));

-- 2. Emergency stop closes it at once.
update private.system_settings set value = 'true'::jsonb where key = 'emergency_stop';
insert into check_results values ('emergency stop offers nothing', public.ai_pool_candidates('qgen.create') = '[]'::jsonb);
update private.system_settings set value = 'false'::jsonb where key = 'emergency_stop';

-- 3. Circuit breaker.
select public.ai_model_report((select id from private.ai_models where model = 'fast-a'), 'rate_limited', 120);
insert into check_results values ('a rate-limited model rests and the next one is offered',
  (select jsonb_array_length(c) = 1 and c -> 0 ->> 'model' = 'fast-b' from (select public.ai_pool_candidates('qgen.create') c) s));
insert into check_results values ('rest follows retry-after',
  (select paused_until between now() + interval '100 seconds' and now() + interval '130 seconds'
     from private.ai_models where model = 'fast-a'));
select public.ai_model_report((select id from private.ai_models where model = 'fast-a'), 'rate_limited', 999999);
insert into check_results values ('rest is capped at one hour',
  (select paused_until <= now() + interval '3601 seconds' from private.ai_models where model = 'fast-a'));
select public.ai_model_report((select id from private.ai_models where model = 'fast-a'), 'rate_limited', 1);
insert into check_results values ('rest is at least 30 seconds',
  (select paused_until >= now() + interval '25 seconds' from private.ai_models where model = 'fast-a'));
select public.ai_model_report((select id from private.ai_models where model = 'fast-a'), 'ok', null);
insert into check_results values ('an ok report clears the rest',
  (select paused_until is null and health = 'ok' from private.ai_models where model = 'fast-a'));
select public.ai_model_report((select id from private.ai_models where model = 'fast-b'), 'down', null);
insert into check_results values ('a down model rests five minutes and is marked down',
  (select health = 'down' and paused_until > now() + interval '4 minutes' from private.ai_models where model = 'fast-b'));
do $$ begin
  begin perform public.ai_model_report(null, 'weird', 1); insert into check_results values ('a bad outcome is refused', false);
  exception when sqlstate '22023' then insert into check_results values ('a bad outcome is refused', true); end;
end $$;

-- 4. Everything the router requires.
update private.ai_models set paused_until = null, health = 'ok';
do $$
declare t text;
begin
  foreach t in array array['rpm', 'rpd', 'tpm', 'tpd'] loop
    execute format('update private.ai_models set %I = null where model = ''fast-a''', t);
    insert into check_results values ('unknown ' || t || ' hides the model',
      (select jsonb_array_length(public.ai_pool_candidates('qgen.create')) = 1));
    execute format('update private.ai_models set %I = 10 where model = ''fast-a''', t);
  end loop;
end $$;
update private.ai_models set price_class = 'trial' where model = 'fast-a';
insert into check_results values ('free-only hides a trial model', jsonb_array_length(public.ai_pool_candidates('qgen.create')) = 1);
update private.ai_models set price_class = 'free' where model = 'fast-a';
update private.ai_models set context_tokens = 100 where model = 'fast-a';
insert into check_results values ('a model with a too-small context is hidden', jsonb_array_length(public.ai_pool_candidates('qgen.create')) = 1);
update private.ai_models set context_tokens = 32000 where model = 'fast-a';
update private.ai_providers set secret_name = '' where code = 'groq';
insert into check_results values ('a provider without a key name offers nothing', public.ai_pool_candidates('qgen.create') = '[]'::jsonb);
update private.ai_providers set secret_name = 'FAKE_KEY', enabled = false where code = 'groq';
insert into check_results values ('a disabled provider offers nothing', public.ai_pool_candidates('qgen.create') = '[]'::jsonb);

-- 5. Flood guard: refused attempts stop being stored after 60 an hour; accepted students are not affected.
do $$
declare
  u uuid := '0d000000-0000-0000-0000-000000000001';
  r jsonb; n integer; ok_count integer := 0; rid uuid;
begin
  insert into auth.users (id, email) values (u, 'flood@example.test');
  update private.system_settings set value = 'false'::jsonb where key = 'pool_enabled';   -- every attempt is refused
  for i in 1..200 loop
    r := public.ai_reserve(u, gen_random_uuid(), 'qgen.create', 500, null);
    if (r ->> 'ok')::boolean then ok_count := ok_count + 1; end if;
  end loop;
  select count(*) into n from private.ai_reservations where user_id = u;
  insert into check_results values ('a flood stores at most 60 refused rows an hour', n = 60);
  insert into check_results values ('a flooded student is told too_many_attempts', r ->> 'reason' = 'too_many_attempts');
  insert into check_results values ('nothing was accepted during the flood', ok_count = 0);
  rid := gen_random_uuid();
  insert into private.ai_reservations (user_id, request_id, feature, est_tokens, day_start, month_start, pool_day_start, pool_min_start, expires_at, status, refuse_reason)
    values (u, rid, 'qgen.create', 500, current_date, current_date, now(), now(), now(), 'refused', 'pool_closed');
  insert into check_results values ('a repeated known request id still returns its stored answer',
    public.ai_reserve(u, rid, 'qgen.create', 500, null) ->> 'reason' = 'pool_closed');
  insert into auth.users (id, email) values ('0d000000-0000-0000-0000-000000000002', 'calm@example.test');
  insert into check_results values ('another student is not affected by the flood',
    public.ai_reserve('0d000000-0000-0000-0000-000000000002', gen_random_uuid(), 'qgen.create', 500, null) ->> 'reason' = 'pool_closed');
  insert into check_results values ('the core function is not callable by students',
    not has_function_privilege('authenticated', 'private.ai_reserve_core(uuid,uuid,text,integer,uuid)', 'execute'));
end $$;

select name from check_results where not ok order by name;
select count(*) as checks from check_results;
do $$ begin
  if exists (select 1 from check_results where not ok) then raise exception 'AI router checks failed'; end if;
  if (select count(*) from check_results) < 30 then raise exception 'AI router checks ran too few checks'; end if;
end $$;
rollback;
