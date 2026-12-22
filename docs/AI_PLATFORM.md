# AI platform, plans and admin: decisions and Phase 1

Source of truth for the Learivo AI, subscription and admin work. The full reasoning and the research behind it are in the blueprint document (Revision 2, 2026-12-21). This file records what was decided and what exists in the repository.

## Decisions (owner approved Phase 1 on 2026-12-21 and asked for the legally safest default)

- **Two separate AI paths.** BYOK (the student's own key, browser straight to the provider, already works, never touches Learivo servers or quota) and the **Learivo AI pool** (central keys, signed-in, plan and quota enforced on the server). A failure on one never falls back to the other; only a tap switches.
- **The pool is closed by default.** `private.system_settings.pool_enabled = false`, and every provider in the registry is `eligible = false`. With the pool closed Learivo behaves exactly as before.
- **Provider eligibility is enforced by the database.** A provider can only be marked eligible when its price class is `free`, commercial use is confirmed, it does not train on prompts, humans do not review them, its terms were read (date and URL stored) and a decider is recorded. Findings so far (read 2026-12-20): Gemini free tier is ineligible (training, human review, no EEA, no apps likely used by under-18s); Cerebras is a $5 trial, not free; Groq is conditional (18 or older, "not for consumer use" is unclear, needs written confirmation); OpenRouter free models are conditional (per-model data policy).
- **Adults only for the pool.** A student must confirm "18 or older" and the AI notice (`confirm_ai_notice()`, versioned in `notice_version`). Everyone else keeps BYOK and the copy-and-paste prompt route.
- **Paid plans sell product features first.** The AI pool allowance on paid plans stays at 0 until funded capacity exists and the owner approves. Existing features stay free.
- **Entitlements are data.** Plans, prices and numbers are rows; every key must be declared in `private.entitlement_catalog`.
- **Allowances reset at midnight Asia/Dhaka** (`reset_timezone`). Provider-side counters are a local guard at 80% of the documented limits (`pool_margin_percent`); real 429 replies override them.

## What Phase 1 added (database only)

No Edge Function, no provider call, no app change, nothing applied to the live project yet.

| Object                                                                                                                                                                | Purpose                                                                                                                          |
| --------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| `private.admin_users`, `plans`, `plan_prices`, `entitlement_catalog`, `plan_entitlements`, `subscriptions`, `entitlement_overrides`, `system_settings`, `admin_audit` | Roles, plans, prices, entitlements, subscriptions (one open per student), per-student overrides, settings, append-only audit log |
| `private.ai_providers`, `ai_models`, `ai_features`                                                                                                                    | The registry, with the eligibility policy as a table check                                                                       |
| `private.user_ai_consent`                                                                                                                                             | The adult and notice confirmation                                                                                                |
| `private.ai_reservations`, `usage_counters`, `pool_counters`, `ai_usage`                                                                                              | Idempotent reservations, per-student and per-model counters, the ledger (counts and timing only, never prompts or answers)       |
| `private.ai_jobs`, `ai_job_steps`                                                                                                                                     | For long tasks run as background jobs (used from Phase 2)                                                                        |
| `public.my_entitlements()`, `list_plans()`, `my_ai_allowance()`, `my_ai_usage()`, `confirm_ai_notice()`, `withdraw_ai_notice()`                                       | The only things a signed-in student can call; each reads their own data                                                          |
| `public.ai_reserve()`, `ai_settle()`, `ai_reap()`                                                                                                                     | Quota functions, server (service role) only                                                                                      |

The tables live in the `private` schema, which the API does not expose, so students and visitors cannot read them at all.

### How the quota functions work

- `ai_reserve` inserts a reservation keyed by (student, request id) with `ON CONFLICT DO NOTHING`; a repeat returns the earlier state and charges nothing. It then checks gates (pool open, emergency stop, consent, feature, model and provider eligibility, free-only, known limits) and counts in one `UPDATE ... WHERE under limit` per counter. If any counter refuses, a sub-transaction undoes the earlier increments and the reservation is marked refused with a reason (`daily_limit`, `monthly_limit`, `busy`, `pool_full`, ...). It commits before any provider call; no transaction stays open during an AI call.
- `ai_settle` locks the reservation; a second call changes nothing. Provider-reported tokens replace the estimate; with none reported the estimate stays and is marked `estimate`. A provider failure refunds the student but the pool keeps the charge (the provider may have counted it); a student error keeps the request and refunds the tokens.
- `ai_reap` releases reservations not settled within 2 minutes (refunding the student, not the pool) and tidies old rows. A late reply after expiry is still charged once. **It must be run every minute; the schedule (pg_cron) arrives with Phase 2 as a live-only migration.**

### First admin (when the admin screens exist)

One reviewed SQL statement run by the owner in the Supabase SQL editor: `insert into private.admin_users (user_id, role) values ('<the owner user id>', 'owner');`. No screen can create the first admin.

## What Phase 2 added (router, Edge Function, client module)

Still nothing applied to the live project, no real provider call, no visible change in the app: the pool is closed and no provider is eligible, so every pool request is refused before any provider is contacted.

| Object                                                         | Purpose                                                                                                                                                      |
| -------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `public.ai_pool_candidates(feature)` (server only)             | Models allowed to serve a feature now, best first: pool open, feature enabled, provider enabled and eligible, free-only respected, limits known, not resting |
| `public.ai_model_report(model, outcome, retry_after)` (server) | Circuit breaker: `rate_limited` rests the model for retry-after (30 s to 1 h), `error` 30 s, `down` 5 min, `ok` clears                                       |
| `supabase/functions/ai-request/` (`core.ts`, `index.ts`)       | Sign-in check, validation (24,000 characters, 4,000 output tokens), pick, atomic reserve, one provider call (45 s timeout), settle on every path             |
| `src/modules/ai/pool.ts`                                       | Client: `loadAllowance`, `poolUsable`, `askPool`, `PoolError.offerOwnKey` (the app may show a "use my own key" button; it never switches by itself)          |
| `20261221200100_ai_reap_schedule.sql` (**live only**, pg_cron) | Releases unsettled reservations every minute and trims old usage rows. Not run in CI (no pg_cron there)                                                      |

Rules kept: the provider key is read from an Edge secret named in the registry and sent only to the provider; a failed provider call is never charged; a repeated request id is a 409; no automatic second model and no fallback to the student's own key.

Tests: `src/modules/ai/server/aiRequest.test.ts` (30, fake provider and fake fetch), `src/modules/ai/pool.test.ts`, `supabase/tests/ai_router_check.sql` (25).

**Not done in Phase 2 (honest limits):** the long-task job worker and cancellation (tables exist; worker comes next); Supabase Edge limits (body size, streaming, CPU) are not measured because no staging project was approved; the function is not deployed; no UI chooser yet (the feature screens move to the pool in Phase 4).

## What Phase 2b added (long tasks as jobs)

Migration `20261221300000_ai_jobs` (not applied to the live project). A long task is split into steps (1 to 40); each step is one `ai-request` call with `job_id` and `step`, so no single call is long and the student can leave and come back.

- Student functions: `ai_job_create(feature, steps)` (pool open, feature enabled, one active job; an abandoned job older than 15 minutes stops blocking), `ai_job_status(job)` (owner only), `ai_job_cancel(job)`.
- Server functions: `ai_job_begin_step` (strict order, one step at a time, refused after cancel) and `ai_job_finish_step` (a failed step ends the job and keeps earlier answers; a step finishing after cancel is dropped without keeping its text).
- Prompts stay in the browser. The server keeps state and answer text only; `ai_reap` deletes expired jobs (24 hours) and their answers.
- A cancelled, finished or out-of-order step is refused with 409 before any quota is reserved or provider contacted. A refused reservation or failed provider call fails the step.
- Client: `createJob`, `jobStatus`, `cancelJob`, `runSteps` in `src/modules/ai/pool.ts`.
- Tests: `supabase/tests/ai_jobs_check.sql` (36), 4 Edge tests, 3 client tests.

## What Phase 3 added (provider eligibility, pilot, pool switch)

Migration `20261222000000_ai_admin_controls` (not applied to the live project). Nothing here calls a provider and nothing opens the pool by itself.

| Function (signed-in caller, role checked inside)                                              | Who                   | Rule                                                                                                       |
| --------------------------------------------------------------------------------------------- | --------------------- | ---------------------------------------------------------------------------------------------------------- |
| `admin_provider_terms(code, commercial_ok, human_review, trains, retention, terms_url, note)` | owner, admin          | Records what the terms say, dated today. **Always removes eligibility and enablement** until decided again |
| `admin_provider_decide(code, eligible, enabled)`                                              | owner                 | The database policy refuses unfavourable terms (for example Gemini free). Records who decided              |
| `admin_model_set(...)`                                                                        | owner, admin          | An enabled model needs price class free, a source link, tasks and all four limits                          |
| `admin_pool_set(open)`                                                                        | owner                 | Cannot open without an eligible, enabled provider that has an enabled, fully described free model          |
| `admin_emergency_stop(on)`                                                                    | owner, admin, support | Stops every pool request at once                                                                           |
| `admin_pilot_grant(student, per_day 1-50, days 1-90)` / `admin_pilot_revoke`                  | owner, admin          | A time-limited allowance for named students                                                                |
| `admin_plan_allowance(plan, key, value)`                                                      | owner                 | Setting the free plan's `ai.pool_daily_requests` to 0 makes the pool pilot-only                            |
| `admin_ai_status()`                                                                           | owner, admin, support | Providers, models, health, today's counts (no keys, no prompts)                                            |

Every change is written to the append-only audit log. Students and visitors are refused.

**How a pilot would go (each step needs the owner's go-ahead; none is done yet):**

1. The owner sends the Groq email (draft below) and keeps the written answer.
2. If Groq confirms in writing that a student-facing app may use the free plan: record the terms, decide eligibility, describe the model with the limits from Groq's page, set the free plan allowance to 0, add the Groq key as an Edge secret named `GROQ_API_KEY` (in the Supabase dashboard, never in chat), deploy `ai-request`, open the pool, grant the pilot to a few adult students.
3. If Groq does not confirm: the pool stays closed. Students keep their own key and the copy-and-paste route. Nothing is lost.

There is no admin screen yet (Phase 7). Until then the owner would run these functions in the Supabase SQL editor with the owner's id set for the session, for example: `select set_config('request.jwt.claims', '{"sub":"<owner user id>","role":"authenticated"}', false); select public.admin_ai_status();`. This recipe is tested only on plain Postgres, **not on the live project**.

Tests: `supabase/tests/ai_admin_check.sql` (47 checks, including an end-to-end run with a pilot student and a non-pilot student).

## What Phase 4 added (Question Generator uses the pool)

The question generator (Import, "Generate with AI") can now write questions through Learivo AI. **It is invisible while the pool is closed**: with `pool_open` false (the default) the screen is exactly as before.

- With the pool open the student sees "Which AI?": "Learivo AI (free daily allowance)" or "My own AI key". The screen always starts on the student's own key; the choice is remembered on the device and changed only by a tap.
- First use of Learivo AI asks for the adult (18 or older) and notice confirmation (`confirm_ai_notice`). Without it no request is sent.
- Pool batches are **10 questions** (not 25) because one pool answer is capped at 4,000 output tokens. The coverage plan uses feature `qgen.plan`, writing uses `qgen.create`. **Models must list both tasks `generate` and `plan`** when set up with `admin_model_set`.
- The screen shows "Used today: x of y requests" and the reset time (midnight, Bangladesh).
- When the pool refuses (daily limit, busy, closed, a failing provider) the message is shown, questions already written are kept, and a **"Use my own AI key instead"** button appears. The app never switches source on its own and never retries on the other path.
- Stop works between batches.
- Tests: `generatePool.test.ts` (4), `PromptMakerPool.test.tsx` (5); the existing AI flow test still passes unchanged (with the pool closed).

## Payment gateway layer (provider-neutral, no provider connected)

Per the owner (2026-12-22): payments are paused; only the gateway layer is built and left ready. **No payment provider is connected, no account exists, no credential is held, nothing here moves money.** The owner has no TIN, so a Bangladesh local gateway is out for now; an international provider is the future path, and only after its terms, fees and payout to Bangladesh are verified.

- `payments_apply_event(...)` (server only) turns one verified event into the student's subscription: `activated`, `renewed`, `payment_failed` (3 day grace, access kept), `canceled` (access until period end), `expired`, `refunded` (access ends now).
- Idempotent by (provider, event id): a repeat changes nothing. An older renewal never shortens a period. A payment never overrides an admin or promo grant. Unknown users, unknown or inactive plans and past period ends are recorded and ignored. Events are audited with no card data and no raw payload.
- Edge function `payments-webhook` (`core.ts`, `index.ts`, not deployed): HMAC-SHA256 signature over `timestamp.body`, 5 minute replay window, constant-time compare, 100 KB body cap. **Closed until the secret `PAYMENT_WEBHOOK_SECRET` is set** (503). Returns 200 for events it does not use, 500 on a recording failure so the provider retries. Only the neutral `generic` adapter exists; a real provider is added as one adapter after verification. Deploy with JWT verification off (the signature is the lock).
- No plan is purchasable: there is no Plus plan row, no price, no checkout, no button.
- Tests: `supabase/tests/payment_gateway_check.sql` (25), `src/modules/payments/server/webhook.test.ts` (17).

## Admin center (Phase 7)

Migration `20261222200000_admin_center` (not applied to the live project) and the screen **Settings, Administration, Admin** (`src/account/admin/`). It appears only for a signed-in student who has a row in `private.admin_users` (`am_i_admin()`); everyone else never sees the row and the page says it is for administrators. The screen only hides buttons by role; **the database enforces the same roles** on every function.

| Section                                                     | Owner | Admin | Support |
| ----------------------------------------------------------- | ----- | ----- | ------- |
| Status (pool, providers, models, today's counts)            | yes   | yes   | yes     |
| Emergency stop (two taps)                                   | yes   | yes   | yes     |
| Open or close the pool                                      | yes   | no    | no      |
| Provider terms, model and limits                            | yes   | yes   | no      |
| Make a provider eligible or disable it                      | yes   | no    | no      |
| Pilot students (found by exact email, audited)              | yes   | yes   | no      |
| Free plan allowance                                         | yes   | no    | no      |
| Recent changes (audit, shows the role, not the person's id) | yes   | yes   | yes     |

Risky actions need a second tap. Server refusals are shown in plain words. The admin cannot read a student's questions, notes or answers: no function here exposes them.

The first owner is still added once by hand with SQL (see "first admin" above). Tests: `ai_admin_check.sql` (60 checks now), `src/account/admin/AdminPanel.test.tsx` (10), schema audit 267.

## Hardening and runbook (Phase 8)

**What was hardened (all tested):**

- `ai-request` reads at most 120,000 bytes (checked by header and while reading), CORS only for `https://learivo.pages.dev` and its preview subdomains (secret `ALLOWED_ORIGINS` can change the list), no database call before a login token is present.
- The prompt, the provider's error text and the key never reach the answer, the usage record, the model report or the audit log (test with a provider that throws all three).
- Flood guard (migration `20261222300000_ai_flood_guard`): found by measurement that 300 refused attempts left 300 rows. Now 60 refused attempts an hour per student, then `too_many_attempts` (429) and nothing stored. Known request ids still return their stored answer. The quota logic itself is unchanged (moved to `private.ai_reserve_core`).
- Schema audit now also proves: every owner-rights function pins `search_path`, students and visitors cannot use the private schema, no function in `private` is callable by them (316 checks).

**Limits that stay (not fixable in code):** a signed-in attacker can still make Supabase Edge invocations, which count against the monthly allowance of the plan (500,000 on Free). The quota stops AI use and storage growth, not the invocations themselves. Watch the Edge Function usage graph in the Supabase dashboard; the emergency stop and deleting the function are the brakes.

**If something goes wrong (owner, from the phone):**

1. _Strange AI use or a provider complaint:_ Settings, Administration, Admin, **Emergency stop** (two taps). Every pool request is refused at once. Students keep their own key.
2. _A provider's key may have leaked:_ in the provider's dashboard revoke the key, then in Supabase, Edge Functions, Secrets, replace `<NAME>_API_KEY`. Never paste a key in chat. Then release the stop.
3. _A provider changed its terms:_ Admin, Provider terms, save the new terms. The provider drops to "not eligible" on its own; the owner decides again.
4. _A provider is down or rate-limiting:_ nothing to do. The model rests (30 seconds to 1 hour), students see "Learivo AI is resting" and can tap "Use my own AI key".
5. _Students report wrong answers or limits:_ Admin, Recent changes shows who changed what and when.
6. _Roll back a migration:_ each migration file starts with its own rollback SQL. Nothing is rolled back without the owner's approval.

**Before the first student sees Learivo AI (all still open, none done):** owner approval of the exact SQL for migrations 20261221000000 to 20261222300000 on the live project; first owner row in `private.admin_users`; Groq's written answer recorded; provider key stored as an Edge secret; `ai-request` deployed and tested with one adult pilot student; Edge limits measured on a staging project (body size, streaming, CPU).

## Tests

- `supabase/tests/ai_foundation_check.sql`: privacy, seeds, eligibility policy, plan and override resolution, grace and expiry, audit log, student-visible functions, every refusal reason, idempotency, settle and reap rules, account deletion.
- `supabase/tests/ai_concurrency_check.sh`: parallel connections: 50 reserves against a limit of 10 give exactly 10; 20 with one id give one; 50 students against a pool limit of 20 give 20; 10 parallel settles apply once; settle racing reap over 15 rounds; a concurrency cap of 2; 30 reserve-and-settle cycles balance.
- `supabase/tests/schema_audit_check.sql` now also locks the private schema and the server-only functions.
- Both new scripts run in the CI `database` job.

## Not yet done (later phases)

Phase 2: the `ai-request` Edge Function with a fake provider, the BYOK / pool chooser in the app, the job worker, Supabase limit measurements on staging, the `ai_reap` schedule. Phase 3: written provider confirmations, owner marks eligibility, the disclosure text on screen, a small pilot. Phases 4 to 9: feature migration, subscription screens, payments (nothing live without owner-approved merchant credentials), admin center, hardening, production readiness.

## Draft email to Groq (the owner sends it; never include keys)

Subject: Confirmation of free-plan use for a student study app

> Hello Groq team,
>
> We build Learivo, a web app where students keep a private question bank and practise for exams. We would like to offer a small, rate-limited AI helper (explaining an answer, drafting practice questions) through the Groq API, using our own organisation's free plan.
>
> Before we enable it, please confirm in writing: (1) whether a free-plan organisation may power an end-user-facing app like this, given that the Services Agreement describes the services as not for consumer use; (2) whether prompts and outputs are used for model training or reviewed by people on the free plan, and how long they are retained; (3) how to enable zero data retention for our organisation; (4) whether the free-plan limits are per organisation and per model as the rate-limits page shows, and whether limits for different models are independent; (5) the minimum age we must enforce on our users (we plan to require 18 or older for this feature).
>
> Thank you,
> [Name], Learivo

Do not enable the pool until the answers are recorded in `private.ai_providers` (terms URL, date, decision) by the owner.
