-- Checks for the AI admin controls (Phase 3): roles, audit, eligibility, pool opening, pilot.
--   psql -v ON_ERROR_STOP=1 -f supabase/tests/ai_admin_check.sql
begin;
create temporary table check_results (name text, ok boolean);
grant all on check_results to public;
insert into auth.users (id, email) values
  ('0a000000-0000-0000-0000-000000000001', 'owner@example.test'),
  ('0a000000-0000-0000-0000-000000000002', 'admin@example.test'),
  ('0a000000-0000-0000-0000-000000000003', 'support@example.test'),
  ('0a000000-0000-0000-0000-000000000004', 'student@example.test'),
  ('0a000000-0000-0000-0000-000000000005', 'pilot@example.test');
insert into private.admin_users (user_id, role) values
  ('0a000000-0000-0000-0000-000000000001', 'owner'),
  ('0a000000-0000-0000-0000-000000000002', 'admin'),
  ('0a000000-0000-0000-0000-000000000003', 'support');

insert into check_results
select 'visitors cannot run ' || p.proname, not has_function_privilege('anon', p.oid, 'execute')
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.proname like 'admin\_%';

create function pg_temp.as_user(n integer) returns void language sql as
$$ select set_config('request.jwt.claims', format('{"sub":"0a000000-0000-0000-0000-00000000000%s","role":"authenticated"}', n), true) $$;
create function pg_temp.denied(q text) returns boolean language plpgsql as
$$ begin execute q; return false; exception when insufficient_privilege then return true; when others then return false; end $$;
create function pg_temp.fails(q text, code text) returns boolean language plpgsql as
$$ begin execute q; return false; exception when others then return sqlstate = code; end $$;

do $$
declare r jsonb;
begin
  -- Roles.
  perform pg_temp.as_user(4);
  insert into check_results values
    ('a student cannot read the admin status', pg_temp.denied('select public.admin_ai_status()')),
    ('a student cannot stop the pool', pg_temp.denied('select public.admin_emergency_stop(true)')),
    ('a student cannot grant a pilot', pg_temp.denied($q$select public.admin_pilot_grant('0a000000-0000-0000-0000-000000000004', 5, 7)$q$));
  perform pg_temp.as_user(3);
  insert into check_results values
    ('support can read the status', public.admin_ai_status() ->> 'pool_enabled' = 'false'),
    ('support cannot record terms', pg_temp.denied($q$select public.admin_provider_terms('groq', true, false, false, 30, 'https://example.test/t', 'x')$q$)),
    ('support cannot open the pool', pg_temp.denied('select public.admin_pool_set(true)'));
  perform public.admin_emergency_stop(true);
  insert into check_results values ('support can press the emergency stop', private.setting_bool('emergency_stop'));
  perform pg_temp.as_user(1);
  perform public.admin_emergency_stop(false);

  -- Terms. Admin records them; owner decides.
  perform pg_temp.as_user(2);
  insert into check_results values
    ('terms need an https link', pg_temp.fails($q$select public.admin_provider_terms('groq', true, false, false, 30, 'http://x', '')$q$, '22023')),
    ('an unknown provider is refused', pg_temp.fails($q$select public.admin_provider_terms('nope', true, false, false, 30, 'https://x.test', '')$q$, '22023')),
    ('an admin cannot decide eligibility', pg_temp.denied($q$select public.admin_provider_decide('groq', true, true)$q$));
  perform public.admin_provider_terms('groq', true, false, false, 30, 'https://example.test/terms', 'confirmed by email');
  insert into check_results values ('terms are stored with today''s date',
    (select commercial_ok and not human_review and terms_verified_at = current_date and not eligible from private.ai_providers where code = 'groq'));

  perform pg_temp.as_user(1);
  -- Gemini trains on data: the policy refuses it even for the owner.
  insert into check_results values ('the owner cannot make Gemini eligible', pg_temp.fails($q$select public.admin_provider_decide('gemini', true, true)$q$, '23514'));
  insert into check_results values ('enabled without eligible is refused', pg_temp.fails($q$select public.admin_provider_decide('groq', false, true)$q$, '22023'));

  -- A pool cannot open before a model exists.
  perform public.admin_provider_decide('groq', true, true);
  insert into check_results values ('the decider is recorded',
    (select eligible and enabled and eligible_by = '0a000000-0000-0000-0000-000000000001' from private.ai_providers where code = 'groq'));
  insert into check_results values ('the pool cannot open without a model', pg_temp.fails('select public.admin_pool_set(true)', '22023'));

  -- Models.
  perform pg_temp.as_user(2);
  insert into check_results values
    ('an enabled model needs all four limits', pg_temp.fails($q$select public.admin_model_set('groq','m1',array['generate'],true,10,100,null,200000,10,'free','https://example.test/l',32000)$q$, '22023')),
    ('an enabled model needs a source link', pg_temp.fails($q$select public.admin_model_set('groq','m1',array['generate'],true,10,100,8000,200000,10,'free','',32000)$q$, '22023')),
    ('an enabled model must be free', pg_temp.fails($q$select public.admin_model_set('groq','m1',array['generate'],true,10,100,8000,200000,10,'paid','https://example.test/l',32000)$q$, '22023')),
    ('an enabled model needs a task', pg_temp.fails($q$select public.admin_model_set('groq','m1',array[]::text[],true,10,100,8000,200000,10,'free','https://example.test/l',32000)$q$, '22023'));
  perform public.admin_model_set('groq', 'm1', array['generate'], true, 10, 100, 8000, 200000, 10, 'free', 'https://example.test/l', 32000);
  perform public.admin_model_set('groq', 'm1', array['generate'], true, 10, 100, 8000, 200000, 5, 'free', 'https://example.test/l', 32000);
  insert into check_results values ('a model can be updated in place', (select count(*) = 1 and min(priority) = 5 from private.ai_models where model = 'm1'));

  -- Pilot-only: free plan allowance to 0, then the pool opens.
  perform pg_temp.as_user(1);
  perform public.admin_plan_allowance('free', 'ai.pool_daily_requests', 0);
  insert into check_results values
    ('plan allowance cannot be negative', pg_temp.fails($q$select public.admin_plan_allowance('free','ai.pool_daily_requests',-1)$q$, '22023')),
    ('an unknown entitlement is refused', pg_temp.fails($q$select public.admin_plan_allowance('free','nope.key',1)$q$, '22023'));
  perform public.admin_pool_set(true);
  insert into check_results values ('the pool opens with a valid provider and model', private.setting_bool('pool_enabled'));

  perform pg_temp.as_user(2);
  insert into check_results values
    ('a pilot allowance is limited to 50 a day', pg_temp.fails($q$select public.admin_pilot_grant('0a000000-0000-0000-0000-000000000005', 51, 7)$q$, '22023')),
    ('a pilot is limited to 90 days', pg_temp.fails($q$select public.admin_pilot_grant('0a000000-0000-0000-0000-000000000005', 5, 91)$q$, '22023'));
  perform public.admin_pilot_grant('0a000000-0000-0000-0000-000000000005', 5, 14);
  insert into check_results values
    ('the pilot student has an allowance', private.ent_int('0a000000-0000-0000-0000-000000000005', 'ai.pool_daily_requests') = 5),
    ('other students still have none', private.ent_int('0a000000-0000-0000-0000-000000000004', 'ai.pool_daily_requests') = 0);

  -- End to end through the server functions (fake only; no provider is contacted here).
  perform set_config('request.jwt.claims', '{"sub":"0a000000-0000-0000-0000-000000000005","role":"authenticated"}', true);
  perform public.confirm_ai_notice();
  insert into check_results values ('the router offers the model', jsonb_array_length(public.ai_pool_candidates('qgen.create')) = 0);
  update private.ai_features set enabled = true where id = 'qgen.create';
  insert into check_results values ('and offers it once the feature is on', public.ai_pool_candidates('qgen.create') -> 0 ->> 'model' = 'm1');
  r := public.ai_reserve('0a000000-0000-0000-0000-000000000005', gen_random_uuid(), 'qgen.create', 500,
        (select id from private.ai_models where model = 'm1'));
  insert into check_results values ('the pilot student can reserve', (r ->> 'ok')::boolean);
  r := public.ai_reserve('0a000000-0000-0000-0000-000000000004', gen_random_uuid(), 'qgen.create', 500,
        (select id from private.ai_models where model = 'm1'));
  insert into check_results values ('a non-pilot student is refused', not (r ->> 'ok')::boolean);

  -- Revoking the pilot, changing terms and stopping all close things again.
  perform pg_temp.as_user(2);
  perform public.admin_pilot_revoke('0a000000-0000-0000-0000-000000000005');
  insert into check_results values ('revoking the pilot removes the allowance', private.ent_int('0a000000-0000-0000-0000-000000000005', 'ai.pool_daily_requests') = 0);
  perform public.admin_provider_terms('groq', true, false, false, 30, 'https://example.test/terms2', 'terms changed');
  insert into check_results values ('changing terms removes eligibility and enablement',
    (select not eligible and not enabled and eligible_by is null from private.ai_providers where code = 'groq'));
  insert into check_results values ('and the router offers nothing', public.ai_pool_candidates('qgen.create') = '[]'::jsonb);

  -- Admin center helpers.
  perform pg_temp.as_user(4);
  insert into check_results values
    ('a student is not an admin', public.am_i_admin() is null),
    ('a student cannot read the audit', pg_temp.denied('select public.admin_audit_recent(10)')),
    ('a student cannot look up another student', pg_temp.denied($q$select public.admin_student_by_email('pilot@example.test')$q$));
  perform pg_temp.as_user(3);
  insert into check_results values
    ('support is told its role', public.am_i_admin() = 'support'),
    ('support can read the audit', jsonb_array_length(public.admin_audit_recent(10)) between 1 and 10),
    ('support cannot look up students', pg_temp.denied($q$select public.admin_student_by_email('pilot@example.test')$q$));
  perform pg_temp.as_user(2);
  insert into check_results values
    ('an admin finds a student by exact email, ignoring case',
      public.admin_student_by_email(' PILOT@example.test ') = '0a000000-0000-0000-0000-000000000005'),
    ('an unknown email finds nothing', public.admin_student_by_email('nobody@example.test') is null),
    ('the audit limit is capped at 100', jsonb_array_length(public.admin_audit_recent(100000)) <= 100);
  insert into check_results values ('lookups are audited', (select count(*) = 2 from private.admin_audit where action = 'student.lookup'));
  insert into check_results values ('the audit view carries a role, not an actor id', public.admin_audit_recent(5)::text !~ '"actor"');

  -- Audit.
  insert into check_results values ('every action was audited',
    (select count(distinct action) >= 8 from private.admin_audit));
  insert into check_results values ('the audit names the actor', (select count(*) = 0 from private.admin_audit where actor is null));
  insert into check_results values ('the audit holds no key or prompt text',
    (select count(*) = 0 from private.admin_audit where (before_value::text || after_value::text) ~* 'bearer|api_key'));
  begin delete from private.admin_audit; insert into check_results values ('the audit cannot be deleted', false);
  exception when others then insert into check_results values ('the audit cannot be deleted', true); end;
end $$;

select name from check_results where not ok order by name;
select count(*) as checks from check_results;
do $$ begin
  if exists (select 1 from check_results where not ok) then raise exception 'AI admin checks failed'; end if;
  if (select count(*) from check_results) < 40 then raise exception 'AI admin checks ran too few checks'; end if;
end $$;
rollback;
