-- Learivo payment gateway layer. NO payment provider is connected: this is the provider-neutral part
-- that any provider's webhook will feed once one is chosen and verified. Nothing here moves money.
--   private.payment_events        every event seen once (idempotency). No card data, no raw payload.
--   public.payments_apply_event() server only: turns one verified event into the student's subscription.
-- Rules: the same event twice changes nothing; a subscription granted by an admin or promo is never
-- overwritten by a payment; a failed payment gives a 3 day grace period; cancel keeps access to period end.
--
-- Roll back with:
--   drop function public.payments_apply_event(text, text, text, uuid, text, timestamptz, text);
--   drop table private.payment_events;

create table private.payment_events (
  provider text not null check (provider ~ '^[a-z][a-z0-9_-]{1,30}$'),
  event_id text not null check (char_length(event_id) between 1 and 200),
  event_type text not null,
  user_id uuid,
  plan_code text,
  outcome text not null,
  received_at timestamptz not null default now(),
  primary key (provider, event_id)
);
alter table private.payment_events enable row level security;
alter table private.payment_events force row level security;
revoke all on private.payment_events from public, anon, authenticated;

create function public.payments_apply_event(
  p_provider text, p_event_id text, p_type text, p_user uuid, p_plan_code text,
  p_period_end timestamptz, p_ref text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  pid uuid;
  cur private.subscriptions;
  res text;
  has_cur boolean;
begin
  if p_type not in ('activated', 'renewed', 'payment_failed', 'canceled', 'expired', 'refunded') then
    raise exception 'unknown event type' using errcode = '22023';
  end if;
  -- Idempotency: the first sight of an event wins, every repeat is a no-op.
  insert into private.payment_events (provider, event_id, event_type, user_id, plan_code, outcome)
  values (p_provider, p_event_id, p_type, p_user, p_plan_code, 'received')
  on conflict do nothing;
  if not found then return jsonb_build_object('outcome', 'duplicate'); end if;

  if not exists (select 1 from auth.users where id = p_user) then
    res := 'unknown_user';
  else
    select * into cur from private.subscriptions
     where user_id = p_user and status in ('active', 'grace', 'past_due') for update;
    has_cur := found;
    if p_type in ('activated', 'renewed') then
      select id into pid from private.plans where code = p_plan_code and active;
      if pid is null then
        res := 'unknown_plan';
      elsif p_period_end is null or p_period_end <= now() then
        res := 'bad_period';
      elsif has_cur and cur.source <> 'payment' then
        res := 'kept_admin_subscription';      -- never override an admin or promo grant
      elsif has_cur and cur.plan_id = pid then
        update private.subscriptions set status = 'active', grace_until = null, cancel_at_period_end = false,
               period_end = greatest(coalesce(period_end, p_period_end), p_period_end)
         where id = cur.id;
        res := 'extended';
      else
        if has_cur then update private.subscriptions set status = 'expired' where id = cur.id; end if;
        insert into private.subscriptions (user_id, plan_id, status, source, period_end, note)
        values (p_user, pid, 'active', 'payment', p_period_end, left(coalesce(p_ref, ''), 300));
        res := 'started';
      end if;
    elsif not has_cur or cur.source <> 'payment' then
      res := 'no_payment_subscription';
    elsif p_type = 'payment_failed' then
      update private.subscriptions set status = 'past_due', grace_until = now() + interval '3 days' where id = cur.id;
      res := 'grace';
    elsif p_type = 'canceled' then
      update private.subscriptions set cancel_at_period_end = true where id = cur.id;
      res := 'cancel_at_period_end';
    else   -- expired, refunded: access ends now
      update private.subscriptions set status = 'expired', grace_until = null, period_end = now() where id = cur.id;
      res := 'ended';
    end if;
  end if;

  update private.payment_events set outcome = res where provider = p_provider and event_id = p_event_id;
  insert into private.admin_audit (actor, action, target, before_value, after_value)
  values (null, 'payment.' || p_type, p_user::text, null, jsonb_build_object('provider', p_provider, 'outcome', res, 'plan', p_plan_code));
  return jsonb_build_object('outcome', res);
end;
$$;

revoke all on function public.payments_apply_event(text, text, text, uuid, text, timestamptz, text) from public, anon, authenticated;
grant execute on function public.payments_apply_event(text, text, text, uuid, text, timestamptz, text) to service_role;
