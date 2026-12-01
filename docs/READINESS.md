# Production readiness matrix

Written 2026-12-01 against the "Accessibility and Production Readiness Upgrade" brief. One status per requirement, and only **VERIFIED** where this repository holds evidence that was actually run. Nothing here is a claim about a real phone unless it says so.

Statuses: **VERIFIED** (run, with evidence) · **AUTOMATED TEST PASSED** (a test covers it, no human or device check) · **IMPLEMENTED, NOT VERIFIED** · **MANUAL TEST REQUIRED** · **EXTERNAL CONFIGURATION REQUIRED** · **NOT IMPLEMENTED** · **BLOCKED**.

## Phase 1: what already existed (audit)

Checked in the repository, not assumed: strict TypeScript, ESLint, Prettier, circular-dependency check, dependency audit (high), 1,160 unit and component tests with a coverage floor, a real-browser end-to-end run, an axe scan with contrast and tap-size checks, a design audit, SQL checks for every user-owned table, weekly database backup, a live-site check every 6 hours and after each deploy, Sentry wiring that is off until a DSN is set, and an offline-first sync with a conflict screen for questions. Baselines taken on 2026-12-01: first-visit download 121.6 KB script and 11.0 KB style (gzip); PDF reader engine about 134 KB gzip, loaded only when a PDF is opened.

## Accessibility (WCAG 2.2 AA)

| Requirement                                                        | Status                        | Evidence / gap                                                                                                                                                                                                    |
| ------------------------------------------------------------------ | ----------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| No critical or serious automated violations, all main screens      | **AUTOMATED TEST PASSED**     | `pnpm a11y`: sign-in, landing, 25+ signed-in screens and dialogs (games, Study, Focus timer, PDF library, Review pages) in 8 theme/mode/width combinations; axe tags wcag2a, 2aa, 21a, 21aa, 22aa, best-practice. |
| PDF reader screens                                                 | **AUTOMATED TEST PASSED**     | `pnpm e2e` runs axe on the real reader (light, night, contents panel, selection toolbar).                                                                                                                         |
| All themes (Default, Forest, Space, AMOLED, light, dark)           | **AUTOMATED TEST PASSED**     | Contrast checked in a real browser for each combination.                                                                                                                                                          |
| 320 px and 400% zoom reflow                                        | **AUTOMATED TEST PASSED**     | Two 320 px runs, no horizontal scroll, no small tap targets. A real fix came out of it (landing exam grid). Real browser zoom on a phone: **MANUAL TEST REQUIRED**.                                               |
| Reduced motion                                                     | **AUTOMATED TEST PASSED**     | A 320 px run asks for reduced motion and fails if anything keeps animating.                                                                                                                                       |
| Touch targets                                                      | **AUTOMATED TEST PASSED**     | Checked at 40 px minimum (WCAG 2.2 requires 24 px; the app aims for 44).                                                                                                                                          |
| Keyboard: dialog focus stays inside, Escape closes, focus returns  | **AUTOMATED TEST PASSED**     | `pnpm e2e` (search dialog). Other dialogs share the same component. A full tab-order walk of every screen: **MANUAL TEST REQUIRED**.                                                                              |
| Keyboard in the PDF reader                                         | **AUTOMATED TEST PASSED**     | Arrow keys and Page Up/Down scroll, + − 0 zoom, / search, Home/End. Unit and e2e tests.                                                                                                                           |
| Screen-reader announcements (page, search progress, timer, toasts) | **IMPLEMENTED, NOT VERIFIED** | Live regions exist and the reader announces the page only after scrolling settles (tested). Real TalkBack, NVDA and VoiceOver runs: **MANUAL TEST REQUIRED**; none were done.                                     |
| PDF content accessibility                                          | **NOT CLAIMED**               | The reader shows the PDF's text layer; a PDF with no text structure (a scan) stays inaccessible. Say so to users.                                                                                                 |
| Games                                                              | **IMPLEMENTED, NOT VERIFIED** | Instructions, pause, sound-independent feedback exist; several games need touch or timing and have no full keyboard mode. This is a limitation, not a pass.                                                       |
| WCAG 2.2 AA compliance overall                                     | **NOT CLAIMED**               | Automated tools find only part of WCAG. No manual audit was done.                                                                                                                                                 |

## Reliability

| Requirement                                            | Status                              | Evidence / gap                                                                                                                                                                                          |
| ------------------------------------------------------ | ----------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Sentry active in production                            | **EXTERNAL CONFIGURATION REQUIRED** | Code, error boundary, privacy filter exist; no DSN is set. Owner: create a Sentry project, set `VITE_SENTRY_DSN` in Cloudflare Pages. Source-map upload also needs a Sentry token (secret): not set up. |
| Error boundaries, loading, empty and error states      | **AUTOMATED TEST PASSED**           | Component tests; the PDF screens have them too.                                                                                                                                                         |
| Offline create/edit/practice, interrupted sync         | **AUTOMATED TEST PASSED**           | Unit tests and the e2e offline step. Real phone: owner reported passed earlier, no evidence supplied.                                                                                                   |
| Silent last-write-wins for tags, collections, subjects | **NOT IMPLEMENTED**                 | Known gap in `docs/STATUS.md`. Only questions have the clash screen.                                                                                                                                    |
| Storage quota exhaustion                               | **IMPLEMENTED, NOT VERIFIED**       | PDF import reports a failed save; the other stores do not have a dedicated test.                                                                                                                        |

## Security and data

| Requirement                                 | Status                              | Evidence / gap                                                                                        |
| ------------------------------------------- | ----------------------------------- | ----------------------------------------------------------------------------------------------------- |
| RLS on every user table, two-user isolation | **AUTOMATED TEST PASSED**           | `supabase/tests/rls_*_check.sql`, run in CI against Postgres. Not run against a local Supabase stack. |
| Account deletion leaves no orphan data      | **AUTOMATED TEST PASSED**           | `delete_account_check.sql`.                                                                           |
| No secrets in the build, CSP, HSTS          | **VERIFIED**                        | `pnpm envcheck` in CI; a planted key was caught.                                                      |
| Dependency vulnerabilities                  | **AUTOMATED TEST PASSED**           | `pnpm audit --audit-level=high` in CI.                                                                |
| Rate limiting, abuse protection             | **EXTERNAL CONFIGURATION REQUIRED** | Supabase Auth rate limits are set in the dashboard; not reviewed here.                                |

## Backup and recovery

| Requirement                          | Status                        | Evidence / gap                                                                                                                                                                                                                                                                                                                                                                                                              |
| ------------------------------------ | ----------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Automated backups                    | **VERIFIED**                  | `backup.yml` has successful runs (see `docs/OPERATIONS.md`).                                                                                                                                                                                                                                                                                                                                                                |
| Restore drill on a separate database | **VERIFIED 2026-12-01**       | Real weekly backup restored into the staging project by `restore-drill.yml`: migrations applied, data restored, 22 tables with security on, security check passed (each student sees only own rows, anonymous sees none). Found and fixed a real gap (explicit grants, migration `20261201000000`). Sessions are not restored: students sign in again. Time taken is in the run log, about 2 minutes for the restore steps. |
| RPO / RTO                            | **IMPLEMENTED, NOT VERIFIED** | Stated in `docs/OPERATIONS.md` section 1 (added 2026-12-01): RPO up to 7 days from the weekly dump, shorter only for students who keep their own backup file; Supabase's own backups depend on the plan and were not checked. RTO is unmeasured until a drill is done.                                                                                                                                                      |
| PDFs and other device-only data      | **VERIFIED (documented)**     | PDFs live only in the phone's browser storage; not in database backups or the app's backup file. Stated in the app and in `docs/PDF_READER.md`.                                                                                                                                                                                                                                                                             |

## Performance

| Requirement                             | Status                    | Evidence / gap                                                    |
| --------------------------------------- | ------------------------- | ----------------------------------------------------------------- |
| First-visit size budget                 | **AUTOMATED TEST PASSED** | `pnpm bundle` in CI (script 135 KB gzip, style 16 KB).            |
| Route-level code splitting              | **VERIFIED**              | Screens, games and the PDF engine are lazy chunks (build output). |
| LCP, INP, CLS on real devices           | **MANUAL TEST REQUIRED**  | Not measured. Lighthouse CI is **NOT IMPLEMENTED**.               |
| Low-end Android profiling, load testing | **BLOCKED**               | Needs a physical device and an isolated Supabase project.         |

## Device QA

Everything here is **MANUAL TEST REQUIRED**. Simulated Chromium (desktop, 320 and 360 px) is all that was run. No Android, iPhone, Firefox, Safari or Samsung Internet test was done by the assistant; BrowserStack was not available.

## CI/CD and release

| Requirement                                                                      | Status                        | Evidence / gap                                                                  |
| -------------------------------------------------------------------------------- | ----------------------------- | ------------------------------------------------------------------------------- |
| Format, lint, types, tests, e2e, a11y, build, header check, bundle budget, audit | **VERIFIED**                  | `.github/workflows/ci.yml`.                                                     |
| Post-deploy smoke test                                                           | **VERIFIED**                  | `live-check.yml`.                                                               |
| Rollback                                                                         | **IMPLEMENTED, NOT VERIFIED** | Cloudflare Pages rollback documented in `docs/OPERATIONS.md`; never exercised.  |
| Staging environment, Lighthouse CI                                               | **NOT IMPLEMENTED**           | Needs a second Supabase project and a Cloudflare preview setup: owner decision. |

## What needs the owner

1. Sentry: create a project, give the DSN (a DSN is not secret) to set as `VITE_SENTRY_DSN`; for source maps, a Sentry auth token stored only as a GitHub secret.
2. (Done) Staging project and restore drill.
3. Real-phone and screen-reader checks (TalkBack at minimum): `docs/OPERATIONS.md` has the steps; send results.
