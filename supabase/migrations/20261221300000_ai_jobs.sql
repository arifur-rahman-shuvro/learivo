-- Learivo AI pool, phase 2b: long tasks as jobs. One step runs per ai-request call (so no single call
-- is long), the student can leave and come back, and can cancel. The prompts stay in the student's
-- browser; the server keeps only state and the answer text, which is deleted after 24 hours (ai_reap).
--
-- Roll back with:
--   drop function public.ai_job_create(text, integer); drop function public.ai_job_status(uuid);
--   drop function public.ai_job_cancel(uuid); drop function public.ai_job_begin_step(uuid, uuid, integer);
--   drop function public.ai_job_finish_step(uuid, uuid, integer, boolean, text);

-- Student: start a job (max 1 active job, 1 to 40 steps).
create function public.ai_job_create(p_feature text, p_steps integer)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  u uuid := auth.uid();
  j uuid;
begin
  if u is null then raise exception 'Not signed in' using errcode = '28000'; end if;
  if p_steps is null or p_steps < 1 or p_steps > 40 then
    raise exception 'steps must be 1 to 40' using errcode = '22023';
  end if;
  if not private.setting_bool('pool_enabled') or private.setting_bool('emergency_stop') then
    raise exception 'pool_closed' using errcode = 'P0001';
  end if;
  if not exists (select 1 from private.ai_features where id = p_feature and enabled) then
    raise exception 'feature_disabled' using errcode = 'P0001';
  end if;
  -- Finished-looking jobs that were abandoned do not block a new one.
  update private.ai_jobs set status = 'failed'
   where user_id = u and status in ('pending', 'running') and updated_at < now() - interval '15 minutes';
  if exists (select 1 from private.ai_jobs where user_id = u and status in ('pending', 'running')) then
    raise exception 'job_active' using errcode = 'P0001';
  end if;
  insert into private.ai_jobs (user_id, feature, total_steps) values (u, p_feature, p_steps) returning id into j;
  insert into private.ai_job_steps (job_id, idx) select j, g from generate_series(0, p_steps - 1) g;
  return j;
end;
$$;

-- Student: poll. Only the owner sees the job.
create function public.ai_job_status(p_job uuid)
returns jsonb
language plpgsql stable
security definer
set search_path = ''
as $$
declare
  u uuid := auth.uid();
  j private.ai_jobs;
begin
  if u is null then raise exception 'Not signed in' using errcode = '28000'; end if;
  select * into j from private.ai_jobs where id = p_job and user_id = u;
  if not found then return null; end if;
  return jsonb_build_object(
    'id', j.id, 'status', j.status, 'total', j.total_steps, 'cursor', j.cursor,
    'cancel_requested', j.cancel_requested,
    'steps', (select coalesce(jsonb_agg(jsonb_build_object('idx', s.idx, 'status', s.status, 'text', s.result_text)
                                         order by s.idx), '[]'::jsonb)
                from private.ai_job_steps s where s.job_id = j.id));
end;
$$;

-- Student: cancel. Waiting steps stop at once; a step already running finishes and is then dropped.
create function public.ai_job_cancel(p_job uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  u uuid := auth.uid();
  j private.ai_jobs;
begin
  if u is null then raise exception 'Not signed in' using errcode = '28000'; end if;
  select * into j from private.ai_jobs where id = p_job and user_id = u for update;
  if not found then return 'not_found'; end if;
  if j.status in ('done', 'failed', 'canceled') then return j.status; end if;
  update private.ai_jobs set cancel_requested = true where id = j.id;
  update private.ai_job_steps set status = 'canceled' where job_id = j.id and status = 'pending';
  if not exists (select 1 from private.ai_job_steps where job_id = j.id and status = 'running') then
    update private.ai_jobs set status = 'canceled' where id = j.id;
    return 'canceled';
  end if;
  return 'canceling';
end;
$$;

-- Server: take the next step. Steps run strictly in order, one at a time.
create function public.ai_job_begin_step(p_user uuid, p_job uuid, p_idx integer)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  j private.ai_jobs;
  s private.ai_job_steps;
begin
  select * into j from private.ai_jobs where id = p_job and user_id = p_user for update;
  if not found then return jsonb_build_object('ok', false, 'state', 'not_found'); end if;
  if j.cancel_requested or j.status = 'canceled' then return jsonb_build_object('ok', false, 'state', 'canceled'); end if;
  if j.status in ('done', 'failed') or j.expires_at < now() then return jsonb_build_object('ok', false, 'state', 'finished'); end if;
  if p_idx <> j.cursor then return jsonb_build_object('ok', false, 'state', 'out_of_order'); end if;
  select * into s from private.ai_job_steps where job_id = j.id and idx = p_idx for update;
  if not found or s.status <> 'pending' then return jsonb_build_object('ok', false, 'state', 'step_taken'); end if;
  update private.ai_job_steps set status = 'running', updated_at = now() where job_id = j.id and idx = p_idx;
  update private.ai_jobs set status = 'running' where id = j.id;
  return jsonb_build_object('ok', true, 'state', 'running');
end;
$$;

-- Server: finish the step. A failure ends the job (the student keeps the steps already done).
create function public.ai_job_finish_step(p_user uuid, p_job uuid, p_idx integer, p_ok boolean, p_text text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  j private.ai_jobs;
  v text;
begin
  select * into j from private.ai_jobs where id = p_job and user_id = p_user for update;
  if not found then return 'not_found'; end if;
  if not exists (select 1 from private.ai_job_steps where job_id = j.id and idx = p_idx and status = 'running') then
    return 'not_running';
  end if;
  if j.cancel_requested then
    update private.ai_job_steps set status = 'canceled', result_text = null, updated_at = now() where job_id = j.id and idx = p_idx;
    update private.ai_jobs set status = 'canceled' where id = j.id;
    return 'canceled';
  end if;
  update private.ai_job_steps
     set status = case when p_ok then 'done' else 'failed' end,
         result_text = case when p_ok then left(p_text, 100000) else null end, updated_at = now()
   where job_id = j.id and idx = p_idx;
  if not p_ok then
    update private.ai_job_steps set status = 'canceled' where job_id = j.id and status = 'pending';
    update private.ai_jobs set status = 'failed' where id = j.id;
    return 'failed';
  end if;
  v := case when j.cursor + 1 >= j.total_steps then 'done' else 'pending' end;
  update private.ai_jobs set cursor = j.cursor + 1, status = v where id = j.id;
  return v;
end;
$$;

revoke all on function public.ai_job_create(text, integer) from public, anon;
revoke all on function public.ai_job_status(uuid) from public, anon;
revoke all on function public.ai_job_cancel(uuid) from public, anon;
grant execute on function public.ai_job_create(text, integer) to authenticated;
grant execute on function public.ai_job_status(uuid) to authenticated;
grant execute on function public.ai_job_cancel(uuid) to authenticated;
revoke all on function public.ai_job_begin_step(uuid, uuid, integer) from public, anon, authenticated;
revoke all on function public.ai_job_finish_step(uuid, uuid, integer, boolean, text) from public, anon, authenticated;
grant execute on function public.ai_job_begin_step(uuid, uuid, integer) to service_role;
grant execute on function public.ai_job_finish_step(uuid, uuid, integer, boolean, text) to service_role;
