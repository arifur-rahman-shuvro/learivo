# Status, verification and open items

Last updated 2026-11-30 (games complete, Coming soon tiles removed, Getting started list, toast background fix). This is the one place that says what is done, what has been proven, and what is still open. Behaviour is in `FEATURES.md`; running and recovery in `OPERATIONS.md` and `RUNBOOK.md`.

## Where the project stands

Learivo is built and live at https://learivo.pages.dev (Cloudflare Pages, Supabase project `vmtbqoqyplsfmxyjcoiy`). The browser talks to Supabase directly under row-level security; there is no separate server except one small Edge Function for push notifications (`supabase/functions/push`). (An early plan for a Go service was dropped: nothing in the repository uses it.) CI runs on every push (jobs `frontend` and `database`), the live site is checked every 6 hours, and a weekly database backup runs from GitHub.

Built and in use: the question bank, practice and exams, review (revision, mistakes, bookmarks, notes, flashcards, glossary), insights, Home with customization, offline use and sync, backup and restore, three themes, the AI prompt maker and optional own-key AI, the introduction page, privacy and terms pages, and the brand assets (social preview, app icons, empty-state and error scenes, install screenshots; see `reports/`).

## How things were checked

- **Run by the assistant, every push:** format, lint, typecheck, unit and component tests (1206), build, environment/header check, end-to-end flows in a real browser against in-memory data, accessibility scan (axe, WCAG 2.1 AA) of the landing, sign-in and signed-in screens (including Study with a running timer, Mini games and each Review page) in six theme/mode combinations at 360 px, a design audit of screens and dialogs, the exam PDF check (including Bangla text), SQL checks for row-level security and answer rules, and a coverage floor.
- **Reported passed by the owner, not run by the assistant** (no logs or screenshots supplied): offline editing and sync on a real phone, deleting a throwaway account, two accounts that cannot see each other's data, a real AI call with the owner's key, Firefox and Safari, Supabase Site URL and redirect, password-reset email, change email, Google sign-in, Gmail sender, install and offline use on the phone, exam PDF on the phone, a restore drill with the app's backup file, and the introduction page on a phone.
- **Not verified by anyone:** the AI-decides plan with a real AI (the flow is tested with a fake AI only: plan reading, batching, retry, prompts); a timed restore of the full database from the weekly backup on a computer; many students on one database; 100,000 questions on a low-end phone; two real devices editing offline at the same time; the live site's headers seen from outside GitHub's runner; link previews in WhatsApp or Facebook; the install dialog with screenshots; screen-reader use; a penetration test.
- **Local measurements** (not the real project): 50,000 questions and 200,000 answers for one student, list and search under 25 ms, a dump and restore of 250,000 rows matching exactly. Details in `RUNBOOK.md`.

## Decisions on record

- The AI prompts never add tags: only the tags the student enters are used; problems are reported in a NOTE line.
- Leaked-password protection stays off: it needs the Supabase Pro plan. Sign-up still needs 8 or more characters.
- Branch protection on `main` is deliberately off so the assistant can push after CI is green. If turned on, the check names are `frontend` and `database`.
- Gmail sends the auth emails (Supabase warns it is meant for personal mail); move to Brevo or Resend if students report missing emails.
- No image features: questions are text only.
- Question types matching, structured and case-study are parked.

## Open items

- Owner: test the games, Focus timer and offline sync on a real Android phone, and let two or three real students use the app for a week.

- Owner: GitHub Settings > General > Social preview, upload `docs/brand/github-social-preview.png`; optionally set the Google consent-screen logo to `public/brand/brand-logo-240.png`; check the new empty-state scenes and the install icon on a phone.
- A staging Supabase project (the free plan allows two projects).
- Crash reports: Sentry is wired but off until `VITE_SENTRY_DSN` is set; otherwise an own error log is needed.
- A CI run against a local Supabase (today CI uses plain Postgres for the SQL checks).
- An architecture decision log and a recorded restore drill on the real project.
- Offline edits of tags, collections and subjects are checked against the account before they are sent: a rename or merge that would overwrite a change made elsewhere, or touch something deleted elsewhere, is not applied and is listed in plain words (no field-by-field screen; only questions have that). Colour is checked only for deletion.

## UI re-engineering

PDF reader (Study > PDF reader, 2026-12-01): library, continuous-scroll reader with zoom, search, contents, thumbnails, bookmarks, coloured highlights with notes, flashcards and glossary terms from selected text, light/sepia/night, locked PDFs, resume position, reading time; real pdf.js verified in a real browser with the production security rules, plus unit, component, axe and e2e tests. **Not verified:** touch selection and pinch feel on a real phone; PDFs stay on the phone only (not synced). See `docs/PDF_READER.md`.

Mini games: **nine games are playable** (Brain Gym: Streak run, Weak spot boss, True or false blitz, Fill the gap; Break Room: Tic-tac-toe, Mini table tennis, Mini cricket, Penalty shootout, Mini racing). Mini table tennis (no net; hybrid top-down): 3D ball physics with shadow and height, a rules engine (serve sequence, one bounce per return, win by two, service rotation, a point awarded exactly once), the four-level computer, 2 Players with independent multi-touch, practice with a ball machine, pause, rematch, settings and statistics are unit and component tested and the tests fail when those rules are broken; **not verified:** how the ball height, spin and paddle feel on a real phone, real two-thumb play and the sound on a speaker, which may need tuning in `pingpong/config.ts`) (Mini cricket, rebuilt to the owner's PDF spec: timing windows, shot power and direction, fielder chase and catches, runs from distance, bowled and caught, four modes (Quick Play, 6-Ball, 10-Wicket, Target Chase), three difficulties, pause and the hidden-tab pause, once-only score report and best score per mode are unit and component tested, and the tests fail when those rules are broken; a balance sweep of 3,600 simulated innings set the chase targets; **not verified:** how the timing feels on a real phone, which may need the windows tuned in `cricket/rules.ts`) (Penalty: every rule and the match flow, including early finish, sudden death and the draw cap, is unit tested, and the test fails when a rule is broken; **not verified:** how the shot animation looks and feels on a real phone). Tic-tac-toe: (the hard bot is proven never to lose by playing every possible human game in a test; **not verified** on a real phone). Mini racing (engine, traffic rows that always leave an open lane, nitro, three lives) and the four Brain Gym games (built from the student's own questions; rounds are not counted as study) are unit and component tested and the tests fail when their rules are broken; **not verified:** how any game feels on a real phone. There are no Coming soon tiles. Build guide for developers and AI: `docs/GAMES.md`.

Built and checked here (unit and component tests at the time 791; now more than 1,100, e2e, accessibility and design audits on 12 screens in 6 theme/mode combinations, screenshots before and after). **Not verified:** how it feels on a real phone. No database change.

## Focus Timer and Study dashboard (merged, live)

- **Built and checked here:** timer engine and recovery, session saving, statistics, Study tab, settings, AMOLED theme; unit and component tests, SQL checks (own rows only, no duplicates, no edits; the check fails when row security is loosened), end-to-end, accessibility and design audits. The engine tests fail when the pause arithmetic is broken.
- **Live:** merged to `main`, and migration `20261126000000_focus_timer.sql` is applied to the live project (confirmed in the Supabase migration list on 2026-11-30).
- **Not verified:** the timer on a real phone (screen off, Wake Lock, background notification). Only the owner can check this.
- **Full screen (flip clock):** unit tests (the flip only happens on the digit that changed; the test fails if the flip is removed) and screenshots of the real stylesheet in portrait and landscape. **Not verified:** how the flip looks and feels on a real phone.
- **Not built (optional ideas left out on purpose):** a timer started from Practice, and Coach push messages about study time.

## UI re-engineering (merged, see `docs/UI_REDESIGN.md`)

- **Done and checked here (P1 to P3):** five-tab navigation, shared page header and tile components, Home redesign, Mini games hub, Review hub with a page per tool, Flashcards rebuild with a study mode. Unit and component tests, end-to-end (including the phone Back button), accessibility and design audits in six themes. The study-mode test fails if the rating keys stop working.
- **Not verified:** how it feels on a real phone.
- P4 and P5 are done (see `docs/UI_REDESIGN.md`).

## PR C: onboarding and accessibility (2026-12-03)

- **Scanned PDFs:** when the first pages of a PDF hold almost no text, the library keeps the book but says plainly that search and highlighting will not work, and does not open it automatically.
- **Keyboard:** the accessibility run now presses Tab through every signed-in screen (including each game) and fails on a keyboard trap in every browser, and in Chromium also on a screen with fewer than three reachable controls or a control with no visible focus (Firefox and Safari choose for themselves which controls Tab visits). Games already had keyboard controls (arrow keys, A/D, Space, buttons); this checks they stay reachable.
- **Two devices:** `scripts/sync-check.mjs` and `.github/workflows/sync-check.yml` sign in with a fixed staging-only test account (staging asks for email confirmation, so one cannot be made per run), save a question on device A, check device B sees it, edit on B, delete on A, check a signed-out device cannot read it, then clean up. It runs nightly and on demand, not on pull requests (it needs a live project). Not yet run: the first run on GitHub is the real test; if staging asks for email confirmation the run says so.
- Already in place and unchanged: 12 sample questions, the Getting started list, empty states with a next action.

## Owner actions, 2026-12-03

- Sentry: the owner reports the real-event check and the alert rule are done (reported by the owner, not checked by the assistant).
- Making `browsers (firefox)` and `browsers (webkit)` required checks: decided against for now, because a flaky runner would block merges. They still run on every pull request and the assistant reads them before merging.
- Still open: a real iPhone run of the `docs/QA.md` checklist and a few real-user tests.

## PDF mark-up (2026-12-03)

- Dedicated **Highlight** mode with six colours, **Pen** (five colours, three thicknesses), **Eraser** and **Undo** in the PDF reader; writing is saved with the book on the device.
- Checked: unit tests, and a real Chromium run that selects text in Highlight mode, writes with the mouse, reloads (writing and highlights kept) and erases. A real stylus was not tested: whether a stylus writes while a finger scrolls (Finger writes off) depends on the phone and browser, so please try it. Pressure and palm rejection are not handled yet. Writing is not exported into the PDF file.

## PDF reader speed and scans (2026-12-03)

- Scanned PDFs with JPEG 2000 or JBIG2 pictures came out as blank pages (pdf.js had no wasm decoders). Fixed: the decoders, character maps and fonts are now served from the site, `'wasm-unsafe-eval'` was added to the script policy, and `pnpm pdfdata` (in CI) checks a JPEG 2000 scan draws under the real headers.
- Drawing is queued, pauses in a fast scroll, pinch no longer re-lays-out on every finger movement, and redraws no longer flash blank. Numbers and limits: `docs/PDF_READER.md`, "Speed".
- Not checked: a real phone. The numbers come from a slowed desktop Chromium.
