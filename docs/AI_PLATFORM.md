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
