# Learivo

Learivo is a private, cloud-synced question bank and exam app. Each student owns a private bank of questions, practises from it, sits timed exams built from it, and sees what to revise next. It works offline and installs on a phone.

Live: https://learivo.pages.dev

## What it does

Write or import questions (including with an AI prompt maker), practise and sit exams, revise with spaced repetition, keep notes, flashcards and a glossary, and see insights on weak areas. Optional push notifications from a "Coach" (streak, revision, exam countdown; funny, warm or firm). A Study tab with a Focus Timer (Pomodoro, stopwatch, countdown) and study-time statistics. Backup and restore, four themes (including pure-black AMOLED), and an introduction page for new visitors. The full list is in `docs/FEATURES.md`.

## Stack

- Frontend: React 19, TypeScript, Vite, Tailwind CSS v4 on design tokens, installable PWA
- Database and sign-in: Postgres and Auth on Supabase, with row-level security on every table. The browser talks to Supabase directly. The only server code is one small Edge Function, `supabase/functions/push`, that sends push notifications (see `docs/PUSH.md`)
- Hosting: Cloudflare Pages. CI, live site check, nightly sync check, daily database backup and restore drill: GitHub Actions

## Run it

```bash
pnpm install
pnpm dev            # the app (Supabase address and publishable key go in .env.local, see below)
pnpm test           # unit and component tests
pnpm typecheck && pnpm lint && pnpm build
```

Checks that use a real browser: `pnpm e2e` (end-to-end flows), `pnpm a11y` (axe scan), `pnpm design` (screens and dialogs in every theme at 360 px), `pnpm paper` (exam PDF, including Bangla), `pnpm pdfdata` (production build draws a scanned PDF under the real security policy), `pnpm pdfperf` (PDF reader speed, slowed Chromium). `scripts/sync-check.mjs` runs nightly against staging. `pnpm envcheck` checks the built site's headers and that no secret is in it; `pnpm coverage` enforces the coverage floor.

Environment: `VITE_SUPABASE_URL` and `VITE_SUPABASE_PUBLISHABLE_KEY` (public values), optional `VITE_SENTRY_DSN`. No secret belongs in the repository.

Brand images are built from code, not edited by hand: `node scripts/brand.mjs` (social preview, app icons, logo files) and `node scripts/pwa-shots.mjs` (install screenshots from the real app).

## Docs

| File                    | What it covers                                                                                          |
| ----------------------- | ------------------------------------------------------------------------------------------------------- |
| `docs/STATUS.md`        | What is built, what has been proven, accepted risks, what is open                                       |
| `docs/FEATURES.md`      | How each part works and the rules behind it                                                             |
| `docs/STRUCTURE.md`     | Where files live and what to edit for a given change                                                    |
| `docs/GAMES.md`         | Mini games: the two groups, the idea list and how to build a game (for developers and AI)               |
| `docs/DESIGN_SYSTEM.md` | Themes, tokens, slots, brand and accessibility rules                                                    |
| `docs/OPERATIONS.md`    | Backup and restore, sign-in setup, offline behaviour, security, release and rollback                    |
| `docs/RUNBOOK.md`       | Backup job secrets, restore steps, drill and load-test results                                          |
| `docs/QA.md`            | Device and browser checks: what CI covers and the real-phone checklist                                  |
| `docs/MIGRATIONS.md`    | Every database migration and how to undo it                                                             |
| `docs/PDF_READER.md`    | PDF reader: data files, security policy, highlight and pen, speed numbers, known limits                 |
| `docs/android/`         | Android app (Flutter): audit, features, database, architecture, roadmap, risks, PDF spike, progress log |
| `docs/PUSH.md`          | Push notifications: how they work, set-up and checks                                                    |

## Licence

All rights reserved. The code is public so it can be read and checked, not copied or reused. See `LICENSE`. Contact: learivo.official@gmail.com.
