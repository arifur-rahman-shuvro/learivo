# Status

Last updated 2026-12-15. This is the one place that says what is built, what has been proven, what is accepted and what is still open. Behaviour is in `FEATURES.md`; running and recovery in `OPERATIONS.md` and `RUNBOOK.md`; real-device checks in `QA.md`.

## Where the project stands

Learivo is built and live at https://learivo.pages.dev (Cloudflare Pages). Production Supabase project: `vmtbqoqyplsfmxyjcoiy`. Staging project (used by the two-device sync check): `jnksqmxftjvxueharyhm`. The browser talks to Supabase directly under row-level security. The only server code is one Edge Function for push notifications (`supabase/functions/push`).

Built and in use: question bank, practice and exams, review (revision, mistakes, bookmarks, notes, flashcards, glossary), insights, customisable Home, Study tab with Focus timer, PDF reader with highlight and pen, nine mini games, offline use and sync, backup and restore, three themes (Default, Forest and the all-black Midnight), AI prompt maker and optional own-key AI, push notifications, introduction, privacy and terms pages.

## How things were checked

**Run by the assistant (CI on every pull request, branch protection requires `frontend` and `database`):**

- format, lint, typecheck, 1,208 unit and component tests, build, environment and header check, bundle size
- end-to-end flows in real Chromium, Firefox and WebKit against in-memory data
- accessibility scan (axe, WCAG 2.1 AA) and a Tab-key walk of every signed-in screen (keyboard traps fail in every browser)
- design audit of screens and dialogs in every theme at 360 px, exam PDF check (including Bangla)
- `pnpm pdfdata`: a real production build under the real Content-Security-Policy draws a JPEG 2000 scan
- SQL checks on a clean Postgres: row-level security for every table, schema audit, explicit grants, answer rules, account deletion, push, focus
- after each deploy and every 6 hours: the Live site check; nightly: `sync-check` (two devices on staging) and the database `backup`; a `restore-drill` workflow

**Reported passed by the owner (no logs or screenshots; not run by the assistant):** offline editing and sync on a real phone, deleting a throwaway account, two accounts that cannot see each other's data, a real AI call with their own key, Firefox and Safari, Google sign-in, Gmail sender, change email, Sentry real-event check and alert rule.

**Not verified by anyone:**

- how anything feels on a real phone, including the PDF reader speed (numbers come from a slowed desktop Chromium, not a phone)
- a real stylus, and an iPhone
- Forest wide (landscape) and tablet (3:4 upright) animation, and the nearest-set choice for odd shapes: checked in headless Chromium at 1366x768, 1180x820, 768x1024, 1024x900, 1000x1000, 1280x1000 and a phone, never on a real laptop or tablet; bird and butterfly size and speed on those are untested by eye
- Forest offline download: the save, serve-from-cache and remove steps were run in headless Chromium (a production build with the service worker: a saved picture loaded with the network switched off, an unsaved one did not; the settings screen downloaded 70 files and removed them), never on a real phone; how the browser treats the saved files when storage is very low is untested
- Forest sound (wind, water, birds, crickets, button sounds) and the Forest animation on a real phone: sound was measured by an offline render and run in headless Chromium, never heard; levels and bird size or speed need the owner's ears and eyes
- the owner's own real PDFs
- the AI-decides plan with a real AI (tested with a fake AI only)
- many students on one database; 100,000 questions on a low-end phone
- timed restore from Supabase's own backups (the restore drill from the repo's dump passed, see `RUNBOOK.md`)

**Local measurements** (not the real project): 50,000 questions and 200,000 answers for one student, list and search under 25 ms; dump and restore of 250,000 rows matching exactly. Mobile Lighthouse on the built site at the 2026-11-24 audit: Performance 99, Accessibility 100, Best practices 100, SEO 100.

## Accepted risks and decisions

- Leaked-password protection is off: it needs the Supabase Pro plan (owner chose to stay on free). Sign-up still needs 8 or more characters.
- Supabase advisor items kept on purpose: `delete_my_account()` is callable by signed-in users (it deletes only the caller's own account, `anon` is revoked); a few small unused indexes back foreign-key lookups.
- Required checks are `frontend` and `database` only. `browsers (firefox)` and `browsers (webkit)` run on every pull request but are not required, so a flaky runner cannot block a merge; the assistant reads them before merging.
- Gmail sends the auth emails (Supabase warns it is for personal mail); move to Brevo or Resend if students report missing emails.
- The AI prompts never add tags; problems are reported in a NOTE line.
- Questions are text only. Question types matching, structured and case-study are parked.
- The PDF reader's pen writing is device-only: it is not synced to the account and not exported into the PDF file. The scanned-PDF case (no text) cannot be searched or highlighted and the library says so.
- Licence: all rights reserved (code is public to read, not to reuse).
- Offline edits of tags, collections and subjects are checked against the account before sending; a conflicting rename or merge is not applied and is listed in plain words (only questions have a field-by-field screen).

## Open items

Owner:

- Run the `QA.md` checklist on a real Android phone and an iPhone (games, Focus timer, offline sync, PDF reader and pen with a finger and a stylus).
- Let two or three real students use the app for a week and send feedback through Settings > Send feedback; their top complaints are the next phase.
- Optional: upload `docs/brand/github-social-preview.png` in GitHub > Settings > General > Social preview; set the Google consent-screen logo to `public/brand/brand-logo-240.png`; custom domain (then tell the assistant so canonical link, sitemap and redirect URLs change).
- Test with TalkBack for 15 minutes (Home, one practice question, Settings) and report what is read wrongly.

Engineering, only if wanted:

- CI against a local Supabase (CI uses plain Postgres for the SQL checks today).
- Pen strokes synced across devices, and exported into the PDF.
- A timer started from Practice, and Coach push messages about study time (left out on purpose).

## Midnight theme (2026-12-17)

Added a dark-only, pure-black theme. Checked: unit tests (sky maths, settings, scene with a mocked canvas, gallery Settings), design, accessibility and end-to-end scripts with Midnight included, and screenshots of the live sky in headless Chromium (phone, Animation Off, wide). Not done: no Midnight sound yet; the sky has not been seen on a real phone or OLED screen; colour contrast is checked by the automated tests only.

## Thunderstorm theme (2026-12-17)

Added a dark-only theme from the owner's phone pictures (12 layers, 3 extras). Checked: unit tests (storm rules incl. flash safety, settings, scene with a mocked canvas, sound settings, offline copy, gallery Settings), design audit with the theme, and the live scene in headless Chromium (rain, lit clouds, forked bolt, glass drops, tree and grass moving, phone-width screenshots). Shared the offline download code between Forest and Storm (Forest's tests still pass). Not done or not seen: tablet pictures (tablet screens use the phone set cropped); the sound has never been heard (generated by code, tested only for settings and levels); not tried on a real phone, so frame rate on low-end phones is unmeasured; the `*-lit` pictures line up well with the unlit ones in the screenshots but only by eye.

## Thunderstorm buttons (2026-12-18)

Press rings, sparks, sheen, electric arc, lightning rim glint and a progress-bar streak, code only for now (see docs/DESIGN_SYSTEM.md). Checked: unit tests for the button effects (rings, sparks, arc attribute, Off/other theme/disabled do nothing), typecheck, lint, and a headless Chromium press on a phone-size screen (rings, sparks and sheen seen). The owner's five button pictures (tile, arc, sparks, crown, energy) were added on 2026-12-18 and are in use; real phone feel and frame rate not measured.

## Thunderstorm wide set (2026-12-18)

The owner's 12 wide pictures (1344 x 756) were added in `assets-src/storm/wide/` and cut into `public/themes/storm/wide/`; landscape screens (width over height above 1.15) now use them, phones and tablets still use the phone set (`AVAILABLE` in `scenes/storm/config.ts`). Checked: unit tests, build, bundle, and a headless Chromium view at 1344 x 756 and phone size (rain, clouds, bolt, sea, spray, tree all line up). Limits: the supplied `clouds-near-lit` is almost the same picture as `clouds-far-lit` (not a lit version of the near clouds), so a flash shows slightly different cloud shapes than the rest state; not seen on a real tablet or desktop.

## Thunderstorm tablet set (2026-12-18)

The owner's 12 tablet pictures (864 x 1152) were added in `assets-src/storm/tablet/` and cut into `public/themes/storm/tablet/`; screens with width over height between 0.65 and 1.15 now use them. All three sets (phone, tablet, wide) exist, `AVAILABLE` in `scenes/storm/config.ts` lists them. Checked: unit tests, build, bundle, design audit and a headless Chromium view at 810 x 1080 (rain, clouds, bolt, sea, tree line up). Not seen on a real tablet.

## Thunderstorm responsive pass (2026-12-18)

Made the Thunderstorm scene follow any screen and any device: (1) it picks the phone, tablet or wide set by shape, keeps the set that is showing near a boundary (no reload loop while a window is dragged), and swaps only after the new flat picture has loaded; rotate, fold, split screen, the address bar and `visualViewport` all update it (window resize, `orientationchange` and a `ResizeObserver` on the canvas); (2) the crop focus follows the shape (a very wide window keeps more sea, a folded phone keeps the storm); (3) sizes of rain streaks, glass drops, leaves and bolt follow the screen size; (4) an automatic quality governor: three tiers (full, medium, light), it starts lower on weak hardware or Save-Data and steps down by itself after two slow 2-second windows, never back up (rules in `stormQuality.ts`); (5) button rings grow with the button; (6) a slightly stronger veil on landscape phones, ultra-wide windows and very narrow screens. Checked: unit tests for the tier rules, the governor, stable set switching and focus, and for the rotate swap in `StormScene`; headless Chromium at 390x844, 844x390, 280x653, 810x1080, 1080x810, 1920x1080 and 2560x1080 (right set, canvas sized, no errors); a live rotate switched phone to wide; with the CPU slowed 12 times the governor stepped down to the light tier by itself. Limits: the governor was tested with an emulated slow CPU, not on real slow phones; sizes of text and cards are the app's, unchanged.

## Snow theme (2026-12-20)

Built on the owner's phone pictures (Light 10 layers, Dark 11 layers, 14 extras). Light and Dark, phone picture set only: tablet and wide screens show the phone set cropped (the focus moves down so the cabin and lake stay in view) until their pictures exist; add them under `assets-src/snow/<mode>/<size>/`, run `python3 scripts/snow-layers.py` and add the size to `AVAILABLE` and `SIZES`. See DESIGN_SYSTEM.md (Snow) and `docs/SNOW_ASSETS.md` (prompts and manifest).

Not checked: sound was never heard (made with Web Audio on the device); nothing was tried on a real phone or tablet; the 60-second idle frost was checked by setting its level by hand, not by waiting; the real offline download was tested with a mocked cache only.

## AI platform foundation, Phase 1 (2026-12-21)

Database foundation for plans, entitlements and a closed, policy-checked AI pool (see `docs/AI_PLATFORM.md`). Two migrations, `20261221000000_entitlements_core` and `20261221100000_ai_pool_foundation`; **not applied to the live project**, no Edge Function, no provider call, no app change. Students see no difference.

Checked (plain Postgres 16, run locally and in CI): 114 SQL checks in `ai_foundation_check.sql` (privacy, eligibility policy, plan, grace and override resolution, every refusal reason, idempotency, settle and reap, account deletion), 196 checks in the extended schema audit, and 7 race checks with parallel connections in `ai_concurrency_check.sh` (exact counts under 50 parallel reserves, same-id duplicates, pool contention across 50 students, parallel settles, settle racing reap, concurrency cap, balanced cycles). The grants check also passes on a database without Supabase default privileges.

Two real bugs were found by these tests and fixed before merge: deleting the admin who approved a provider, or any admin with audit entries, would have failed (the audit log is append-only and the registry check needs the approver), so those two columns are plain ids without a foreign key.

Not checked: nothing here has run on the live Supabase project; `ai_reap` has no schedule yet (pg_cron, Phase 2); the race tests prove exact totals on Postgres 16 with local connections, not under production latency; no provider, Edge Function, streaming or Supabase limit was exercised (Phase 2). The pool stays closed and no provider is eligible until the owner records a decision.

## AI pool, Phase 2 (router, Edge Function, client module)

Branch `feat/ai-phase2`. Added `ai-request` Edge Function (not deployed), router SQL, circuit breaker, a live-only reap schedule and `src/modules/ai/pool.ts`. Pool stays closed; students see no difference. Details and limits: `docs/AI_PLATFORM.md`.

Checked: 30 + 4 vitest tests with a fake provider, 25 router SQL checks, 114 foundation checks, 206 schema audit checks, 7 parallel race tests (local Postgres 16). **Not checked:** real provider calls, deployed Edge Function, Supabase Edge limits, job worker (not built yet), the live database.

## AI pool, Phase 2b (job worker and cancellation)

Branch `feat/ai-jobs`. Long tasks run as ordered steps with cancel; details in `docs/AI_PLATFORM.md`. Pool still closed, nothing applied to the live project, no UI change.

Checked locally: 36 job SQL checks, 83 AI vitest tests, 114 foundation, 25 router, 225 schema audit, 7 parallel race tests. **Not checked:** deployed Edge Function, real providers, Supabase Edge limits (no staging project), the live database.

## AI pool, Phase 3 (provider eligibility, pilot, pool switch)

Branch `feat/ai-phase3`. Guarded admin functions; the pool stays closed and nothing is applied to the live project. Details and the pilot steps: `docs/AI_PLATFORM.md`.

Checked locally: 47 admin SQL checks, 114 foundation, 25 router, 36 jobs, 252 schema audit, 7 parallel race tests. **Not checked:** the live database, a real provider, the SQL-editor recipe on the live project, and **Groq's written answer (not received; the owner has not confirmed sending the email)**.

## AI pool, Phase 4 (Question Generator can use Learivo AI)

Branch `feat/ai-phase4`. Student-visible only when the pool is open, which it is not (closed by default, nothing applied to the live project). Details: `docs/AI_PLATFORM.md`.

Checked locally: full unit suite (every module test), 9 new tests for the pool path and the screen. **Not checked:** a real pool answer (no provider, no deployed function), the screen against the live database, phone-sized screenshots of the new choice block.

## AI pool, Phase 5 (plan foundation, nothing locked)

Branch `feat/ai-phase5`. Decision (owner said "do what is best"): **no existing feature is locked and no paid plan is created yet**, because there is no payment path (Phase 6) and no new paid feature to sell. Added `src/core/entitlements.ts` (`useEntitlements`, `can`, `limitOf`) so any future feature can be gated by one line, and a "Your plan" card in Settings that appears only when the server has plans (today it does not, so nothing changes). No prices are shown anywhere.

Checked locally: 6 new unit tests plus the account tests. **Not checked:** the card against a live database with plans. Paid features, prices and the payment provider stay open decisions (trade licence/TIN question).

## Payment gateway layer (paused payments, gateway ready)

Branch `feat/payment-gateway`. Provider-neutral webhook and subscription logic only; no provider, no account, no credential, no price, no checkout. Details: `docs/AI_PLATFORM.md`.

Checked locally: 25 gateway SQL checks, 17 webhook tests (signature, replay, idempotency path, closed-by-default), schema audit 258, typecheck, lint. **Not checked:** the live database, a real provider, the deployed function. A real provider adapter needs its terms, fees and Bangladesh payout verified first.

## Admin center (Phase 7)

Branch `feat/admin-center`. An admin screen in Settings for the owner, admins and support, with the roles enforced by the database. Invisible to everyone else, and to everyone today (the server has no admin tools until the migrations are applied). Details: `docs/AI_PLATFORM.md`.

Checked locally: 60 admin SQL checks, 267 schema audit checks, 10 screen and helper tests, typecheck and lint. **Not checked:** the screen against the live database, phone-size screenshots of the admin page, the first-owner SQL on the live project.

## AI pool, Phase 8 (hardening)

Branch `feat/ai-hardening`. Body-size cap and CORS allow-list on `ai-request`, no-leak tests, a flood guard found by measurement, extra database security audit, runbook. Details: `docs/AI_PLATFORM.md`.

Checked locally: router SQL 31, foundation 115, jobs 36, admin 60, gateway 25, schema audit 316, 7 parallel race tests, 42 Edge tests, typecheck, lint. **Not checked:** a real attack or load against a deployed function, Supabase Edge limits, the live database. Phase 9 (production readiness) still needs the owner's approval of the exact SQL for live.

## AI pool, Phase 9 (applied to the live database)

On 2026-12-22/23, with the owner's approval, all eight AI/admin/payment migrations and the live-only reap schedule were applied to the production Supabase project, in order. Checked live afterwards: every `private` table has forced row level security; `anon` and `authenticated` cannot run the server-only functions (`ai_reserve`, `ai_settle`, `ai_reap`, router, job step and payment functions); no `security definer` function lacks a pinned `search_path`; cron jobs `learivo-ai-reap` (every minute) and `learivo-ai-cleanup` (daily) are active; the pool is closed and no provider is eligible or enabled. A rolled-back smoke test returned `pool_closed` for a reservation (and the same answer for a repeat), no candidates, and `unknown_plan` for a payment event, leaving no data. The Supabase security advisor shows only expected notes (private tables with no policy by design, signed-in callable functions that check the role inside, leaked-password protection off).

**Not done / not checked:** the Edge Functions `ai-request` and `payments-webhook` are not deployed; no real provider call; Edge limits not measured (no staging project); no admin row exists yet (`private.admin_users` is empty, so the Admin screen stays hidden until the owner adds the first owner row, recipe in `docs/AI_PLATFORM.md`); leaked-password protection is a dashboard switch for the owner.

### Phase 9 addendum: `ai-request` deployed (2026-12-23)

The Edge Function `ai-request` was deployed to the production project (JWT verification on, version 1, status ACTIVE). The first owner row was added to `private.admin_users` (role owner). `payments-webhook` is deliberately not deployed (no payment provider chosen). The pool is still closed and no provider has a key, so every call is refused before any provider is contacted.

**Not checked:** a live call to the deployed function (this workspace cannot reach the project over HTTP), CORS from the real site, the Admin screen after sign-in, Edge limits. The function was deployed from the same files the 42 Edge tests cover.
