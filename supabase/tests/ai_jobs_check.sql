-- Checks for AI jobs (Phase 2b): ordering, one step at a time, cancel, failure, ownership, privacy.
--   psql -v ON_ERROR_STOP=1 -f supabase/tests/ai_jobs_check.sql
begin;
create temporary table check_results (name text, ok boolean);
grant all on check_results to public;
insert into auth.users (id, email) values
  ('11111111-1111-1111-1111-111111111111', 'a@example.test'),
  ('22222222-2222-2222-2222-222222222222', 'b@example.test');

insert into check_results
select 'only the server can run ' || p.proname, not has_function_privilege('authenticated', p.oid, 'execute')
  and not has_function_privilege('anon', p.oid, 'execute') and has_function_privilege('service_role', p.oid, 'execute')
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.proname in ('ai_job_begin_step', 'ai_job_finish_step');
insert into check_results
select 'students (not visitors) can run ' || p.proname, has_function_privilege('authenticated', p.oid, 'execute')
  and not has_function_privilege('anon', p.oid, 'execute')
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.proname in ('ai_job_create', 'ai_job_status', 'ai_job_cancel');

select set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', true);
do $$
declare j uuid; j2 uuid; r jsonb; t text; u1 uuid := '11111111-1111-1111-1111-111111111111'; u2 uuid := '22222222-2222-2222-2222-222222222222';
begin
  -- Closed pool and disabled feature refuse a new job.
  begin perform public.ai_job_create('qgen.create', 3); insert into check_results values ('a closed pool refuses a job', false);
  exception when others then insert into check_results values ('a closed pool refuses a job', sqlerrm = 'pool_closed'); end;
  update private.system_settings set value = 'true'::jsonb where key = 'pool_enabled';
  begin perform public.ai_job_create('qgen.create', 3); insert into check_results values ('a disabled feature refuses a job', false);
  exception when others then insert into check_results values ('a disabled feature refuses a job', sqlerrm = 'feature_disabled'); end;
  update private.ai_features set enabled = true where id = 'qgen.create';
  begin perform public.ai_job_create('qgen.create', 0); insert into check_results values ('0 steps refused', false);
  exception when sqlstate '22023' then insert into check_results values ('0 steps refused', true); end;
  begin perform public.ai_job_create('qgen.create', 41); insert into check_results values ('41 steps refused', false);
  exception when sqlstate '22023' then insert into check_results values ('41 steps refused', true); end;

  -- A normal job.
  j := public.ai_job_create('qgen.create', 3);
  insert into check_results values ('a job has its steps', (select count(*) = 3 from private.ai_job_steps where job_id = j));
  begin perform public.ai_job_create('qgen.create', 2); insert into check_results values ('only one active job', false);
  exception when others then insert into check_results values ('only one active job', sqlerrm = 'job_active'); end;

  r := public.ai_job_begin_step(u1, j, 1);
  insert into check_results values ('steps run in order', r ->> 'state' = 'out_of_order');
  r := public.ai_job_begin_step(u2, j, 0);
  insert into check_results values ('another student cannot start my step', r ->> 'state' = 'not_found');
  r := public.ai_job_begin_step(u1, j, 0);
  insert into check_results values ('step 0 starts', (r ->> 'ok')::boolean);
  r := public.ai_job_begin_step(u1, j, 0);
  insert into check_results values ('the same step cannot start twice', r ->> 'state' = 'step_taken');
  insert into check_results values ('finishing a step that is not running is refused', public.ai_job_finish_step(u1, j, 2, true, 'x') = 'not_running');
  insert into check_results values ('step 0 finishes', public.ai_job_finish_step(u1, j, 0, true, 'answer 0') = 'pending');
  insert into check_results values ('the cursor moved', (select cursor = 1 and status = 'pending' from private.ai_jobs where id = j));

  -- Status is private to the owner.
  r := public.ai_job_status(j);
  insert into check_results values ('status shows steps and text', r ->> 'cursor' = '1' and r -> 'steps' -> 0 ->> 'text' = 'answer 0');
  perform set_config('request.jwt.claims', '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}', true);
  insert into check_results values ('another student sees nothing', public.ai_job_status(j) is null);
  insert into check_results values ('another student cannot cancel it', public.ai_job_cancel(j) = 'not_found');
  perform set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', true);

  -- Cancel while a step runs: it finishes, is dropped, the job ends canceled.
  perform public.ai_job_begin_step(u1, j, 1);
  insert into check_results values ('cancel during a running step says canceling', public.ai_job_cancel(j) = 'canceling');
  insert into check_results values ('no new step starts after cancel', public.ai_job_begin_step(u1, j, 2) ->> 'state' = 'canceled');
  insert into check_results values ('the running step ends canceled', public.ai_job_finish_step(u1, j, 1, true, 'late') = 'canceled');
  insert into check_results values ('the late answer is not kept', (select result_text is null and status = 'canceled' from private.ai_job_steps where job_id = j and idx = 1));
  insert into check_results values ('job is canceled, waiting steps canceled', (select status = 'canceled' from private.ai_jobs where id = j)
    and not exists (select 1 from private.ai_job_steps where job_id = j and status = 'pending'));
  insert into check_results values ('cancel again is harmless', public.ai_job_cancel(j) = 'canceled');

  -- Cancel with nothing running ends at once; a new job can then start.
  j2 := public.ai_job_create('qgen.create', 2);
  insert into check_results values ('cancel with nothing running is immediate', public.ai_job_cancel(j2) = 'canceled');

  -- Completion.
  j2 := public.ai_job_create('qgen.create', 2);
  perform public.ai_job_begin_step(u1, j2, 0); perform public.ai_job_finish_step(u1, j2, 0, true, 'a');
  perform public.ai_job_begin_step(u1, j2, 1);
  insert into check_results values ('the last step finishes the job', public.ai_job_finish_step(u1, j2, 1, true, 'b') = 'done');
  insert into check_results values ('a finished job takes no more steps', public.ai_job_begin_step(u1, j2, 2) ->> 'state' in ('finished', 'out_of_order'));

  -- A failed step ends the job and keeps what was done.
  j2 := public.ai_job_create('qgen.create', 3);
  perform public.ai_job_begin_step(u1, j2, 0); perform public.ai_job_finish_step(u1, j2, 0, true, 'kept');
  perform public.ai_job_begin_step(u1, j2, 1);
  insert into check_results values ('a failed step fails the job', public.ai_job_finish_step(u1, j2, 1, false, null) = 'failed');
  insert into check_results values ('earlier steps are kept', (select result_text = 'kept' from private.ai_job_steps where job_id = j2 and idx = 0));
  insert into check_results values ('later steps stop', not exists (select 1 from private.ai_job_steps where job_id = j2 and status = 'pending'));

  -- An abandoned job does not block a new one forever.
  j2 := public.ai_job_create('qgen.create', 2);
  set local session_replication_role = replica;  -- skip the updated_at trigger so the job really looks old
  update private.ai_jobs set updated_at = now() - interval '20 minutes' where id = j2;
  set local session_replication_role = origin;
  begin perform public.ai_job_create('qgen.create', 2); insert into check_results values ('an abandoned job stops blocking', true);
  exception when others then insert into check_results values ('an abandoned job stops blocking', false); end;

  -- Expired jobs and their answers are removed by ai_reap; deleting the student removes the rest.
  update private.ai_jobs set expires_at = now() - interval '1 minute' where id = j;
  perform public.ai_reap();
  insert into check_results values ('ai_reap removes expired jobs and their answers',
    not exists (select 1 from private.ai_jobs where id = j) and not exists (select 1 from private.ai_job_steps where job_id = j));
  delete from auth.users where id = u1;
  insert into check_results values ('deleting a student deletes their jobs', not exists (select 1 from private.ai_jobs where user_id = u1));
end $$;

select name from check_results where not ok order by name;
select count(*) as checks from check_results;
do $$ begin
  if exists (select 1 from check_results where not ok) then raise exception 'AI job checks failed'; end if;
  if (select count(*) from check_results) < 35 then raise exception 'AI job checks ran too few checks'; end if;
end $$;
rollback;
