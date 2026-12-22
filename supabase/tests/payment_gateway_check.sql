-- Checks for the payment gateway layer: idempotency, grace, cancel, refund, admin grants kept, no leaks.
--   psql -v ON_ERROR_STOP=1 -f supabase/tests/payment_gateway_check.sql
begin;
create temporary table check_results (name text, ok boolean);
grant all on check_results to public;
insert into auth.users (id, email) values
  ('0b000000-0000-0000-0000-000000000001', 'a@example.test'),
  ('0b000000-0000-0000-0000-000000000002', 'b@example.test');
insert into private.plans (code, name) values ('plus', 'Plus'), ('pro', 'Pro');
insert into private.plans (code, name, active) values ('old', 'Old', false);

insert into check_results
select 'only the server can run payments_apply_event', has_function_privilege('service_role', p.oid, 'execute')
  and not has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('anon', p.oid, 'execute')
from pg_proc p where p.proname = 'payments_apply_event';
insert into check_results values ('payment_events is not readable by students',
  not has_table_privilege('authenticated', 'private.payment_events', 'select'));

do $$
declare
  a uuid := '0b000000-0000-0000-0000-000000000001';
  b uuid := '0b000000-0000-0000-0000-000000000002';
  r jsonb;
  soon timestamptz := now() + interval '30 days';
begin
  r := public.payments_apply_event('pp', 'e1', 'activated', a, 'plus', soon, 'ref1');
  insert into check_results values ('activation starts a payment subscription', r ->> 'outcome' = 'started'
    and (select source = 'payment' and status = 'active' from private.subscriptions where user_id = a));
  insert into check_results values ('the student now has the plus plan', private.current_plan_id(a) = (select id from private.plans where code = 'plus'));
  r := public.payments_apply_event('pp', 'e1', 'activated', a, 'plus', soon, 'ref1');
  insert into check_results values ('the same event twice is a no-op', r ->> 'outcome' = 'duplicate'
    and (select count(*) = 1 from private.subscriptions where user_id = a));
  insert into check_results values ('the same event id from another provider is separate',
    public.payments_apply_event('qq', 'e1', 'canceled', a, null, null, null) ->> 'outcome' = 'cancel_at_period_end');
  update private.subscriptions set cancel_at_period_end = false where user_id = a;

  r := public.payments_apply_event('pp', 'e2', 'renewed', a, 'plus', soon + interval '30 days', null);
  insert into check_results values ('a renewal extends the period', r ->> 'outcome' = 'extended'
    and (select period_end > soon + interval '29 days' from private.subscriptions where user_id = a));
  r := public.payments_apply_event('pp', 'e3', 'renewed', a, 'plus', soon, null);
  insert into check_results values ('an older renewal never shortens the period',
    (select period_end > soon + interval '29 days' from private.subscriptions where user_id = a));

  r := public.payments_apply_event('pp', 'e4', 'payment_failed', a, null, null, null);
  insert into check_results values ('a failed payment gives a 3 day grace and keeps access',
    r ->> 'outcome' = 'grace' and (select status = 'past_due' and grace_until > now() + interval '2 days 23 hours' from private.subscriptions where user_id = a)
    and private.current_plan_id(a) = (select id from private.plans where code = 'plus'));
  update private.subscriptions set grace_until = now() - interval '1 minute' where user_id = a;
  insert into check_results values ('access ends when the grace period ends', private.current_plan_id(a) = (select id from private.plans where code = 'free'));
  perform public.payments_apply_event('pp', 'e5', 'renewed', a, 'plus', soon, null);
  insert into check_results values ('a later successful payment restores it', (select status = 'active' and grace_until is null from private.subscriptions where user_id = a)
    and private.current_plan_id(a) = (select id from private.plans where code = 'plus'));

  r := public.payments_apply_event('pp', 'e6', 'canceled', a, null, null, null);
  insert into check_results values ('cancel keeps access until the period ends', r ->> 'outcome' = 'cancel_at_period_end'
    and (select cancel_at_period_end and status = 'active' from private.subscriptions where user_id = a));

  r := public.payments_apply_event('pp', 'e7', 'activated', a, 'pro', soon, null);
  insert into check_results values ('a plan change replaces the old subscription', r ->> 'outcome' = 'started'
    and (select count(*) = 1 from private.subscriptions where user_id = a and status = 'active')
    and (select count(*) = 1 from private.subscriptions where user_id = a and status = 'expired'));

  r := public.payments_apply_event('pp', 'e8', 'refunded', a, null, null, null);
  insert into check_results values ('a refund ends access at once', r ->> 'outcome' = 'ended'
    and private.current_plan_id(a) = (select id from private.plans where code = 'free'));

  -- Refusals.
  insert into check_results values ('an unknown user is recorded and ignored',
    public.payments_apply_event('pp', 'e9', 'activated', gen_random_uuid(), 'plus', soon, null) ->> 'outcome' = 'unknown_user');
  insert into check_results values ('an unknown plan is refused', public.payments_apply_event('pp', 'e10', 'activated', b, 'nope', soon, null) ->> 'outcome' = 'unknown_plan');
  insert into check_results values ('an inactive plan is refused', public.payments_apply_event('pp', 'e11', 'activated', b, 'old', soon, null) ->> 'outcome' = 'unknown_plan');
  insert into check_results values ('a past period end is refused', public.payments_apply_event('pp', 'e12', 'activated', b, 'plus', now() - interval '1 day', null) ->> 'outcome' = 'bad_period');
  insert into check_results values ('failure for a student with no payment subscription does nothing',
    public.payments_apply_event('pp', 'e13', 'payment_failed', b, null, null, null) ->> 'outcome' = 'no_payment_subscription');
  begin perform public.payments_apply_event('pp', 'e14', 'bogus', b, null, null, null); insert into check_results values ('an unknown event type is refused', false);
  exception when sqlstate '22023' then insert into check_results values ('an unknown event type is refused', true); end;

  -- An admin or promo grant is never overwritten by a payment.
  insert into private.subscriptions (user_id, plan_id, status, source, period_end)
  values (b, (select id from private.plans where code = 'pro'), 'active', 'admin', now() + interval '10 days');
  r := public.payments_apply_event('pp', 'e15', 'activated', b, 'plus', soon, null);
  insert into check_results values ('a payment does not override an admin grant', r ->> 'outcome' = 'kept_admin_subscription'
    and (select plan_id = (select id from private.plans where code = 'pro') and source = 'admin' from private.subscriptions where user_id = b and status = 'active'));
  insert into check_results values ('a refund does not end an admin grant',
    public.payments_apply_event('pp', 'e16', 'refunded', b, null, null, null) ->> 'outcome' = 'no_payment_subscription'
    and (select status = 'active' from private.subscriptions where user_id = b and source = 'admin'));

  -- Records.
  insert into check_results values ('every event is recorded once with its outcome',
    (select count(*) = 16 from private.payment_events) and not exists (select 1 from private.payment_events where outcome = 'received'));
  insert into check_results values ('events are audited without card data or payloads',
    (select count(*) >= 15 from private.admin_audit where action like 'payment.%')
    and not exists (select 1 from private.admin_audit where action like 'payment.%' and after_value::text ~* 'card|pan|cvv'));
  delete from auth.users where id = a;
  insert into check_results values ('deleting a student removes their subscription', not exists (select 1 from private.subscriptions where user_id = a));
end $$;

select name from check_results where not ok order by name;
select count(*) as checks from check_results;
do $$ begin
  if exists (select 1 from check_results where not ok) then raise exception 'payment gateway checks failed'; end if;
  if (select count(*) from check_results) < 24 then raise exception 'payment gateway checks ran too few checks'; end if;
end $$;
rollback;
