-- Learivo AI pool, phase 3: the guarded controls an administrator uses to decide which provider may be
-- used, and to open or close the pool. Every function checks the caller's admin role itself (no screen
-- is trusted), writes the append-only audit log, and cannot bypass the database policies:
--   a provider becomes eligible only through the table check (free, commercial use confirmed, no
--   training, no human review, terms read and dated, a recorded decider);
--   changing a provider's terms always removes its eligibility until it is decided again;
--   the pool cannot be opened without an eligible provider that has an enabled, fully described model.
-- Roles: owner decides eligibility and opens the pool; owner or admin records terms, models and pilots;
--        owner, admin or support may press the emergency stop.
-- Nothing here calls a provider.
--
-- Roll back with:
--   drop function public.admin_provider_terms(text, boolean, boolean, boolean, integer, text, text);
--   drop function public.admin_provider_decide(text, boolean, boolean);
--   drop function public.admin_model_set(text, text, text[], boolean, integer, integer, integer, integer, integer, text, text, integer);
--   drop function public.admin_pool_set(boolean); drop function public.admin_emergency_stop(boolean);
--   drop function public.admin_pilot_grant(uuid, integer, integer); drop function public.admin_pilot_revoke(uuid);
--   drop function public.admin_plan_allowance(text, text, integer); drop function public.admin_ai_status();
--   drop function private.admin_role(uuid); drop function private.audit(text, text, jsonb, jsonb);

create function private.admin_role(p_user uuid)
returns text
language sql stable
set search_path = ''
as $$ select role from private.admin_users where user_id = p_user $$;

create function private.audit(p_action text, p_target text, p_before jsonb, p_after jsonb)
returns void
language sql
set search_path = ''
as $$ insert into private.admin_audit (actor, action, target, before_value, after_value)
      values (auth.uid(), p_action, p_target, p_before, p_after) $$;

-- Raises unless the caller holds one of the roles.
create function private.require_role(p_roles text[])
returns void
language plpgsql stable
set search_path = ''
as $$
declare r text := private.admin_role(auth.uid());
begin
  if auth.uid() is null then raise exception 'Not signed in' using errcode = '28000'; end if;
  if r is null or not (r = any (p_roles)) then raise exception 'Not allowed' using errcode = '42501'; end if;
end;
$$;

-- 1. Record what the provider's terms say. Any change removes eligibility and enablement.
create function public.admin_provider_terms(
  p_code text, p_commercial_ok boolean, p_human_review boolean, p_trains_on_data boolean,
  p_retention_days integer, p_terms_url text, p_note text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare before_row jsonb;
begin
  perform private.require_role(array['owner', 'admin']);
  if p_terms_url is null or p_terms_url !~ '^https://' then
    raise exception 'terms_url must be an https link' using errcode = '22023';
  end if;
  select to_jsonb(p) - 'created_at' - 'secret_name' into before_row from private.ai_providers p where code = p_code;
  if before_row is null then raise exception 'unknown provider' using errcode = '22023'; end if;
  update private.ai_providers set
    commercial_ok = p_commercial_ok, human_review = p_human_review, trains_on_data = p_trains_on_data,
    retention_days = p_retention_days, terms_url = p_terms_url, terms_verified_at = current_date,
    notes = coalesce(p_note, notes),
    eligible = false, eligible_by = null, eligible_at = null, enabled = false
  where code = p_code;
  perform private.audit('provider.terms', p_code, before_row,
    jsonb_build_object('commercial_ok', p_commercial_ok, 'human_review', p_human_review,
      'trains_on_data', p_trains_on_data, 'retention_days', p_retention_days, 'terms_url', p_terms_url));
end;
$$;

-- 2. The owner's decision. Turning eligibility on is checked by the table policy.
create function public.admin_provider_decide(p_code text, p_eligible boolean, p_enabled boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare before_row jsonb;
begin
  perform private.require_role(array['owner']);
  select jsonb_build_object('eligible', eligible, 'enabled', enabled) into before_row
    from private.ai_providers where code = p_code;
  if before_row is null then raise exception 'unknown provider' using errcode = '22023'; end if;
  if p_enabled and not p_eligible then
    raise exception 'a provider must be eligible before it is enabled' using errcode = '22023';
  end if;
  update private.ai_providers set
    eligible = p_eligible,
    eligible_by = case when p_eligible then auth.uid() end,
    eligible_at = case when p_eligible then now() end,
    enabled = p_enabled
  where code = p_code;   -- the provider_eligibility_policy check refuses unfavourable terms
  perform private.audit('provider.decide', p_code, before_row,
    jsonb_build_object('eligible', p_eligible, 'enabled', p_enabled));
end;
$$;

-- 3. Describe a model and its documented limits. A model needs all four limits and a source link to be enabled.
create function public.admin_model_set(
  p_provider text, p_model text, p_tasks text[], p_enabled boolean,
  p_rpm integer, p_rpd integer, p_tpm integer, p_tpd integer, p_priority integer,
  p_price_class text, p_source_url text, p_context_tokens integer
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare pid uuid; before_row jsonb;
begin
  perform private.require_role(array['owner', 'admin']);
  select id into pid from private.ai_providers where code = p_provider;
  if pid is null then raise exception 'unknown provider' using errcode = '22023'; end if;
  if p_enabled and (p_rpm is null or p_rpd is null or p_tpm is null or p_tpd is null
                    or coalesce(p_source_url, '') !~ '^https://' or p_price_class <> 'free'
                    or coalesce(array_length(p_tasks, 1), 0) = 0) then
    raise exception 'an enabled model needs free price class, a source link, tasks and all four limits' using errcode = '22023';
  end if;
  select to_jsonb(m) - 'created_at' - 'provider_id' into before_row
    from private.ai_models m where provider_id = pid and model = p_model;
  insert into private.ai_models
    (provider_id, model, tasks, enabled, rpm, rpd, tpm, tpd, priority, price_class, source_url, context_tokens, verified_at)
  values (pid, p_model, coalesce(p_tasks, '{}'), p_enabled, p_rpm, p_rpd, p_tpm, p_tpd, coalesce(p_priority, 100),
          p_price_class, coalesce(p_source_url, ''), p_context_tokens, current_date)
  on conflict (provider_id, model) do update set
    tasks = excluded.tasks, enabled = excluded.enabled, rpm = excluded.rpm, rpd = excluded.rpd, tpm = excluded.tpm,
    tpd = excluded.tpd, priority = excluded.priority, price_class = excluded.price_class,
    source_url = excluded.source_url, context_tokens = excluded.context_tokens, verified_at = current_date;
  perform private.audit('model.set', p_provider || '/' || p_model, before_row,
    jsonb_build_object('enabled', p_enabled, 'rpm', p_rpm, 'rpd', p_rpd, 'tpm', p_tpm, 'tpd', p_tpd, 'price_class', p_price_class));
end;
$$;

-- 4. Open or close the pool. Opening needs a real, eligible, enabled provider with an enabled model.
create function public.admin_pool_set(p_open boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare before_open boolean := private.setting_bool('pool_enabled');
begin
  perform private.require_role(array['owner']);
  if p_open and not exists (
    select 1 from private.ai_models m join private.ai_providers p on p.id = m.provider_id
     where m.enabled and p.enabled and p.eligible and m.price_class = 'free'
       and m.rpm is not null and m.rpd is not null and m.tpm is not null and m.tpd is not null) then
    raise exception 'no eligible provider with an enabled model' using errcode = '22023';
  end if;
  insert into private.system_settings (key, value, updated_by) values ('pool_enabled', to_jsonb(p_open), auth.uid())
  on conflict (key) do update set value = excluded.value, updated_by = excluded.updated_by, updated_at = now();
  perform private.audit('pool.set', 'pool_enabled', to_jsonb(before_open), to_jsonb(p_open));
end;
$$;

create function public.admin_emergency_stop(p_on boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare before_on boolean := private.setting_bool('emergency_stop');
begin
  perform private.require_role(array['owner', 'admin', 'support']);
  insert into private.system_settings (key, value, updated_by) values ('emergency_stop', to_jsonb(p_on), auth.uid())
  on conflict (key) do update set value = excluded.value, updated_by = excluded.updated_by, updated_at = now();
  perform private.audit('pool.emergency_stop', 'emergency_stop', to_jsonb(before_on), to_jsonb(p_on));
end;
$$;

-- 5. Pilot: give named students a daily allowance for a limited time (1 to 90 days, 1 to 50 per day).
create function public.admin_pilot_grant(p_user uuid, p_daily_requests integer, p_days integer)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.require_role(array['owner', 'admin']);
  if p_daily_requests is null or p_daily_requests not between 1 and 50 or p_days is null or p_days not between 1 and 90 then
    raise exception 'daily requests 1 to 50, days 1 to 90' using errcode = '22023';
  end if;
  if not exists (select 1 from auth.users where id = p_user) then raise exception 'unknown student' using errcode = '22023'; end if;
  insert into private.entitlement_overrides (user_id, key, int_value, expires_at, note) values
    (p_user, 'ai.pool_daily_requests', p_daily_requests, now() + make_interval(days => p_days), 'pilot'),
    (p_user, 'ai.pool_monthly_requests', least(p_daily_requests * 30, 1500), now() + make_interval(days => p_days), 'pilot')
  on conflict (user_id, key) do update set int_value = excluded.int_value, expires_at = excluded.expires_at, note = excluded.note;
  perform private.audit('pilot.grant', p_user::text, null, jsonb_build_object('daily', p_daily_requests, 'days', p_days));
end;
$$;

create function public.admin_pilot_revoke(p_user uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.require_role(array['owner', 'admin']);
  delete from private.entitlement_overrides where user_id = p_user and note = 'pilot';
  perform private.audit('pilot.revoke', p_user::text, null, null);
end;
$$;

-- 6. Change what a plan grants (owner only). Setting the free plan's pool allowance to 0 keeps the pool pilot-only.
create function public.admin_plan_allowance(p_plan text, p_key text, p_value integer)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare pid uuid; old integer;
begin
  perform private.require_role(array['owner']);
  if p_value is null or p_value < 0 then raise exception 'value must be 0 or more' using errcode = '22023'; end if;
  select id into pid from private.plans where code = p_plan;
  if pid is null then raise exception 'unknown plan' using errcode = '22023'; end if;
  if not exists (select 1 from private.entitlement_catalog where key = p_key and kind = 'int') then
    raise exception 'unknown numeric entitlement' using errcode = '22023';
  end if;
  select int_value into old from private.plan_entitlements where plan_id = pid and key = p_key;
  insert into private.plan_entitlements (plan_id, key, int_value) values (pid, p_key, p_value)
  on conflict (plan_id, key) do update set int_value = excluded.int_value;
  perform private.audit('plan.allowance', p_plan || ':' || p_key, to_jsonb(old), to_jsonb(p_value));
end;
$$;

-- 7. One screen of facts for the admin (no keys, no prompts).
create function public.admin_ai_status()
returns jsonb
language plpgsql stable
security definer
set search_path = ''
as $$
begin
  perform private.require_role(array['owner', 'admin', 'support']);
  return jsonb_build_object(
    'pool_enabled', private.setting_bool('pool_enabled'),
    'emergency_stop', private.setting_bool('emergency_stop'),
    'free_only', private.setting_bool('free_only'),
    'providers', (select coalesce(jsonb_agg(jsonb_build_object(
        'code', p.code, 'enabled', p.enabled, 'eligible', p.eligible, 'price_class', p.price_class,
        'commercial_ok', p.commercial_ok, 'human_review', p.human_review, 'trains_on_data', p.trains_on_data,
        'terms_verified_at', p.terms_verified_at, 'terms_url', p.terms_url) order by p.code), '[]'::jsonb)
        from private.ai_providers p),
    'models', (select coalesce(jsonb_agg(jsonb_build_object(
        'provider', p.code, 'model', m.model, 'enabled', m.enabled, 'health', m.health, 'paused_until', m.paused_until,
        'rpm', m.rpm, 'rpd', m.rpd, 'tpm', m.tpm, 'tpd', m.tpd) order by p.code, m.priority, m.model), '[]'::jsonb)
        from private.ai_models m join private.ai_providers p on p.id = m.provider_id),
    'requests_today', (select count(*) from private.ai_usage where created_at >= date_trunc('day', now())),
    'failed_today', (select count(*) from private.ai_usage where created_at >= date_trunc('day', now()) and status <> 'ok'));
end;
$$;

revoke all on function private.admin_role(uuid), private.audit(text, text, jsonb, jsonb), private.require_role(text[]) from public, anon, authenticated;
revoke all on function public.admin_provider_terms(text, boolean, boolean, boolean, integer, text, text) from public, anon;
revoke all on function public.admin_provider_decide(text, boolean, boolean) from public, anon;
revoke all on function public.admin_model_set(text, text, text[], boolean, integer, integer, integer, integer, integer, text, text, integer) from public, anon;
revoke all on function public.admin_pool_set(boolean) from public, anon;
revoke all on function public.admin_emergency_stop(boolean) from public, anon;
revoke all on function public.admin_pilot_grant(uuid, integer, integer) from public, anon;
revoke all on function public.admin_pilot_revoke(uuid) from public, anon;
revoke all on function public.admin_plan_allowance(text, text, integer) from public, anon;
revoke all on function public.admin_ai_status() from public, anon;
-- Signed-in callers may run them; each one refuses anyone who is not an administrator.
grant execute on function public.admin_provider_terms(text, boolean, boolean, boolean, integer, text, text) to authenticated;
grant execute on function public.admin_provider_decide(text, boolean, boolean) to authenticated;
grant execute on function public.admin_model_set(text, text, text[], boolean, integer, integer, integer, integer, integer, text, text, integer) to authenticated;
grant execute on function public.admin_pool_set(boolean) to authenticated;
grant execute on function public.admin_emergency_stop(boolean) to authenticated;
grant execute on function public.admin_pilot_grant(uuid, integer, integer) to authenticated;
grant execute on function public.admin_pilot_revoke(uuid) to authenticated;
grant execute on function public.admin_plan_allowance(text, text, integer) to authenticated;
grant execute on function public.admin_ai_status() to authenticated;
