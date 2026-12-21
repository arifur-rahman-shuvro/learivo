-- LIVE ONLY (needs pg_cron, which the plain Postgres used in CI does not have).
-- Releases AI reservations nobody settled (a crashed or closed server), once a minute, and keeps
-- the usage log to 90 days. Runs inside the database, so it needs no secret and no network.
create extension if not exists pg_cron with schema pg_catalog;

select cron.unschedule('learivo-ai-reap') where exists (select 1 from cron.job where jobname = 'learivo-ai-reap');
select cron.schedule('learivo-ai-reap', '* * * * *', $$ select public.ai_reap() $$);

select cron.unschedule('learivo-ai-cleanup') where exists (select 1 from cron.job where jobname = 'learivo-ai-cleanup');
select cron.schedule(
  'learivo-ai-cleanup',
  '23 3 * * *',
  $$
  delete from private.ai_usage where created_at < now() - interval '90 days';
  delete from private.ai_reservations where status in ('settled', 'refused', 'expired') and created_at < now() - interval '7 days';
  $$
);
