# Repository audit (Phase 0)

Audit date: 2026-12-04. Source: the repo at `main` (commit after PR #46), the live production Supabase project (read-only: table list and edge function list), and the files below. Nothing in the repo or in production was changed. Statements here come from reading the code, not from the older docs.

## 1. What the web app is

| Item         | Finding                                                                                                                                                           |
| ------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Frontend     | React 19, TypeScript, Vite 8, Tailwind 4. One single-page app, hash routes (`#/home`, `#/practice` ...).                                                          |
| Backend      | Supabase only: Auth, Postgres with row-level security (RLS), one Edge Function (`push`). **No custom API server.** The browser talks to Supabase directly.        |
| Hosting      | Cloudflare Pages (https://learivo.pages.dev), service worker for offline.                                                                                         |
| Size         | About 47,000 lines of non-test TypeScript, about 15,000 lines of tests, 1,208 unit and component tests, plus Playwright, accessibility, PDF and SQL checks in CI. |
| Dependencies | `@supabase/supabase-js`, `pdfjs-dist`, `papaparse`, `zod`, `@sentry/browser`. Very few. Everything else (charts, games, scheduler, timer) is hand-written.        |
| State        | No state library. Small hand-rolled store (`src/core/store.ts`), React context, and repository classes.                                                           |
| Account      | Email + password and Google OAuth through Supabase Auth, email confirmation, password reset, change email, delete account (RPC `delete_my_account`).              |

### Code by area (non-test lines)

| Area                    |       Lines | Notes                                                                     |
| ----------------------- | ----------: | ------------------------------------------------------------------------- |
| `modules/games`         |       8,108 | Nine games, canvas and DOM, own engines                                   |
| `modules/question-bank` |       8,094 | Questions, import/export, AI prompt builder, exam paper, duplicates       |
| `modules/workspace`     |       5,374 | Home, Review, flashcards, glossary, notes, Progress, scheduler, readiness |
| `modules/practice`      |       4,075 | Practice and exam player, grading, results                                |
| `modules/pdf`           |       3,487 | PDF reader (pdf.js), highlight, pen, library                              |
| `platform` (offline)    |       2,661 | Offline pack, edit queue, merge, retry                                    |
| `modules/focus`         |       2,649 | Focus timer                                                               |
| `account`               |       2,479 | Account dialogs, backup                                                   |
| `ui-kit`                |       2,506 | Design system, four themes                                                |
| `modules/ai`            |       1,027 | Own-key AI (four providers)                                               |
| rest                    | about 6,500 | auth, core, shell, help, landing, notifications, profile                  |

## 2. Architecture patterns worth keeping

1. **Feature modules with `data / domain / ui`.** Each module has a repository interface (`repo.ts`) with two implementations: in-memory (tests, signed-out demo) and Supabase. This is exactly the shape a Flutter port needs, so the interfaces can be copied almost one-to-one.
2. **Pure domain code.** The logic that matters is pure functions with tests: grading and marking, the FSRS-4.5 scheduler (`workspace/domain/scheduler.ts`), readiness and exam target, insights, week plan, achievements, import/export parsing, duplicates and similarity, the AI prompt builder, and the focus timer engine. These must be ported to Dart **with the same test cases** so Web and Android grade and schedule identically.
3. **Timer engine holds no clock.** `focus/domain/engine.ts` works only from timestamps (started, paused, accumulated), so it survives backgrounding. Good model for Android.
4. **Data is validated at the edge.** `zod` schemas on import and DB `check` constraints on every table.

## 3. Offline implementation (what exists today)

Files: `src/platform/offline/*` (3,674 lines with tests), `public/sw.js`, `vite.config.ts` (asset manifest).

- **Storage:** a small key-value store on IndexedDB (`learivo-offline`, one table `kv`). Not a relational local database.
- **Offline pack (`pack.ts`):** a downloaded copy of the whole question bank (questions, subjects tree, tags, collections, versions) kept on the device. Reads come from the pack when offline.
- **Question edit queue (`edits.ts`):** create, update, bulk and "organize" (subjects, tags, collections) operations are applied locally at once and replayed in order. Updates carry `baseVersion` and the original `base` so a **three-way merge** (`merge.ts`) can detect conflicts; clashes are shown to the student field by field. Deletions that clash are reported, not silently applied.
- **Practice sessions (`syncedAttempts.ts`):** a finished session is saved locally with a `localId`; when sent, the database id is stored as `remoteId` **before** the items are written, so a retry never duplicates a session. A local-to-remote id alias map is kept.
- **Notes, bookmarks, revision cards, flashcards, glossary, Home settings (`workspace.ts`):** queued as `WsOp`. Here the rule is **last change wins**, no merge.
- **Retry (`retry.ts`):** exponential back-off 2 s, 4 s, 8 s ... capped at 5 minutes, kicked when the network returns or the app opens.
- **Offline UI state:** a count of waiting changes, a list of what is waiting, a list of problems.

- **Focus timer (`focus/domain/controller.ts`):** the running timer is kept in `localStorage` (survives refresh and closed tab; asks what to do if the app was gone more than 2 minutes) and finished sessions go through their own retry queue. Because the session id is made on the device, a retry cannot create a duplicate.

Gaps (as of this audit): PDF files are stored on the device only (IndexedDB), not in the account; the pen strokes are device-only.

## 4. Backend contract the Android app must honour

- Tables used by the web client (from `.from(...)` calls): `questions`, `question_tags`, `question_versions`, `tags`, `taxonomy_nodes`, `collections`, `collection_questions`, `attempts`, `attempt_items`, `exams`, `bookmarks`, `notes`, `review_cards`, `flashcards`, `glossary_terms`, `focus_sessions`, `focus_settings`, `user_preferences`, `profiles`, `push_subscriptions`, `push_settings`, `push_log`.
- RPCs: `delete_my_account`, `question_history`, `question_skipped`.
- Edge Function `push` (routes `key`, `tick`, `test`, `act`). It has `verify_jwt: false` and does its own checks; `tick` is called by a schedule.
- Every row is scoped by `user_id` with composite foreign keys `(id, user_id)`; RLS lets a user see only their own rows. Exact mapping is in `DATABASE_MAPPING.md`.

## 5. AI implementation

- **Own-key model.** The student pastes their own key for Gemini, OpenAI, OpenRouter or Anthropic (`modules/ai/providers.ts`). The key is kept in the browser's `localStorage` (`keys.ts`), and the browser calls the provider directly.
- There is **no Learivo-owned AI backend and no Learivo AI secret.** That already satisfies "no AI provider secrets in the app". A copy-paste "prompt maker" (`promptBuilder.ts`, 504 lines) works without any key.
- Usage is counted locally (`usage.ts`).

## 6. Games

Nine games registered in `games/registry.tsx`: Streak, Boss, Blitz, Gap (these four are quiz-based "brain" games that use the student's own questions), Tic Tac Toe, Ping Pong (with AI opponent), Cricket, Penalty shootout, Racing. About 8,100 lines, engines are separate from rendering (`engine.ts`, `render.ts`, `rules.ts`), best scores in `localStorage`. Details in `FEATURE_INVENTORY.md`.

## 7. Differences between the old docs and the code (found during audit)

1. **Theme storage.** The web app keeps theme (including AMOLED) on the device (`localStorage`, `ThemeProvider.tsx`). The database column `user_preferences.theme` only allows `default`, `forest`, `space` and is **not used by the web client**. AMOLED does not exist in the database. For Android, theme can stay device-local, or the check constraint needs a migration (not recommended; see roadmap).
2. **Reminders on web are Web Push (VAPID).** The `push` function sends Web Push to browser endpoints. A native Android app cannot receive those; see `ARCHITECTURE_PROPOSAL.md` section 7.
3. **Question types.** DB allows `sba`, `single_choice`, `multi_select`, `true_false`, `fill_blank`. The web UI's question types and marking (including partial credit via `attempt_items.credit`) must be verified type by type during Phase 2 before porting.

## 8. Not audited yet (honest limits)

- Row-level security policies were taken from the SQL test suite and migrations list, not re-read policy by policy; `DATABASE_MAPPING.md` lists what to confirm against the live database before Phase 1.
- Edge Function `push` source was read at the header level only.
- No Flutter code exists yet and no Android tooling was run (see `RISK_REGISTER.md` R1).
