-- Learivo entitlements core (Phase 1 of the AI, subscription and admin blueprint).
--
-- Adds, in the private schema (not exposed through the API): admin roles, plans, prices,
-- an entitlement catalog and per-plan values, subscriptions, per-user overrides, system settings
-- and an append-only admin audit log. Students read their own plan only through two functions,
-- my_entitlements() and list_plans(). Nothing here calls an AI provider, takes a payment or
-- changes what a student can do today: the only seeded plan is "free" and it grants nothing the
-- app uses yet.
--
-- Additive only. To undo (data in these tables is lost; nothing else depends on them yet):
--   drop function public.my_entitlements(); drop function public.list_plans();
--   drop table private.admin_audit, private.system_settings, private.entitlement_overrides,
--     private.subscriptions, private.plan_entitlements, private.entitlement_catalog,
--     private.plan_prices, private.plans, private.admin_users cascade;
--   drop function private.is_admin(uuid), private.current_plan_id(uuid), private.ent_int(uuid, text),
--     private.ent_bool(uuid, text), private.setting_text(text), private.setting_bool(text),
--     private.setting_int(text), private.audit_no_change();

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------
-- Admins. Only the service role (server) reads this; the first owner is added by hand with SQL.
-- ---------------------------------------------------------------------------------------------
create table private.admin_users (
  user_id uuid primary key references auth.users (id) on delete cascade,
  role text not null check (role in ('owner', 'admin', 'support')),
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------------------------
-- Plans, prices and what each plan grants. Plan names, prices and numbers are rows, not code.
-- ---------------------------------------------------------------------------------------------
create table private.plans (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[a-z][a-z0-9_-]{1,30}$'),
  name text not null check (char_length(name) between 1 and 60),
  description text not null default '' check (char_length(description) <= 500),
  active boolean not null default true,
  is_public boolean not null default true,
  sort integer not null default 100,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger plans_updated before update on private.plans
  for each row execute function public.set_updated_at();

create table private.plan_prices (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid not null references private.plans (id) on delete cascade,
  period text not null check (period in ('month', 'year')),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  amount_minor integer not null check (amount_minor >= 0),
  active boolean not null default true,
  gateway_refs jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  unique (plan_id, period, currency)
);

-- Every entitlement key must be declared here, so a typo in a plan row is refused by the database.
create table private.entitlement_catalog (
  key text primary key check (key ~ '^[a-z][a-z0-9_.]{1,60}$'),
  kind text not null check (kind in ('bool', 'int')),
  default_bool boolean,
  default_int integer,
  description text not null default '',
  check ((kind = 'bool' and default_bool is not null and default_int is null)
      or (kind = 'int' and default_int is not null and default_bool is null))
);

create table private.plan_entitlements (
  plan_id uuid not null references private.plans (id) on delete cascade,
  key text not null references private.entitlement_catalog (key) on delete cascade,
  bool_value boolean,
  int_value integer,
  primary key (plan_id, key),
  check ((bool_value is not null) <> (int_value is not null))
);

-- ---------------------------------------------------------------------------------------------
-- Subscriptions. A student with no current row is on the free plan.
-- ---------------------------------------------------------------------------------------------
create table private.subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  plan_id uuid not null references private.plans (id),
  status text not null check (status in ('active', 'grace', 'past_due', 'canceled', 'expired')),
  source text not null check (source in ('payment', 'admin', 'promo')),
  period_start timestamptz not null default now(),
  period_end timestamptz,
  grace_until timestamptz,
  cancel_at_period_end boolean not null default false,
  note text not null default '' check (char_length(note) <= 300),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger subscriptions_updated before update on private.subscriptions
  for each row execute function public.set_updated_at();
-- At most one open subscription per student, so "the current plan" is never ambiguous.
create unique index subscriptions_one_open on private.subscriptions (user_id)
  where status in ('active', 'grace', 'past_due');
create index subscriptions_plan on private.subscriptions (plan_id);

-- Per-student exceptions (a promo, a support grant). They can expire.
create table private.entitlement_overrides (
  user_id uuid not null references auth.users (id) on delete cascade,
  key text not null references private.entitlement_catalog (key) on delete cascade,
  bool_value boolean,
  int_value integer,
  expires_at timestamptz,
  note text not null default '' check (char_length(note) <= 300),
  created_at timestamptz not null default now(),
  primary key (user_id, key),
  check ((bool_value is not null) <> (int_value is not null))
);

-- ---------------------------------------------------------------------------------------------
-- System settings and the append-only admin audit log.
-- ---------------------------------------------------------------------------------------------
create table private.system_settings (
  key text primary key,
  value jsonb not null,
  updated_by uuid references auth.users (id) on delete set null,
  updated_at timestamptz not null default now()
);

create table private.admin_audit (
  id bigint generated always as identity primary key,
  -- A plain id, not a foreign key: the log is append-only, and deleting an admin's account must not touch it.
  actor uuid,
  action text not null check (char_length(action) between 1 and 80),
  target text not null default '',
  before_value jsonb,
  after_value jsonb,
  at timestamptz not null default now()
);

create function private.audit_no_change()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception 'The admin audit log cannot be changed or deleted' using errcode = '42501';
end;
$$;
create trigger admin_audit_append_only before update or delete on private.admin_audit
  for each row execute function private.audit_no_change();
create trigger admin_audit_no_truncate before truncate on private.admin_audit
  for each statement execute function private.audit_no_change();

-- Nothing in the private schema is reachable by visitors or students directly.
alter table private.admin_users enable row level security;
alter table private.plans enable row level security;
alter table private.plan_prices enable row level security;
alter table private.entitlement_catalog enable row level security;
alter table private.plan_entitlements enable row level security;
alter table private.subscriptions enable row level security;
alter table private.entitlement_overrides enable row level security;
alter table private.system_settings enable row level security;
alter table private.admin_audit enable row level security;
alter table private.admin_users force row level security;
alter table private.plans force row level security;
alter table private.plan_prices force row level security;
alter table private.entitlement_catalog force row level security;
alter table private.plan_entitlements force row level security;
alter table private.subscriptions force row level security;
alter table private.entitlement_overrides force row level security;
alter table private.system_settings force row level security;
alter table private.admin_audit force row level security;

revoke all on all tables in schema private from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------
-- Seeds: the entitlement keys the AI pool uses, a free plan, and safe settings (pool closed).
-- ---------------------------------------------------------------------------------------------
insert into private.entitlement_catalog (key, kind, default_int, description) values
  ('ai.pool_daily_requests', 'int', 0, 'Learivo AI pool requests per day (midnight Asia/Dhaka)'),
  ('ai.pool_monthly_requests', 'int', 0, 'Learivo AI pool requests per month'),
  ('ai.pool_daily_tokens', 'int', 0, 'Learivo AI pool tokens per day'),
  ('ai.pool_monthly_tokens', 'int', 0, 'Learivo AI pool tokens per month'),
  ('ai.pool_max_concurrent', 'int', 1, 'Learivo AI pool requests running at the same time');

insert into private.plans (code, name, description, sort)
values ('free', 'Free', 'The whole core app, your own AI key, and a small shared AI allowance while it is open.', 0);

insert into private.plan_entitlements (plan_id, key, int_value)
select p.id, e.key, e.v
from private.plans p
cross join (values
  ('ai.pool_daily_requests', 3),
  ('ai.pool_monthly_requests', 60),
  ('ai.pool_daily_tokens', 15000),
  ('ai.pool_monthly_tokens', 300000),
  ('ai.pool_max_concurrent', 2)
) as e (key, v)
where p.code = 'free';

insert into private.system_settings (key, value) values
  ('pool_enabled', 'false'::jsonb),
  ('free_only', 'true'::jsonb),
  ('emergency_stop', 'false'::jsonb),
  ('pool_margin_percent', '80'::jsonb),
  ('reset_timezone', '"Asia/Dhaka"'::jsonb),
  ('monthly_spend_limit_minor', '0'::jsonb),
  ('notice_version', '"2026-12"'::jsonb);

-- ---------------------------------------------------------------------------------------------
-- Helpers (private; no API role can call them).
-- ---------------------------------------------------------------------------------------------
create function private.setting_text(p_key text)
returns text
language sql stable
set search_path = ''
as $$ select value #>> '{}' from private.system_settings where key = p_key $$;

create function private.setting_bool(p_key text)
returns boolean
language sql stable
set search_path = ''
as $$ select coalesce((select (value #>> '{}')::boolean from private.system_settings where key = p_key), false) $$;

create function private.setting_int(p_key text)
returns integer
language sql stable
set search_path = ''
as $$ select coalesce((select (value #>> '{}')::integer from private.system_settings where key = p_key), 0) $$;

create function private.is_admin(p_user uuid)
returns boolean
language sql stable
set search_path = ''
as $$ select exists (select 1 from private.admin_users where user_id = p_user) $$;

-- The plan that applies to a student right now: an open subscription that has not run out, else free.
create function private.current_plan_id(p_user uuid)
returns uuid
language sql stable
set search_path = ''
as $$
  select coalesce(
    (select s.plan_id
       from private.subscriptions s
      where s.user_id = p_user
        and ((s.status = 'active' and (s.period_end is null or s.period_end > now()))
          or (s.status in ('grace', 'past_due') and s.grace_until is not null and s.grace_until > now()))
      order by s.created_at desc
      limit 1),
    (select id from private.plans where code = 'free'))
$$;

-- Value of one entitlement for one student: override, then plan, then free plan, then catalog default.
create function private.ent_int(p_user uuid, p_key text)
returns integer
language sql stable
set search_path = ''
as $$
  select coalesce(
    (select o.int_value from private.entitlement_overrides o
      where o.user_id = p_user and o.key = p_key and (o.expires_at is null or o.expires_at > now())),
    (select pe.int_value from private.plan_entitlements pe
      where pe.plan_id = private.current_plan_id(p_user) and pe.key = p_key),
    (select pe.int_value from private.plan_entitlements pe
      join private.plans f on f.id = pe.plan_id and f.code = 'free' where pe.key = p_key),
    (select c.default_int from private.entitlement_catalog c where c.key = p_key),
    0)
$$;

create function private.ent_bool(p_user uuid, p_key text)
returns boolean
language sql stable
set search_path = ''
as $$
  select coalesce(
    (select o.bool_value from private.entitlement_overrides o
      where o.user_id = p_user and o.key = p_key and (o.expires_at is null or o.expires_at > now())),
    (select pe.bool_value from private.plan_entitlements pe
      where pe.plan_id = private.current_plan_id(p_user) and pe.key = p_key),
    (select pe.bool_value from private.plan_entitlements pe
      join private.plans f on f.id = pe.plan_id and f.code = 'free' where pe.key = p_key),
    (select c.default_bool from private.entitlement_catalog c where c.key = p_key),
    false)
$$;

-- ---------------------------------------------------------------------------------------------
-- What a signed-in student may read: their own plan and the public plan list.
-- ---------------------------------------------------------------------------------------------
create function public.my_entitlements()
returns jsonb
language plpgsql stable
security definer
set search_path = ''
as $$
declare
  u uuid := auth.uid();
  pid uuid;
  sub record;
begin
  if u is null then
    raise exception 'Not signed in' using errcode = '28000';
  end if;
  pid := private.current_plan_id(u);
  select s.status, s.period_end, s.cancel_at_period_end, s.source into sub
    from private.subscriptions s
   where s.user_id = u and s.plan_id = pid and s.status in ('active', 'grace', 'past_due')
   order by s.created_at desc limit 1;
  return jsonb_build_object(
    'plan', (select jsonb_build_object('code', p.code, 'name', p.name) from private.plans p where p.id = pid),
    'status', coalesce(sub.status, 'free'),
    'period_end', sub.period_end,
    'cancel_at_period_end', coalesce(sub.cancel_at_period_end, false),
    'source', sub.source,
    'entitlements', (
      select coalesce(jsonb_object_agg(c.key,
        case c.kind when 'bool' then to_jsonb(private.ent_bool(u, c.key)) else to_jsonb(private.ent_int(u, c.key)) end), '{}'::jsonb)
      from private.entitlement_catalog c)
  );
end;
$$;

create function public.list_plans()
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
      'code', p.code, 'name', p.name, 'description', p.description,
      'prices', coalesce((select jsonb_agg(jsonb_build_object('period', x.period, 'currency', x.currency, 'amount_minor', x.amount_minor)
                            order by x.period, x.currency)
                            from private.plan_prices x where x.plan_id = p.id and x.active), '[]'::jsonb),
      'entitlements', coalesce((select jsonb_object_agg(e.key, coalesce(to_jsonb(e.int_value), to_jsonb(e.bool_value)))
                                  from private.plan_entitlements e where e.plan_id = p.id), '{}'::jsonb))
      order by p.sort, p.code)
    from private.plans p where p.active and p.is_public), '[]'::jsonb);
end;
$$;

revoke all on function public.my_entitlements() from public, anon;
revoke all on function public.list_plans() from public, anon;
grant execute on function public.my_entitlements() to authenticated;
grant execute on function public.list_plans() to authenticated;

revoke all on all functions in schema private from public, anon, authenticated;
