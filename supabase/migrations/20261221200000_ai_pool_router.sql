-- Learivo AI pool, phase 2: the router's database side.
--   ai_pool_candidates(feature)   which models may serve a feature right now, best first
--   ai_model_report(model, ...)   the circuit breaker: a rate-limited or failing model rests for a while
-- Both are server only (service_role). Nothing here opens the pool: it stays closed until an
-- administrator turns it on, and no provider is eligible until its terms are verified.
--
-- Roll back with:
--   drop function public.ai_pool_candidates(text); drop function public.ai_model_report(uuid, text, integer);

create function public.ai_pool_candidates(p_feature text)
returns jsonb
language plpgsql stable
security definer
set search_path = ''
as $$
declare
  f private.ai_features;
  out jsonb;
begin
  select * into f from private.ai_features where id = p_feature;
  if not found or not f.enabled
     or not private.setting_bool('pool_enabled') or private.setting_bool('emergency_stop') then
    return '[]'::jsonb;
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
           'model_id', m.id, 'model', m.model, 'provider', p.code,
           'base_url', p.base_url, 'secret_name', p.secret_name, 'context_tokens', m.context_tokens
         ) order by m.priority, m.id), '[]'::jsonb)
    into out
    from private.ai_models m
    join private.ai_providers p on p.id = m.provider_id
   where m.enabled and p.enabled and p.eligible
     and (m.paused_until is null or m.paused_until <= now())
     and m.rpm is not null and m.rpd is not null and m.tpm is not null and m.tpd is not null
     and (not private.setting_bool('free_only') or (m.price_class = 'free' and p.price_class = 'free'))
     and f.task_type = any (m.tasks)
     and (m.context_tokens is null or m.context_tokens >= f.max_est_tokens)
     and p.base_url <> '' and p.secret_name <> '';
  return out;
end;
$$;

-- outcome: ok | rate_limited | error | down
create function public.ai_model_report(p_model uuid, p_outcome text, p_retry_after integer)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_outcome not in ('ok', 'rate_limited', 'error', 'down') then
    raise exception 'bad outcome' using errcode = '22023';
  end if;
  update private.ai_models set
    health = case p_outcome when 'ok' then 'ok' when 'down' then 'down' else 'degraded' end,
    paused_until = case p_outcome
      when 'ok' then null
      when 'rate_limited' then now() + make_interval(secs => least(greatest(coalesce(p_retry_after, 60), 30), 3600))
      when 'error' then now() + interval '30 seconds'
      else now() + interval '5 minutes' end
  where id = p_model;
end;
$$;

revoke all on function public.ai_pool_candidates(text) from public, anon, authenticated;
revoke all on function public.ai_model_report(uuid, text, integer) from public, anon, authenticated;
grant execute on function public.ai_pool_candidates(text) to service_role;
grant execute on function public.ai_model_report(uuid, text, integer) to service_role;
