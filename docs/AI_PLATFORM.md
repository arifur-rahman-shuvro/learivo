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
