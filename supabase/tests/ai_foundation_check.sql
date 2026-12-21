-- Checks for the entitlements core and the AI pool foundation (Phase 1):
-- privacy, plans and overrides, the eligibility policy, and every rule of ai_reserve / ai_settle / ai_reap.
--   psql -v ON_ERROR_STOP=1 -f supabase/tests/ai_foundation_check.sql
begin;
create temporary table check_results (name text, ok boolean);
grant all on check_results to public;

insert into auth.users (id, email) values
  ('11111111-1111-1111-1111-111111111111', 'a@example.test'),
  ('22222222-2222-2222-2222-222222222222', 'b@example.test'),
  ('33333333-3333-3333-3333-333333333333', 'admin@example.test');

-- ---------------------------------------------------------------------------------------------
-- 1. Nobody but the server can touch the private tables or the server functions.
-- ---------------------------------------------------------------------------------------------
insert into check_results
select 'no API role has a grant on private.' || c.relname, false
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'private' and c.relkind = 'r'
  and exists (select 1 from information_schema.role_table_grants g
               where g.table_schema = 'private' and g.table_name = c.relname
                 and g.grantee in ('anon', 'authenticated', 'public'));

insert into check_results
select 'RLS forced on private.' || c.relname, c.relrowsecurity and c.relforcerowsecurity
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'private' and c.relkind = 'r' and c.relname <> 'push_secrets';

insert into check_results
select 'students cannot run ' || p.proname, not has_function_privilege('authenticated', p.oid, 'execute')
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.proname in ('ai_reserve', 'ai_settle', 'ai_reap');

insert into check_results
select 'the service role can run ' || p.proname, has_function_privilege('service_role', p.oid, 'execute')
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.proname in ('ai_reserve', 'ai_settle', 'ai_reap');

insert into check_results
select 'visitors cannot run ' || p.proname, not has_function_privilege('anon', p.oid, 'execute')
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.proname in ('my_entitlements', 'list_plans', 'my_ai_allowance', 'my_ai_usage',
  'confirm_ai_notice', 'withdraw_ai_notice');

-- Students and visitors cannot read the private schema at all.
do $$
begin
  set local role authenticated;
  begin
    perform 1 from private.plans;
    insert into check_results values ('a student cannot read private.plans', false);
  exception when insufficient_privilege then
    insert into check_results values ('a student cannot read private.plans', true);
  end;
  reset role;
end $$;

-- ---------------------------------------------------------------------------------------------
-- 2. Seeds: pool closed, nothing eligible, a free plan only.
-- ---------------------------------------------------------------------------------------------
insert into check_results values
  ('pool is closed by default', not private.setting_bool('pool_enabled')),
  ('free-only mode is on by default', private.setting_bool('free_only')),
  ('emergency stop is off by default', not private.setting_bool('emergency_stop')),
  ('only the free plan is seeded', (select count(*) = 1 and min(code) = 'free' from private.plans)),
  ('no provider is eligible', not exists (select 1 from private.ai_providers where eligible)),
  ('no provider is enabled', not exists (select 1 from private.ai_providers where enabled)),
  ('no model is enabled', not exists (select 1 from private.ai_models where enabled)),
  ('Learivo allowances reset at midnight Asia/Dhaka', private.setting_text('reset_timezone') = 'Asia/Dhaka');

-- ---------------------------------------------------------------------------------------------
-- 3. The eligibility policy is enforced by the database.
-- ---------------------------------------------------------------------------------------------
do $$
declare gid uuid;
begin
  -- Gemini free tier: human review and training make it ineligible.
  begin
    update private.ai_providers
       set eligible = true, eligible_by = '33333333-3333-3333-3333-333333333333', eligible_at = now(), commercial_ok = true
     where code = 'gemini';
    insert into check_results values ('a provider that trains on data cannot be made eligible', false);
  exception when check_violation then
    insert into check_results values ('a provider that trains on data cannot be made eligible', true);
  end;
  -- Cerebras is a trial, not free.
  begin
    update private.ai_providers
       set eligible = true, eligible_by = '33333333-3333-3333-3333-333333333333', eligible_at = now(),
           commercial_ok = true, human_review = false
     where code = 'cerebras';
    insert into check_results values ('a trial provider cannot be made eligible', false);
  exception when check_violation then
    insert into check_results values ('a trial provider cannot be made eligible', true);
  end;
  -- Groq: unknown training status and no commercial confirmation.
  begin
    update private.ai_providers
       set eligible = true, eligible_by = '33333333-3333-3333-3333-333333333333', eligible_at = now()
     where code = 'groq';
    insert into check_results values ('unknown terms cannot be made eligible', false);
  exception when check_violation then
    insert into check_results values ('unknown terms cannot be made eligible', true);
  end;
  -- Without a recorded owner decision even good terms are refused.
  begin
    update private.ai_providers
       set eligible = true, commercial_ok = true, human_review = false, trains_on_data = false
     where code = 'groq';
    insert into check_results values ('eligibility needs a recorded decision', false);
  exception when check_violation then
    insert into check_results values ('eligibility needs a recorded decision', true);
  end;
  -- Fully documented and decided: allowed (inside this test only; the whole file rolls back).
  update private.ai_providers
     set eligible = true, commercial_ok = true, human_review = false, trains_on_data = false,
         eligible_by = '33333333-3333-3333-3333-333333333333', eligible_at = now()
   where code = 'groq';
  insert into check_results values ('a fully documented, decided provider can be eligible',
    (select eligible from private.ai_providers where code = 'groq'));
end $$;

-- ---------------------------------------------------------------------------------------------
-- 4. Plans, overrides and subscriptions resolve in the right order.
-- ---------------------------------------------------------------------------------------------
insert into private.plans (code, name) values ('pro', 'Pro');
insert into private.plan_entitlements (plan_id, key, int_value)
  select id, 'ai.pool_daily_requests', 30 from private.plans where code = 'pro';

insert into check_results values
  ('a student with no subscription is on the free plan',
    private.current_plan_id('11111111-1111-1111-1111-111111111111') = (select id from private.plans where code = 'free')),
  ('free plan grants 3 requests a day',
    private.ent_int('11111111-1111-1111-1111-111111111111', 'ai.pool_daily_requests') = 3),
  ('a key nobody set falls back to the catalog default',
    private.ent_int('11111111-1111-1111-1111-111111111111', 'ai.pool_max_concurrent') = 2);

-- An unknown entitlement key is refused by the database.
do $$
begin
  begin
    insert into private.plan_entitlements (plan_id, key, int_value)
      select id, 'ai.typo_key', 1 from private.plans where code = 'pro';
    insert into check_results values ('an undeclared entitlement key is refused', false);
  exception when foreign_key_violation then
    insert into check_results values ('an undeclared entitlement key is refused', true);
  end;
end $$;

insert into private.subscriptions (user_id, plan_id, status, source, period_end)
  select '11111111-1111-1111-1111-111111111111', id, 'active', 'admin', now() + interval '10 days'
  from private.plans where code = 'pro';
insert into check_results values
  ('an active subscription changes the plan',
    private.ent_int('11111111-1111-1111-1111-111111111111', 'ai.pool_daily_requests') = 30),
  ('a plan value the plan does not set falls back to the free plan',
    private.ent_int('11111111-1111-1111-1111-111111111111', 'ai.pool_monthly_requests') = 60),
  ('another student stays on free',
    private.ent_int('22222222-2222-2222-2222-222222222222', 'ai.pool_daily_requests') = 3);

-- Only one open subscription per student.
do $$
begin
  begin
    insert into private.subscriptions (user_id, plan_id, status, source, period_end)
      select '11111111-1111-1111-1111-111111111111', id, 'active', 'payment', now() + interval '10 days'
      from private.plans where code = 'free';
    insert into check_results values ('a second open subscription is refused', false);
  exception when unique_violation then
    insert into check_results values ('a second open subscription is refused', true);
  end;
end $$;

-- Expiry and grace.
update private.subscriptions set period_end = now() - interval '1 day'
 where user_id = '11111111-1111-1111-1111-111111111111';
insert into check_results values
  ('an expired subscription falls back to free',
    private.ent_int('11111111-1111-1111-1111-111111111111', 'ai.pool_daily_requests') = 3);
update private.subscriptions set status = 'past_due', grace_until = now() + interval '2 days'
 where user_id = '11111111-1111-1111-1111-111111111111';
insert into check_results values
  ('a past-due subscription keeps access during the grace period',
    private.ent_int('11111111-1111-1111-1111-111111111111', 'ai.pool_daily_requests') = 30);
update private.subscriptions set grace_until = now() - interval '1 hour'
 where user_id = '11111111-1111-1111-1111-111111111111';
insert into check_results values
  ('access ends when the grace period ends',
    private.ent_int('11111111-1111-1111-1111-111111111111', 'ai.pool_daily_requests') = 3);

-- Overrides win, and expire.
insert into private.entitlement_overrides (user_id, key, int_value, expires_at)
  values ('22222222-2222-2222-2222-222222222222', 'ai.pool_daily_requests', 100, now() + interval '1 day');
insert into check_results values
  ('an override beats the plan', private.ent_int('22222222-2222-2222-2222-222222222222', 'ai.pool_daily_requests') = 100);
update private.entitlement_overrides set expires_at = now() - interval '1 minute';
insert into check_results values
  ('an expired override is ignored', private.ent_int('22222222-2222-2222-2222-222222222222', 'ai.pool_daily_requests') = 3);

-- The audit log is append-only.
insert into private.admin_audit (actor, action, target) values ('33333333-3333-3333-3333-333333333333', 'test', 'x');
do $$
begin
  begin
    update private.admin_audit set action = 'changed';
    insert into check_results values ('the audit log cannot be edited', false);
  exception when insufficient_privilege then
    insert into check_results values ('the audit log cannot be edited', true);
  end;
  begin
    delete from private.admin_audit;
    insert into check_results values ('the audit log cannot be deleted from', false);
  exception when insufficient_privilege then
    insert into check_results values ('the audit log cannot be deleted from', true);
  end;
  begin
    truncate private.admin_audit;
    insert into check_results values ('the audit log cannot be truncated', false);
  exception when insufficient_privilege then
    insert into check_results values ('the audit log cannot be truncated', true);
  end;
end $$;

-- ---------------------------------------------------------------------------------------------
-- 5. What a signed-in student can read.
-- ---------------------------------------------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', true);
do $$
declare e jsonb;
begin
  e := public.my_entitlements();
  insert into check_results values
    ('my_entitlements shows the free plan', e #>> '{plan,code}' = 'free'),
    ('my_entitlements lists the AI keys', (e -> 'entitlements' ->> 'ai.pool_daily_requests')::int = 3),
    ('list_plans shows plans without private details', jsonb_typeof(public.list_plans()) = 'array'
       and public.list_plans()::text not like '%gateway%');
  insert into check_results values
    ('my_ai_allowance says the pool is closed', (public.my_ai_allowance() ->> 'pool_open')::boolean = false),
    ('my_ai_allowance starts at zero used', (public.my_ai_allowance() #>> '{day,requests_used}')::int = 0);
end $$;
reset role;

set local role anon;
do $$
begin
  begin
    perform public.my_entitlements();
    insert into check_results values ('a visitor cannot read entitlements', false);
  exception when insufficient_privilege then
    insert into check_results values ('a visitor cannot read entitlements', true);
  end;
end $$;
reset role;

-- ---------------------------------------------------------------------------------------------
-- 6. ai_reserve / ai_settle / ai_reap.
-- ---------------------------------------------------------------------------------------------
-- A usable (test-only) eligible model with known limits: 10 a minute, 100 a day, 8000 and 200000 tokens.
update private.ai_providers
   set enabled = true, eligible = true, price_class = 'free', commercial_ok = true, human_review = false,
       trains_on_data = false, eligible_by = '33333333-3333-3333-3333-333333333333', eligible_at = now()
 where code = 'groq';
insert into private.ai_models (id, provider_id, model, enabled, price_class, rpm, rpd, tpm, tpd, verified_at)
  select 'aa000000-0000-0000-0000-000000000001', id, 'test-model', true, 'free', 10, 100, 8000, 200000, current_date
  from private.ai_providers where code = 'groq';
update private.ai_features set enabled = true where id = 'qgen.create';

create temporary table r (n text, res jsonb);
grant all on r to public;

do $$
declare
  a constant uuid := '11111111-1111-1111-1111-111111111111';
  b constant uuid := '22222222-2222-2222-2222-222222222222';
  m constant uuid := 'aa000000-0000-0000-0000-000000000001';
  x jsonb;
  c record;
  d date := (now() at time zone 'Asia/Dhaka')::date;
begin
  -- Pool closed.
  x := public.ai_reserve(a, gen_random_uuid(), 'qgen.create', 1000, m);
  insert into check_results values ('a closed pool refuses', x ->> 'reason' = 'pool_closed');

  update private.system_settings set value = 'true'::jsonb where key = 'pool_enabled';

  -- No consent yet.
  x := public.ai_reserve(a, gen_random_uuid(), 'qgen.create', 1000, m);
  insert into check_results values ('no consent is refused', x ->> 'reason' = 'consent_required');
  insert into private.user_ai_consent (user_id, adult_confirmed, notice_version)
    values (a, true, 'old-version'), (b, true, private.setting_text('notice_version'));
  x := public.ai_reserve(a, gen_random_uuid(), 'qgen.create', 1000, m);
  insert into check_results values ('consent to an old notice version is refused', x ->> 'reason' = 'consent_required');
  update private.user_ai_consent set notice_version = private.setting_text('notice_version') where user_id = a;

  -- Emergency stop.
  update private.system_settings set value = 'true'::jsonb where key = 'emergency_stop';
  x := public.ai_reserve(a, gen_random_uuid(), 'qgen.create', 1000, m);
  insert into check_results values ('the emergency stop refuses', x ->> 'reason' = 'emergency_stop');
  update private.system_settings set value = 'false'::jsonb where key = 'emergency_stop';

  -- Gates on the feature and the model.
  x := public.ai_reserve(a, gen_random_uuid(), 'no.such.feature', 1000, m);
  insert into check_results values ('an unknown feature is refused', x ->> 'reason' = 'feature_disabled');
  x := public.ai_reserve(a, gen_random_uuid(), 'qgen.create', 9000, m);
  insert into check_results values ('a request over the feature size is refused', x ->> 'reason' = 'too_large');
  x := public.ai_reserve(a, gen_random_uuid(), 'qgen.create', 7000, m);
  insert into check_results values ('a request bigger than a minute of the model is refused', x ->> 'reason' = 'too_large');
  x := public.ai_reserve(a, gen_random_uuid(), 'qgen.create', 1000, 'bb000000-0000-0000-0000-000000000009');
  insert into check_results values ('an unknown model is refused', x ->> 'reason' = 'model_unavailable');

  update private.ai_providers set eligible = false where code = 'groq';
  x := public.ai_reserve(a, gen_random_uuid(), 'qgen.create', 1000, m);
  insert into check_results values ('a provider that is not eligible is refused', x ->> 'reason' = 'model_unavailable');
  update private.ai_providers set eligible = true where code = 'groq';

  update private.ai_models set price_class = 'paid' where id = m;
  x := public.ai_reserve(a, gen_random_uuid(), 'qgen.create', 1000, m);
  insert into check_results values ('free-only blocks a paid model', x ->> 'reason' = 'not_free');
  update private.ai_models set price_class = 'free' where id = m;

  update private.ai_models set tpd = null where id = m;
  x := public.ai_reserve(a, gen_random_uuid(), 'qgen.create', 1000, m);
  insert into check_results values ('unknown model limits are refused', x ->> 'reason' = 'unknown_limits');
  update private.ai_models set tpd = 200000 where id = m;

  update private.ai_models set paused_until = now() + interval '5 minutes' where id = m;
  x := public.ai_reserve(a, gen_random_uuid(), 'qgen.create', 1000, m);
  insert into check_results values ('a paused model is refused', x ->> 'reason' = 'model_paused');
  update private.ai_models set paused_until = null where id = m;

  -- None of the refusals above may have counted anything.
  insert into check_results values ('refusals before counting leave counters untouched',
    not exists (select 1 from private.usage_counters where user_id = a));

  -- A normal reservation counts once.
  declare id1 uuid := gen_random_uuid();
  begin
    x := public.ai_reserve(a, id1, 'qgen.create', 1000, m);
    insert into check_results values ('a normal request is reserved', x ->> 'state' = 'reserved');
    select * into c from private.usage_counters where user_id = a and scope = 'day' and window_start = d;
    insert into check_results values ('reserve counts the request, tokens and in-flight use',
      c.requests = 1 and c.tokens = 1000 and c.inflight = 1);
    insert into check_results values ('reserve counts the month too',
      (select requests = 1 and tokens = 1000 from private.usage_counters where user_id = a and scope = 'month'
        and window_start = date_trunc('month', now() at time zone 'Asia/Dhaka')::date));
    insert into check_results values ('reserve counts the pool',
      (select requests = 1 and tokens = 1000 from private.pool_counters where model_id = m and scope = 'day'));

    -- The same request id again: no second charge.
    x := public.ai_reserve(a, id1, 'qgen.create', 1000, m);
    insert into check_results values ('the same request id is "in progress", not charged twice',
      x ->> 'state' = 'in_progress'
      and (select requests from private.usage_counters where user_id = a and scope = 'day' and window_start = d) = 1);
    -- Another student cannot use the same request id to touch it.
    x := public.ai_reserve(b, id1, 'qgen.create', 1000, m);
    insert into check_results values ('another student with the same id gets their own reservation', x ->> 'state' = 'reserved');
    perform public.ai_settle(b, id1, 'provider_error', null, null, 'groq', 'test-model', 10, 0);

    -- Settle with real provider numbers.
    x := public.ai_settle(a, id1, 'ok', 300, 400, 'groq', 'test-model', 1200, 0);
    insert into check_results values ('settle accepts the provider usage', x ->> 'usage_source' = 'provider');
    select * into c from private.usage_counters where user_id = a and scope = 'day' and window_start = d;
    insert into check_results values ('settle replaces the estimate with the real tokens and frees the slot',
      c.requests = 1 and c.tokens = 700 and c.inflight = 0);
    insert into check_results values ('settle corrects the pool tokens',
      (select tokens from private.pool_counters where model_id = m and scope = 'day') = 700 + 1000);  -- plus the other student's failed call, which the pool keeps

    -- Settle twice changes nothing.
    x := public.ai_settle(a, id1, 'ok', 5000, 5000, 'groq', 'test-model', 1200, 0);
    select * into c from private.usage_counters where user_id = a and scope = 'day' and window_start = d;
    insert into check_results values ('a second settle changes nothing',
      x ->> 'state' = 'already_settled' and c.tokens = 700);
    insert into check_results values ('one ledger row per request',
      (select count(*) from private.ai_usage where user_id = a and request_id = id1) = 1);
  end;

  -- Settle without usage keeps the estimate and says so.
  declare id2 uuid := gen_random_uuid();
  begin
    perform public.ai_reserve(a, id2, 'qgen.create', 500, m);
    x := public.ai_settle(a, id2, 'ok', null, null, 'groq', 'test-model', 800, 0);
    insert into check_results values ('no provider usage keeps the estimate and marks it',
      x ->> 'usage_source' = 'estimate'
      and (select usage_source from private.ai_usage where user_id = a and request_id = id2) = 'estimate'
      and (select tokens from private.usage_counters where user_id = a and scope = 'day' and window_start = d) = 1200);
  end;

  -- Provider failure refunds the student; the pool keeps the charge.
  declare id3 uuid := gen_random_uuid(); before_pool bigint; before_req int;
  begin
    select requests into before_req from private.usage_counters where user_id = a and scope = 'day' and window_start = d;
    perform public.ai_reserve(a, id3, 'qgen.create', 600, m);
    select tokens into before_pool from private.pool_counters where model_id = m and scope = 'day';
    perform public.ai_settle(a, id3, 'provider_error', null, null, 'groq', 'test-model', 30000, 2);
    select * into c from private.usage_counters where user_id = a and scope = 'day' and window_start = d;
    insert into check_results values ('a provider failure refunds the student',
      c.requests = before_req and c.tokens = 1200 and c.inflight = 0);
    insert into check_results values ('a provider failure keeps the pool charge',
      (select tokens from private.pool_counters where model_id = m and scope = 'day') = before_pool);
    insert into check_results values ('a failed call is in the ledger with zero tokens',
      (select status = 'provider_error' and tokens_in + tokens_out = 0 and retries = 2
         from private.ai_usage where user_id = a and request_id = id3));
  end;

  -- A student error keeps the request, refunds the tokens.
  declare id4 uuid := gen_random_uuid(); before_req int;
  begin
    select requests into before_req from private.usage_counters where user_id = a and scope = 'day' and window_start = d;
    perform public.ai_reserve(a, id4, 'qgen.create', 600, m);
    perform public.ai_settle(a, id4, 'user_error', null, null, 'groq', 'test-model', 5, 0);
    select * into c from private.usage_counters where user_id = a and scope = 'day' and window_start = d;
    insert into check_results values ('a student error keeps the request and refunds the tokens',
      c.requests = before_req + 1 and c.tokens = 1200 and c.inflight = 0);
  end;

  -- The student has used 3 requests today (ok, ok, user_error). The fourth is refused.
  x := public.ai_reserve(a, gen_random_uuid(), 'qgen.create', 100, m);
  insert into check_results values ('the daily request limit refuses the next request',
    x ->> 'reason' = 'daily_limit');
  select * into c from private.usage_counters where user_id = a and scope = 'day' and window_start = d;
  insert into check_results values ('a refused request leaves no partial charge',
    c.requests = 3 and c.tokens = 1200 and c.inflight = 0
    and (select requests from private.pool_counters where model_id = m and scope = 'day') = 5);
end $$;

-- Reaping: a reservation nobody settled is released after it expires.
do $$
declare
  b constant uuid := '22222222-2222-2222-2222-222222222222';
  m constant uuid := 'aa000000-0000-0000-0000-000000000001';
  d date := (now() at time zone 'Asia/Dhaka')::date;
  id5 uuid := gen_random_uuid();
  x jsonb; c record; n int; pool_before bigint;
begin
  x := public.ai_reserve(b, id5, 'qgen.create', 900, m);
  select tokens into pool_before from private.pool_counters where model_id = m and scope = 'day';
  insert into check_results values ('a second student can reserve', x ->> 'state' = 'reserved');

  n := public.ai_reap();
  insert into check_results values ('reap leaves a fresh reservation alone', n = 0);

  update private.ai_reservations set expires_at = now() - interval '1 second' where user_id = b and request_id = id5;
  n := public.ai_reap();
  select * into c from private.usage_counters where user_id = b and scope = 'day' and window_start = d;
  insert into check_results values ('reap releases an abandoned reservation',
    n = 1 and c.requests = 0 and c.tokens = 0 and c.inflight = 0);
  insert into check_results values ('reap does not refund the pool',
    (select tokens from private.pool_counters where model_id = m and scope = 'day') = pool_before);
  insert into check_results values ('the reservation is marked expired',
    (select status from private.ai_reservations where user_id = b and request_id = id5) = 'expired');

  -- A slow reply after expiry is still recorded and charged.
  x := public.ai_settle(b, id5, 'ok', 100, 200, 'groq', 'test-model', 90000, 1);
  select * into c from private.usage_counters where user_id = b and scope = 'day' and window_start = d;
  insert into check_results values ('a late reply after expiry is charged once',
    x ->> 'state' = 'settled' and c.requests = 1 and c.tokens = 300 and c.inflight = 0);
  x := public.ai_settle(b, id5, 'ok', 100, 200, 'groq', 'test-model', 90000, 1);
  select * into c from private.usage_counters where user_id = b and scope = 'day' and window_start = d;
  insert into check_results values ('and not charged again', c.requests = 1 and c.tokens = 300);

  -- Unknown request ids are reported, not invented.
  x := public.ai_settle(b, gen_random_uuid(), 'ok', 1, 1, 'groq', 'test-model', 1, 0);
  insert into check_results values ('settling an unknown request does nothing', x ->> 'state' = 'unknown_request');
end $$;

-- Concurrency cap and the pool limits.
do $$
declare
  m constant uuid := 'aa000000-0000-0000-0000-000000000001';
  u constant uuid := '33333333-3333-3333-3333-333333333333';
  x jsonb; i int; ok_count int := 0;
begin
  insert into private.user_ai_consent (user_id, adult_confirmed, notice_version)
    values (u, true, private.setting_text('notice_version'));
  insert into private.entitlement_overrides (user_id, key, int_value) values
    (u, 'ai.pool_daily_requests', 50), (u, 'ai.pool_monthly_requests', 500),
    (u, 'ai.pool_daily_tokens', 100000), (u, 'ai.pool_monthly_tokens', 1000000), (u, 'ai.pool_max_concurrent', 2);
  for i in 1..5 loop
    x := public.ai_reserve(u, gen_random_uuid(), 'qgen.create', 100, m);
    if (x ->> 'ok')::boolean then ok_count := ok_count + 1; end if;
  end loop;
  insert into check_results values ('only 2 requests run at the same time per student', ok_count = 2);
  insert into check_results values ('the 3rd is told the student is busy',
    public.ai_reserve(u, gen_random_uuid(), 'qgen.create', 100, m) ->> 'reason' = 'busy');
end $$;

-- A monthly limit stricter than the daily one wins and leaves no half-charge.
do $$
declare
  m constant uuid := 'aa000000-0000-0000-0000-000000000001';
  u constant uuid := '33333333-3333-3333-3333-333333333333';
  d date := (now() at time zone 'Asia/Dhaka')::date;
  x jsonb; c_before record; c_after record;
begin
  update private.ai_reservations set expires_at = now() - interval '1 second' where user_id = u and status = 'reserved';
  perform public.ai_reap();
  update private.entitlement_overrides set int_value = 1 where user_id = u and key = 'ai.pool_monthly_requests';
  update private.usage_counters set requests = 1 where user_id = u and scope = 'month';
  select requests, tokens into c_before from private.usage_counters where user_id = u and scope = 'day' and window_start = d;
  x := public.ai_reserve(u, gen_random_uuid(), 'qgen.create', 100, m);
  select requests, tokens into c_after from private.usage_counters where user_id = u and scope = 'day' and window_start = d;
  insert into check_results values ('the monthly limit refuses even when the daily one would allow',
    x ->> 'reason' = 'monthly_limit');
  insert into check_results values ('a month refusal undoes the day increment', c_before = c_after);
end $$;

-- The pool itself runs out (80% of 100 requests a day = 80).
do $$
declare
  m constant uuid := 'aa000000-0000-0000-0000-000000000001';
  x jsonb;
begin
  update private.pool_counters set requests = 80 where model_id = m and scope = 'day';
  update private.entitlement_overrides set int_value = 500 where key = 'ai.pool_monthly_requests';
  update private.entitlement_overrides set int_value = 50 where key = 'ai.pool_daily_requests';
  update private.entitlement_overrides set int_value = 100000 where key = 'ai.pool_daily_tokens';
  x := public.ai_reserve('33333333-3333-3333-3333-333333333333', gen_random_uuid(), 'qgen.create', 100, m);
  insert into check_results values ('a full pool refuses with pool_full', x ->> 'reason' = 'pool_full');
end $$;

-- A student's own data is removed with the account (cascade) and nobody else's is touched.
do $$
begin
  delete from auth.users where id = '22222222-2222-2222-2222-222222222222';
  insert into check_results values ('deleting an account removes its AI rows',
    not exists (select 1 from private.ai_usage where user_id = '22222222-2222-2222-2222-222222222222')
    and not exists (select 1 from private.usage_counters where user_id = '22222222-2222-2222-2222-222222222222')
    and not exists (select 1 from private.user_ai_consent where user_id = '22222222-2222-2222-2222-222222222222'));
  -- The person who approved a provider can delete their own account without breaking the registry.
  delete from auth.users where id = '33333333-3333-3333-3333-333333333333';
  insert into check_results values ('deleting the approving admin keeps the provider decision valid',
    (select eligible and eligible_by = '33333333-3333-3333-3333-333333333333' from private.ai_providers where code = 'groq'));
  insert into check_results values ('and keeps other students',
    exists (select 1 from private.ai_usage where user_id = '11111111-1111-1111-1111-111111111111'));
end $$;

select name, ok from check_results where not ok order by name;
select count(*) as checks from check_results;
do $$ begin
  if exists (select 1 from check_results where not ok) then raise exception 'AI foundation checks failed'; end if;
  if (select count(*) from check_results) < 70 then raise exception 'AI foundation checks ran too few checks'; end if;
end $$;
rollback;
