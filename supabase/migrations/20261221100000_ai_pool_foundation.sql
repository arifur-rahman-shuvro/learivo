-- Learivo AI pool foundation (Phase 1 of the AI, subscription and admin blueprint).
--
-- The registry of AI providers, models and features; the student's consent; the atomic quota
-- functions ai_reserve / ai_settle / ai_reap; the usage ledger; and background-job tables for
-- long tasks. NOTHING here calls a provider. The pool is closed (system_settings.pool_enabled is
-- false) and every provider is marked not eligible, so no student can reach it until the owner
-- records a decision. BYOK (a student's own key) never touches any of this.
--
-- Rules the database enforces on its own:
--   * a provider can only be marked eligible when it is documented free, commercial use is
--     confirmed, it does not train on or have people read prompts, its terms were read and an
--     owner decided (the check on private.ai_providers);
--   * a reservation is idempotent per student and request id, limits are checked and counted in
--     one statement under a row lock, and no transaction stays open during a provider call;
--   * abandoned reservations are released by ai_reap(); a second ai_settle changes nothing.
--
-- Additive only. To undo (usage history in these tables is lost; nothing else depends on them):
--   drop function public.ai_reserve(uuid, uuid, text, integer, uuid);
--   drop function public.ai_settle(uuid, uuid, text, integer, integer, text, text, integer, integer);
--   drop function public.ai_reap(); drop function public.my_ai_allowance(); drop function public.my_ai_usage(integer);
--   drop function public.confirm_ai_notice(); drop function public.withdraw_ai_notice();
--   drop table private.ai_job_steps, private.ai_jobs, private.ai_usage, private.pool_counters,
--     private.usage_counters, private.ai_reservations, private.user_ai_consent, private.ai_features,
--     private.ai_models, private.ai_providers cascade;

-- ---------------------------------------------------------------------------------------------
-- Registry: providers, models, features.
-- ---------------------------------------------------------------------------------------------
create table private.ai_providers (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[a-z][a-z0-9_-]{1,30}$'),
  label text not null,
  base_url text not null default '',
  -- The NAME of the server secret that holds the key. The key itself is never stored here.
  secret_name text not null default '',
  enabled boolean not null default false,
  price_class text not null default 'unknown' check (price_class in ('free', 'trial', 'paid', 'unknown')),
  commercial_ok boolean,
  min_user_age integer check (min_user_age is null or min_user_age between 0 and 25),
  blocked_regions text[] not null default '{}',
  retention_days integer check (retention_days is null or retention_days >= 0),
  human_review boolean,
  trains_on_data boolean,
  terms_url text not null default '',
  terms_verified_at date,
  notes text not null default '',
  eligible boolean not null default false,
  -- Who decided. Kept as a plain id (no foreign key) so deleting that person's account never breaks the policy.
  eligible_by uuid,
  eligible_at timestamptz,
  created_at timestamptz not null default now(),
  -- The eligibility policy, enforced by the database: unknown or unfavourable terms can never be "eligible".
  constraint provider_eligibility_policy check (
    not eligible or (
      price_class = 'free'
      and commercial_ok is true
      and human_review is false
      and trains_on_data is false
      and terms_verified_at is not null
      and terms_url <> ''
      and eligible_by is not null
      and eligible_at is not null)
  )
);

create table private.ai_models (
  id uuid primary key default gen_random_uuid(),
  provider_id uuid not null references private.ai_providers (id) on delete cascade,
  model text not null check (char_length(model) between 1 and 120),
  tasks text[] not null default '{}',
  context_tokens integer check (context_tokens is null or context_tokens > 0),
  priority integer not null default 100,
  enabled boolean not null default false,
  price_class text not null default 'unknown' check (price_class in ('free', 'trial', 'paid', 'unknown')),
  -- Documented provider limits. Unknown (null) means the pool refuses to use the model.
  rpm integer check (rpm is null or rpm > 0),
  rpd integer check (rpd is null or rpd > 0),
  tpm integer check (tpm is null or tpm > 0),
  tpd integer check (tpd is null or tpd > 0),
  health text not null default 'unknown' check (health in ('unknown', 'ok', 'degraded', 'down')),
  paused_until timestamptz,
  verified_at date,
  source_url text not null default '',
  created_at timestamptz not null default now(),
  unique (provider_id, model)
);

create table private.ai_features (
  id text primary key check (id ~ '^[a-z][a-z0-9_.]{1,40}$'),
  label text not null,
  task_type text not null check (task_type in ('explain', 'generate', 'summarize', 'reason', 'plan')),
  enabled boolean not null default false,
  max_est_tokens integer not null default 8000 check (max_est_tokens between 1 and 200000),
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------------------------
-- The student's consent to the AI notice (prompts leave Learivo) and their adult confirmation.
-- ---------------------------------------------------------------------------------------------
create table private.user_ai_consent (
  user_id uuid primary key references auth.users (id) on delete cascade,
  adult_confirmed boolean not null,
  notice_version text not null,
  confirmed_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------------------------
-- Quota machinery.
-- ---------------------------------------------------------------------------------------------
create table private.ai_reservations (
  user_id uuid not null references auth.users (id) on delete cascade,
  request_id uuid not null,
  feature text not null,
  model_id uuid references private.ai_models (id) on delete set null,
  est_tokens integer not null check (est_tokens > 0),
  status text not null default 'reserved' check (status in ('reserved', 'settled', 'refused', 'expired')),
  refuse_reason text,
  day_start date not null,
  month_start date not null,
  pool_day_start timestamptz not null,
  pool_min_start timestamptz not null,
  expires_at timestamptz not null,
  created_at timestamptz not null default now(),
  settled_at timestamptz,
  primary key (user_id, request_id)
);
create index ai_reservations_open on private.ai_reservations (expires_at) where status = 'reserved';

create table private.usage_counters (
  user_id uuid not null references auth.users (id) on delete cascade,
  scope text not null check (scope in ('day', 'month')),
  window_start date not null,
  requests integer not null default 0 check (requests >= 0),
  tokens bigint not null default 0 check (tokens >= 0),
  inflight integer not null default 0 check (inflight >= 0),
  primary key (user_id, scope, window_start)
);

create table private.pool_counters (
  model_id uuid not null references private.ai_models (id) on delete cascade,
  scope text not null check (scope in ('minute', 'day')),
  window_start timestamptz not null,
  requests integer not null default 0 check (requests >= 0),
  tokens bigint not null default 0 check (tokens >= 0),
  primary key (model_id, scope, window_start)
);

-- The ledger: one row per provider attempt. Token counts come from the provider's reply only.
-- Prompts and answers are never stored.
create table private.ai_usage (
  id bigint generated always as identity primary key,
  request_id uuid not null,
  user_id uuid not null references auth.users (id) on delete cascade,
  feature text not null,
  provider text not null default '',
  model text not null default '',
  tokens_in integer not null default 0 check (tokens_in >= 0),
  tokens_out integer not null default 0 check (tokens_out >= 0),
  usage_source text not null check (usage_source in ('provider', 'estimate')),
  cost_estimate_minor integer,
  ms integer check (ms is null or ms >= 0),
  status text not null check (status in ('ok', 'provider_error', 'user_error')),
  retries integer not null default 0 check (retries >= 0),
  plan_code text not null default '',
  created_at timestamptz not null default now(),
  unique (user_id, request_id)
);
create index ai_usage_user_time on private.ai_usage (user_id, created_at desc);

-- Long tasks run as background jobs, one provider call per step (used from Phase 2).
create table private.ai_jobs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  feature text not null,
  status text not null default 'pending' check (status in ('pending', 'running', 'done', 'failed', 'canceled')),
  total_steps integer not null check (total_steps between 1 and 200),
  cursor integer not null default 0 check (cursor >= 0),
  cancel_requested boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '24 hours'
);
create trigger ai_jobs_updated before update on private.ai_jobs
  for each row execute function public.set_updated_at();
create index ai_jobs_user on private.ai_jobs (user_id);

create table private.ai_job_steps (
  job_id uuid not null references private.ai_jobs (id) on delete cascade,
  idx integer not null check (idx >= 0),
  status text not null default 'pending' check (status in ('pending', 'running', 'done', 'failed', 'canceled')),
  result_text text,
  updated_at timestamptz not null default now(),
  primary key (job_id, idx)
);

alter table private.ai_providers enable row level security;
alter table private.ai_models enable row level security;
alter table private.ai_features enable row level security;
alter table private.user_ai_consent enable row level security;
alter table private.ai_reservations enable row level security;
alter table private.usage_counters enable row level security;
alter table private.pool_counters enable row level security;
alter table private.ai_usage enable row level security;
alter table private.ai_jobs enable row level security;
alter table private.ai_job_steps enable row level security;
alter table private.ai_providers force row level security;
alter table private.ai_models force row level security;
alter table private.ai_features force row level security;
alter table private.user_ai_consent force row level security;
alter table private.ai_reservations force row level security;
alter table private.usage_counters force row level security;
alter table private.pool_counters force row level security;
alter table private.ai_usage force row level security;
alter table private.ai_jobs force row level security;
alter table private.ai_job_steps force row level security;
revoke all on all tables in schema private from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------
-- Seeds: what the first review found (2026-12-20/21). Nothing is enabled or eligible.
-- ---------------------------------------------------------------------------------------------
insert into private.ai_providers
  (code, label, base_url, secret_name, price_class, commercial_ok, min_user_age, blocked_regions,
   retention_days, human_review, trains_on_data, terms_url, terms_verified_at, notes)
values
  ('gemini', 'Google Gemini (free tier)', 'https://generativelanguage.googleapis.com', 'GEMINI_API_KEY',
   'free', null, 18, '{EEA,UK,CH}', null, true, true,
   'https://ai.google.dev/gemini-api/terms', '2026-12-20',
   'Free-tier content may be used to improve Google products and read by human reviewers; not for the EEA; not for apps likely used by under-18s.'),
  ('groq', 'Groq', 'https://api.groq.com/openai/v1', 'GROQ_API_KEY',
   'free', null, 18, '{}', 30, false, null,
   'https://console.groq.com/docs/legal/services-agreement', '2026-12-20',
   'Needs written confirmation that a student-facing app may use the free plan. Users must be 18 or older; services described as not for consumer use; limits are per organisation.'),
  ('cerebras', 'Cerebras', 'https://api.cerebras.ai/v1', 'CEREBRAS_API_KEY',
   'trial', null, 13, '{}', null, null, false,
   'https://www.cerebras.ai/terms-of-service', '2026-12-20',
   'The free option is a $5 credit that expires after 30 days and needs a verified payment method: a trial, not a free tier.'),
  ('openrouter', 'OpenRouter (free models)', 'https://openrouter.ai/api/v1', 'OPENROUTER_API_KEY',
   'free', null, null, '{}', null, null, null,
   'https://openrouter.ai/docs/guides/privacy/logging', '2026-12-20',
   'Training and retention depend on the underlying provider. Each model needs a data-policy check; unknown means fail.');

insert into private.ai_features (id, label, task_type, max_est_tokens) values
  ('qgen.create', 'Create questions from a topic', 'generate', 8000),
  ('qgen.plan', 'Plan coverage, then create questions in batches', 'plan', 8000);

-- ---------------------------------------------------------------------------------------------
-- Student-facing functions: consent, allowance meter, own usage.
-- ---------------------------------------------------------------------------------------------
create function public.confirm_ai_notice()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Not signed in' using errcode = '28000';
  end if;
  insert into private.user_ai_consent (user_id, adult_confirmed, notice_version, confirmed_at)
  values (auth.uid(), true, private.setting_text('notice_version'), now())
  on conflict (user_id) do update
    set adult_confirmed = true, notice_version = excluded.notice_version, confirmed_at = now();
end;
$$;

create function public.withdraw_ai_notice()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Not signed in' using errcode = '28000';
  end if;
  delete from private.user_ai_consent where user_id = auth.uid();
end;
$$;

create function public.my_ai_allowance()
returns jsonb
language plpgsql stable
security definer
set search_path = ''
as $$
declare
  u uuid := auth.uid();
  tz text := private.setting_text('reset_timezone');
  d date := (now() at time zone tz)::date;
  m date := date_trunc('month', now() at time zone tz)::date;
  dc private.usage_counters;
  mc private.usage_counters;
begin
  if u is null then
    raise exception 'Not signed in' using errcode = '28000';
  end if;
  select * into dc from private.usage_counters where user_id = u and scope = 'day' and window_start = d;
  select * into mc from private.usage_counters where user_id = u and scope = 'month' and window_start = m;
  return jsonb_build_object(
    'pool_open', private.setting_bool('pool_enabled') and not private.setting_bool('emergency_stop'),
    'consented', exists (select 1 from private.user_ai_consent c
                          where c.user_id = u and c.adult_confirmed
                            and c.notice_version = private.setting_text('notice_version')),
    'notice_version', private.setting_text('notice_version'),
    'timezone', tz,
    'day', jsonb_build_object(
      'window_start', d,
      'requests_used', coalesce(dc.requests, 0), 'requests_limit', private.ent_int(u, 'ai.pool_daily_requests'),
      'tokens_used', coalesce(dc.tokens, 0), 'tokens_limit', private.ent_int(u, 'ai.pool_daily_tokens')),
    'month', jsonb_build_object(
      'window_start', m,
      'requests_used', coalesce(mc.requests, 0), 'requests_limit', private.ent_int(u, 'ai.pool_monthly_requests'),
      'tokens_used', coalesce(mc.tokens, 0), 'tokens_limit', private.ent_int(u, 'ai.pool_monthly_tokens'))
  );
end;
$$;

create function public.my_ai_usage(p_limit integer default 50)
returns jsonb
language plpgsql stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Not signed in' using errcode = '28000';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'feature', x.feature, 'provider', x.provider, 'model', x.model,
      'tokens', x.tokens_in + x.tokens_out, 'source', x.usage_source, 'status', x.status, 'at', x.created_at)
      order by x.created_at desc)
    from (select * from private.ai_usage where user_id = auth.uid()
           order by created_at desc limit least(greatest(coalesce(p_limit, 50), 1), 200)) x), '[]'::jsonb);
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- ai_reserve: one short transaction that either reserves quota or refuses. Server only.
--   Returns {ok, state, reason}. state is reserved, refused, in_progress, already_done or expired.
-- ---------------------------------------------------------------------------------------------
create function public.ai_reserve(
  p_user uuid, p_request_id uuid, p_feature text, p_est_tokens integer, p_model uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  tz text := private.setting_text('reset_timezone');
  v_day date := (now() at time zone tz)::date;
  v_month date := date_trunc('month', now() at time zone tz)::date;
  v_pool_day timestamptz := date_trunc('day', now() at time zone 'UTC') at time zone 'UTC';
  v_min timestamptz := date_trunc('minute', now());
  v_margin integer := greatest(least(private.setting_int('pool_margin_percent'), 100), 1);
  v_inserted integer;
  v_old record;
  v_feature private.ai_features;
  v_model private.ai_models;
  v_prov private.ai_providers;
  v_lim_dr integer; v_lim_mr integer; v_lim_dt integer; v_lim_mt integer; v_conc integer;
  v_pdr integer; v_pdt bigint; v_pmr integer; v_pmt bigint;
  v_fail text;
  v_row private.usage_counters;
begin
  if p_est_tokens is null or p_est_tokens <= 0 then
    raise exception 'est_tokens must be positive' using errcode = '22023';
  end if;

  select * into v_model from private.ai_models where id = p_model;
  select * into v_prov from private.ai_providers where id = v_model.provider_id;

  insert into private.ai_reservations
    (user_id, request_id, feature, model_id, est_tokens, day_start, month_start, pool_day_start, pool_min_start, expires_at)
  values
    (p_user, p_request_id, p_feature, v_model.id, p_est_tokens, v_day, v_month, v_pool_day, v_min, now() + interval '2 minutes')
  on conflict (user_id, request_id) do nothing;
  get diagnostics v_inserted = row_count;

  if v_inserted = 0 then
    select status, refuse_reason into v_old from private.ai_reservations
     where user_id = p_user and request_id = p_request_id;
    return jsonb_build_object('ok', false,
      'state', case v_old.status when 'reserved' then 'in_progress' when 'settled' then 'already_done'
                 when 'refused' then 'refused' else 'expired' end,
      'reason', v_old.refuse_reason);
  end if;

  -- Gates that need no counting.
  select * into v_feature from private.ai_features where id = p_feature;

  v_fail := case
    when not private.setting_bool('pool_enabled') then 'pool_closed'
    when private.setting_bool('emergency_stop') then 'emergency_stop'
    when not exists (select 1 from private.user_ai_consent c
                      where c.user_id = p_user and c.adult_confirmed
                        and c.notice_version = private.setting_text('notice_version')) then 'consent_required'
    when v_feature.id is null or not v_feature.enabled then 'feature_disabled'
    when p_est_tokens > v_feature.max_est_tokens then 'too_large'
    when v_model.id is null or not v_model.enabled or v_prov.id is null or not v_prov.enabled
         or not v_prov.eligible then 'model_unavailable'
    when v_model.paused_until is not null and v_model.paused_until > now() then 'model_paused'
    when private.setting_bool('free_only') and (v_model.price_class <> 'free' or v_prov.price_class <> 'free') then 'not_free'
    when v_model.rpm is null or v_model.rpd is null or v_model.tpm is null or v_model.tpd is null then 'unknown_limits'
    else null end;

  v_lim_dr := private.ent_int(p_user, 'ai.pool_daily_requests');
  v_lim_mr := private.ent_int(p_user, 'ai.pool_monthly_requests');
  v_lim_dt := private.ent_int(p_user, 'ai.pool_daily_tokens');
  v_lim_mt := private.ent_int(p_user, 'ai.pool_monthly_tokens');
  v_conc := private.ent_int(p_user, 'ai.pool_max_concurrent');
  if v_fail is null and (v_lim_dr <= 0 or v_lim_mr <= 0 or v_conc <= 0) then
    v_fail := 'no_allowance';
  end if;

  if v_fail is null then
    v_pdr := (v_model.rpd * v_margin) / 100;
    v_pdt := (v_model.tpd::bigint * v_margin) / 100;
    v_pmr := (v_model.rpm * v_margin) / 100;
    v_pmt := (v_model.tpm::bigint * v_margin) / 100;
    if v_pdr < 1 or v_pmr < 1 or p_est_tokens > v_pmt then
      v_fail := 'too_large';
    end if;
  end if;

  -- The counting, in a sub-transaction: if any limit refuses, every increment below is undone.
  if v_fail is null then
    begin
      insert into private.usage_counters (user_id, scope, window_start) values
        (p_user, 'day', v_day), (p_user, 'month', v_month) on conflict do nothing;
      insert into private.pool_counters (model_id, scope, window_start) values
        (p_model, 'day', v_pool_day), (p_model, 'minute', v_min) on conflict do nothing;

      v_fail := 'user_day';
      update private.usage_counters
         set requests = requests + 1, tokens = tokens + p_est_tokens, inflight = inflight + 1
       where user_id = p_user and scope = 'day' and window_start = v_day
         and requests + 1 <= v_lim_dr and tokens + p_est_tokens <= v_lim_dt and inflight < v_conc;
      if not found then raise exception 'refused' using errcode = 'LV001'; end if;

      v_fail := 'user_month';
      update private.usage_counters
         set requests = requests + 1, tokens = tokens + p_est_tokens
       where user_id = p_user and scope = 'month' and window_start = v_month
         and requests + 1 <= v_lim_mr and tokens + p_est_tokens <= v_lim_mt;
      if not found then raise exception 'refused' using errcode = 'LV001'; end if;

      v_fail := 'pool_day';
      update private.pool_counters
         set requests = requests + 1, tokens = tokens + p_est_tokens
       where model_id = p_model and scope = 'day' and window_start = v_pool_day
         and requests + 1 <= v_pdr and tokens + p_est_tokens <= v_pdt;
      if not found then raise exception 'refused' using errcode = 'LV001'; end if;

      v_fail := 'pool_minute';
      update private.pool_counters
         set requests = requests + 1, tokens = tokens + p_est_tokens
       where model_id = p_model and scope = 'minute' and window_start = v_min
         and requests + 1 <= v_pmr and tokens + p_est_tokens <= v_pmt;
      if not found then raise exception 'refused' using errcode = 'LV001'; end if;

      v_fail := null;
    exception when sqlstate 'LV001' then
      -- Increments above were rolled back. Say which limit stopped the request.
      if v_fail = 'user_day' then
        select * into v_row from private.usage_counters
         where user_id = p_user and scope = 'day' and window_start = v_day;
        v_fail := case when v_row.inflight >= v_conc then 'busy'
                       when v_row.requests + 1 > v_lim_dr then 'daily_limit'
                       else 'daily_tokens' end;
      elsif v_fail = 'user_month' then
        v_fail := 'monthly_limit';
      else
        v_fail := 'pool_full';
      end if;
    end;
  end if;

  if v_fail is not null then
    update private.ai_reservations set status = 'refused', refuse_reason = v_fail, settled_at = now()
     where user_id = p_user and request_id = p_request_id;
    return jsonb_build_object('ok', false, 'state', 'refused', 'reason', v_fail);
  end if;

  return jsonb_build_object('ok', true, 'state', 'reserved', 'reason', null);
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- ai_settle: record what really happened and correct the counters. Server only. Safe to repeat.
--   p_status: ok | provider_error | user_error. Token counts must come from the provider's reply;
--   pass null for both when the provider sent none and the estimate is kept.
-- ---------------------------------------------------------------------------------------------
create function public.ai_settle(
  p_user uuid, p_request_id uuid, p_status text,
  p_tokens_in integer, p_tokens_out integer,
  p_provider text, p_model text, p_ms integer, p_retries integer
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  r private.ai_reservations;
  v_actual bigint;
  v_delta bigint;
  v_source text;
  v_charge_tokens bigint;
  v_in integer := 0;
  v_out integer := 0;
  v_was_expired boolean;
begin
  if p_status not in ('ok', 'provider_error', 'user_error') then
    raise exception 'bad status' using errcode = '22023';
  end if;

  select * into r from private.ai_reservations
   where user_id = p_user and request_id = p_request_id for update;
  if not found then
    return jsonb_build_object('ok', false, 'state', 'unknown_request');
  end if;
  if r.status in ('settled', 'refused') then
    return jsonb_build_object('ok', true, 'state', 'already_settled');
  end if;
  v_was_expired := (r.status = 'expired');

  if p_status = 'ok' and p_tokens_in is not null and p_tokens_out is not null then
    v_actual := p_tokens_in::bigint + p_tokens_out::bigint;
    v_source := 'provider';
    v_in := p_tokens_in; v_out := p_tokens_out;
  else
    v_actual := r.est_tokens;
    v_source := 'estimate';
  end if;

  if p_status = 'ok' then
    v_charge_tokens := v_actual;
  elsif p_status = 'user_error' then
    v_charge_tokens := 0;   -- the request is kept, the tokens are given back
  else
    v_charge_tokens := 0;   -- provider failure: the student is not charged at all
  end if;

  if not v_was_expired then
    -- Still reserved: replace the estimate with the real charge.
    v_delta := v_charge_tokens - r.est_tokens;
    update private.usage_counters
       set tokens = greatest(tokens + v_delta, 0),
           requests = case when p_status = 'provider_error' then greatest(requests - 1, 0) else requests end,
           inflight = greatest(inflight - 1, 0)
     where user_id = p_user and scope = 'day' and window_start = r.day_start;
    update private.usage_counters
       set tokens = greatest(tokens + v_delta, 0),
           requests = case when p_status = 'provider_error' then greatest(requests - 1, 0) else requests end
     where user_id = p_user and scope = 'month' and window_start = r.month_start;
    -- The pool counters follow what the provider really consumed. A failed call keeps the estimate:
    -- the provider may have counted it.
    if p_status = 'ok' then
      update private.pool_counters set tokens = greatest(tokens + v_delta, 0)
       where model_id = r.model_id and scope = 'day' and window_start = r.pool_day_start;
      update private.pool_counters set tokens = greatest(tokens + v_delta, 0)
       where model_id = r.model_id and scope = 'minute' and window_start = r.pool_min_start;
    end if;
  elsif p_status = 'ok' then
    -- A slow reply arrived after the reservation expired and was refunded: charge the real use now.
    insert into private.usage_counters (user_id, scope, window_start, requests, tokens) values
      (p_user, 'day', r.day_start, 1, v_charge_tokens), (p_user, 'month', r.month_start, 1, v_charge_tokens)
    on conflict (user_id, scope, window_start)
      do update set requests = private.usage_counters.requests + 1,
                    tokens = private.usage_counters.tokens + excluded.tokens;
  end if;

  insert into private.ai_usage
    (request_id, user_id, feature, provider, model, tokens_in, tokens_out, usage_source, ms, status, retries, plan_code)
  values
    (p_request_id, p_user, r.feature, coalesce(p_provider, ''), coalesce(p_model, ''), v_in, v_out, v_source,
     p_ms, p_status, greatest(coalesce(p_retries, 0), 0),
     coalesce((select p.code from private.plans p where p.id = private.current_plan_id(p_user)), ''))
  on conflict (user_id, request_id) do nothing;

  update private.ai_reservations set status = 'settled', settled_at = now()
   where user_id = p_user and request_id = p_request_id;

  return jsonb_build_object('ok', true, 'state', 'settled', 'usage_source', v_source);
end;
$$;

-- ---------------------------------------------------------------------------------------------
-- ai_reap: release reservations nobody settled (a crash, a closed server). Run every minute.
--   The student's counters are refunded; the pool counters are not, because the provider may
--   have counted the call. Server only. Returns how many were released.
-- ---------------------------------------------------------------------------------------------
create function public.ai_reap()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  r private.ai_reservations;
  n integer := 0;
begin
  for r in
    select * from private.ai_reservations
     where status = 'reserved' and expires_at < now()
     order by expires_at
     for update skip locked
  loop
    update private.usage_counters
       set requests = greatest(requests - 1, 0), tokens = greatest(tokens - r.est_tokens, 0),
           inflight = greatest(inflight - 1, 0)
     where user_id = r.user_id and scope = 'day' and window_start = r.day_start;
    update private.usage_counters
       set requests = greatest(requests - 1, 0), tokens = greatest(tokens - r.est_tokens, 0)
     where user_id = r.user_id and scope = 'month' and window_start = r.month_start;
    update private.ai_reservations set status = 'expired', settled_at = now()
     where user_id = r.user_id and request_id = r.request_id;
    n := n + 1;
  end loop;

  -- Housekeeping: refused rows after a day, settled rows after 30 days, old counter windows.
  delete from private.ai_reservations where status = 'refused' and created_at < now() - interval '1 day';
  delete from private.ai_reservations where status in ('settled', 'expired') and created_at < now() - interval '30 days';
  delete from private.usage_counters where window_start < current_date - 62;
  delete from private.pool_counters where window_start < now() - interval '3 days';
  delete from private.ai_jobs where expires_at < now();
  return n;
end;
$$;

-- Who may call what.
revoke all on function public.confirm_ai_notice() from public, anon;
revoke all on function public.withdraw_ai_notice() from public, anon;
revoke all on function public.my_ai_allowance() from public, anon;
revoke all on function public.my_ai_usage(integer) from public, anon;
grant execute on function public.confirm_ai_notice() to authenticated;
grant execute on function public.withdraw_ai_notice() to authenticated;
grant execute on function public.my_ai_allowance() to authenticated;
grant execute on function public.my_ai_usage(integer) to authenticated;

revoke all on function public.ai_reserve(uuid, uuid, text, integer, uuid) from public, anon, authenticated;
revoke all on function public.ai_settle(uuid, uuid, text, integer, integer, text, text, integer, integer) from public, anon, authenticated;
revoke all on function public.ai_reap() from public, anon, authenticated;
grant execute on function public.ai_reserve(uuid, uuid, text, integer, uuid) to service_role;
grant execute on function public.ai_settle(uuid, uuid, text, integer, integer, text, text, integer, integer) to service_role;
grant execute on function public.ai_reap() to service_role;

revoke all on all functions in schema private from public, anon, authenticated;
