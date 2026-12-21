#!/usr/bin/env bash
# Race tests for the AI quota functions. Many real database connections call ai_reserve / ai_settle /
# ai_reap at the same moment; the totals must still be exact. Needs the migrations applied and the
# usual PG* environment variables. It creates its own test rows and removes them when it ends.
#   bash supabase/tests/ai_concurrency_check.sh
set -u
FAILS=0
TMP=$(mktemp -d)
Q() { psql -v ON_ERROR_STOP=1 -qAt -c "$1"; }

check() { # name, condition result (0 = pass)
  if [ "$2" -eq 0 ]; then echo "ok   $1"; else echo "FAIL $1"; FAILS=$((FAILS + 1)); fi
}

cleanup() {
  Q "update private.system_settings set value = 'false'::jsonb where key = 'pool_enabled';" >/dev/null
  Q "delete from auth.users where email like 'race-%@example.test';" >/dev/null
  Q "delete from private.ai_providers where code = 'zz_race';" >/dev/null
  Q "update private.ai_features set enabled = false where id = 'qgen.create';" >/dev/null
  rm -rf "$TMP"
}
trap cleanup EXIT

PROV=$(Q "insert into private.ai_providers (code, label, enabled, price_class, commercial_ok, human_review, trains_on_data, terms_url, terms_verified_at, eligible, eligible_by, eligible_at)
  values ('zz_race', 'race test', true, 'free', true, false, false, 'https://example.test/terms', current_date, false, null, null) returning id;")
# Eligible needs a decider: use a throwaway user.
OWNER=$(Q "insert into auth.users (id, email) values (gen_random_uuid(), 'race-owner@example.test') returning id;")
Q "update private.ai_providers set eligible = true, eligible_by = '$OWNER', eligible_at = now() where id = '$PROV';"
MODEL=$(Q "insert into private.ai_models (provider_id, model, enabled, price_class, rpm, rpd, tpm, tpd, verified_at)
  values ('$PROV', 'race-model', true, 'free', 1000, 1000, 1000000, 10000000, current_date) returning id;")
Q "update private.ai_features set enabled = true where id = 'qgen.create';"
Q "update private.system_settings set value = 'true'::jsonb where key = 'pool_enabled';"

new_user() { # daily_requests concurrent
  local id
  id=$(Q "insert into auth.users (id, email) values (gen_random_uuid(), 'race-' || gen_random_uuid() || '@example.test') returning id;")
  Q "insert into private.user_ai_consent (user_id, adult_confirmed, notice_version) values ('$id', true, private.setting_text('notice_version'));"
  Q "insert into private.entitlement_overrides (user_id, key, int_value) values
       ('$id', 'ai.pool_daily_requests', $1), ('$id', 'ai.pool_monthly_requests', 100000),
       ('$id', 'ai.pool_daily_tokens', 100000000), ('$id', 'ai.pool_monthly_tokens', 1000000000),
       ('$id', 'ai.pool_max_concurrent', $2);" >/dev/null
  echo "$id"
}

wait_all() { wait; }

# 1. 50 parallel requests, a limit of 10 a day: exactly 10 succeed.
U=$(new_user 10 100)
for i in $(seq 1 50); do
  Q "select public.ai_reserve('$U', gen_random_uuid(), 'qgen.create', 100, '$MODEL') ->> 'state';" > "$TMP/t1_$i" &
done
wait_all
OKS=$(cat "$TMP"/t1_* | grep -c '^reserved$')
CNT=$(Q "select requests from private.usage_counters where user_id = '$U' and scope = 'day';")
[ "$OKS" -eq 10 ] && [ "$CNT" -eq 10 ]; check "50 parallel reserves, limit 10: exactly 10 succeed and the counter is 10 (got $OKS / $CNT)" $?

# 2. 20 parallel reserves with the same request id: one reservation, counted once.
U=$(new_user 100 100)
RID=$(Q "select gen_random_uuid();")
for i in $(seq 1 20); do
  Q "select public.ai_reserve('$U', '$RID', 'qgen.create', 100, '$MODEL') ->> 'state';" > "$TMP/t2_$i" &
done
wait_all
OKS=$(cat "$TMP"/t2_* | grep -c '^reserved$')
CNT=$(Q "select requests from private.usage_counters where user_id = '$U' and scope = 'day';")
ROWS=$(Q "select count(*) from private.ai_reservations where user_id = '$U';")
[ "$OKS" -eq 1 ] && [ "$CNT" -eq 1 ] && [ "$ROWS" -eq 1 ]; check "20 parallel reserves with one request id: one reservation, counted once (got $OKS / $CNT / $ROWS)" $?

# 3. 50 different students against a pool that allows 20 (80% of 25 requests a day).
Q "update private.ai_models set rpd = 25 where id = '$MODEL';"
Q "delete from private.pool_counters where model_id = '$MODEL';"
USERS=()
for i in $(seq 1 50); do USERS+=("$(new_user 5 5)"); done
for i in $(seq 0 49); do
  Q "select public.ai_reserve('${USERS[$i]}', gen_random_uuid(), 'qgen.create', 100, '$MODEL') ->> 'state';" > "$TMP/t3_$i" &
done
wait_all
OKS=$(cat "$TMP"/t3_* | grep -c '^reserved$')
POOL=$(Q "select requests from private.pool_counters where model_id = '$MODEL' and scope = 'day';")
[ "$OKS" -eq 20 ] && [ "$POOL" -eq 20 ]; check "50 students, pool limit 20: exactly 20 succeed and the pool counter is 20 (got $OKS / $POOL)" $?
Q "update private.ai_models set rpd = 1000 where id = '$MODEL';"

# 4. Settle the same request from 10 connections at once: counted once, one ledger row.
U=$(new_user 100 100)
RID=$(Q "select gen_random_uuid();")
Q "select public.ai_reserve('$U', '$RID', 'qgen.create', 1000, '$MODEL');" >/dev/null
for i in $(seq 1 10); do
  Q "select public.ai_settle('$U', '$RID', 'ok', 300, 400, 'zz_race', 'race-model', 100, 0) ->> 'state';" > "$TMP/t4_$i" &
done
wait_all
SETTLED=$(cat "$TMP"/t4_* | grep -c '^settled$')
TOK=$(Q "select tokens from private.usage_counters where user_id = '$U' and scope = 'day';")
INF=$(Q "select inflight from private.usage_counters where user_id = '$U' and scope = 'day';")
ROWS=$(Q "select count(*) from private.ai_usage where user_id = '$U';")
[ "$SETTLED" -eq 1 ] && [ "$TOK" -eq 700 ] && [ "$INF" -eq 0 ] && [ "$ROWS" -eq 1 ]; check "10 parallel settles: applied once, 700 tokens, nothing in flight, one ledger row (got $SETTLED / $TOK / $INF / $ROWS)" $?

# 5. Settle and reap racing on expired reservations: the final numbers are the same either way.
BAD=0
for round in $(seq 1 15); do
  U=$(new_user 100 100)
  RID=$(Q "select gen_random_uuid();")
  Q "select public.ai_reserve('$U', '$RID', 'qgen.create', 1000, '$MODEL');" >/dev/null
  Q "update private.ai_reservations set expires_at = now() - interval '1 second' where user_id = '$U';"
  Q "select public.ai_settle('$U', '$RID', 'ok', 300, 400, 'zz_race', 'race-model', 100, 0);" >/dev/null &
  Q "select public.ai_reap();" >/dev/null &
  Q "select public.ai_reap();" >/dev/null &
  wait_all
  ROW=$(Q "select requests || ',' || tokens || ',' || inflight from private.usage_counters where user_id = '$U' and scope = 'day';")
  [ "$ROW" = "1,700,0" ] || BAD=$((BAD + 1))
done
[ "$BAD" -eq 0 ]; check "settle racing reap over 15 rounds: always 1 request, 700 tokens, nothing in flight (bad rounds: $BAD)" $?

# 6. A concurrency cap of 2 with 10 parallel requests: exactly 2 run.
U=$(new_user 100 2)
for i in $(seq 1 10); do
  Q "select public.ai_reserve('$U', gen_random_uuid(), 'qgen.create', 100, '$MODEL') ->> 'state';" > "$TMP/t6_$i" &
done
wait_all
OKS=$(cat "$TMP"/t6_* | grep -c '^reserved$')
INF=$(Q "select inflight from private.usage_counters where user_id = '$U' and scope = 'day';")
[ "$OKS" -eq 2 ] && [ "$INF" -eq 2 ]; check "10 parallel requests, cap 2: exactly 2 run (got $OKS / $INF)" $?

# 7. Many students reserving and settling together leave every counter balanced.
U=$(new_user 1000 1000)
for i in $(seq 1 30); do
  (RID=$(Q "select gen_random_uuid();")
   Q "select public.ai_reserve('$U', '$RID', 'qgen.create', 500, '$MODEL');" >/dev/null
   Q "select public.ai_settle('$U', '$RID', 'ok', 100, 100, 'zz_race', 'race-model', 5, 0);" >/dev/null) &
done
wait_all
ROW=$(Q "select requests || ',' || tokens || ',' || inflight from private.usage_counters where user_id = '$U' and scope = 'day';")
[ "$ROW" = "30,6000,0" ]; check "30 parallel reserve-and-settle cycles: 30 requests, 6000 tokens, nothing in flight (got $ROW)" $?

echo
if [ "$FAILS" -ne 0 ]; then echo "$FAILS concurrency check(s) failed"; exit 1; fi
echo "All concurrency checks passed"
