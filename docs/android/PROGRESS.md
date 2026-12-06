# Android progress log

Branch `android/phase1-foundation`. All checks run in GitHub Actions (`mobile.yml`); nothing has been tested on a real phone by me except what the owner reports.

## Phase 1 status (2026-12-04)

| Step                         | Status                    | Evidence                                                                                                                                                 |
| ---------------------------- | ------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1.0 Toolchain proof          | Done                      | CI builds a debug APK and publishes it to the `android-latest` pre-release; owner installed it                                                           |
| 1.1 Package verification     | Done                      | Decision log below; real CI resolution and build                                                                                                         |
| 1.2 Structure, themes, shell | Done (basic)              | Four themes, light/dark/system, bottom navigation, widget test. Golden screenshots not yet added                                                         |
| 1.3 Auth                     | Partly                    | Email sign-in, sign-up, reset, auth gate, deep link, staging config, tests with a fake. **Not yet:** Google sign-in, real staging login test             |
| 1.4 Drift schema             | Done (core columns)       | 18 tables, per-user file, outbox, tests                                                                                                                  |
| 1.5 Errors and Sentry        | Done                      | Redaction, friendly errors, Sentry only when a DSN is given                                                                                              |
| 1.6 PDF spike                | Conditional go            | `PDF_SPIKE.md`                                                                                                                                           |
| 1.7 Shared fixtures          | Done for grading and FSRS | `scripts/android-fixtures.mjs`, JSON in `mobile/test/fixtures`, CI fails if they drift from the web code. **Not yet:** import parsing and merge fixtures |

CI at last run: `flutter analyze` clean, 36 tests passing, debug APK built.

## Decision log

| Topic            | Decision                               | Reason                                                                                                                                                                                  |
| ---------------- | -------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| State            | `flutter_riverpod` 3.5                 | Testable overrides; used for auth, theme                                                                                                                                                |
| Routing          | `go_router` 18                         | Shell routes with a bottom bar                                                                                                                                                          |
| Local DB         | `drift` 2.35 + `drift_flutter`         | Typed SQL, one file per user                                                                                                                                                            |
| Backend          | `supabase_flutter` 2.18 (v2)           | Stable and known. v3 (typed API, `publishableKey`, `order()` default flipped) is out as of Nov 2026 and should be reviewed before adoption; v2 keeps fixes for 6 months after v3 stable |
| Crash reports    | `sentry_flutter` 10.7, off without DSN | Same tool as web                                                                                                                                                                        |
| PDF              | `pdfrx` 3.2 (conditional)              | See `PDF_SPIKE.md`                                                                                                                                                                      |
| Test signing key | Fixed key in repo, test builds only    | So test APKs update in place. Release key goes to GitHub Secrets                                                                                                                        |
| App id           | `app.learivo` (placeholder)            | Owner may change before any store release                                                                                                                                               |

## Own ideas added to the roadmap (candidates, each needs a real benefit)

1. **In-app update check**: tell the user a newer test build exists and open the download link (until a store release).
2. **Sync status chip** on every screen (all saved / N waiting / offline), driven by the outbox count.
3. **Exam crash-safety**: write every answer to the local database at once, so a killed app resumes the exam at the same question with the timer correct.
4. **Quick capture**: add a question from the share sheet or a notification action in two taps.
5. **Daily widget and notification** showing due cards and streak.
6. **Low-end mode**: fewer animations and smaller lists by default on phones with little memory.
7. **Bangla-first checks**: golden tests with Bangla stems, and a bundled Bangla font for the exam paper PDF.

## Phase 2 status (started 2026-12-04)

| Part                                                                       | Status                                         | Evidence                                                                                                                                |
| -------------------------------------------------------------------------- | ---------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| Question data layer (list, search, filters, create, edit, archive, delete) | Done                                           | Repository tests                                                                                                                        |
| Question validation                                                        | Done                                           | 28 web fixtures                                                                                                                         |
| Study screen and question editor                                           | Done (basic)                                   | Widget test. No tags, subjects, collections, import yet                                                                                 |
| Sync engine for questions                                                  | Done, **only against a fake server**           | 11 engine tests: idempotent create, merge, conflict held, offline retry, collapse of queued edits, pull. Real staging not yet exercised |
| Conflict resolution screen                                                 | Done (screen reachable from Study; engine and screen tests, fake server only) |                                                                                                                                         |
| Notes and Home dashboard                                                   | Done, **only against a fake server**           | Notes (free + per question, one per question), daily goal 1..500, streak (10 streak cases from web code), due cards, resume. Notes/goal sync last-change-wins |
| Timed exam mode                                                            | Done, **only against a fake server**           | Exam setup (name, 10/30/60/120 min or no limit, marks, negative marking), countdown with auto-submit, question palette, confidence, mistake reasons (sync last-change-wins). Saved exam definitions (web `exams` table) not yet |
| Subjects, tags, collections                                                | Done, **only against a fake server**           | Subject tree (4 levels, unique among siblings), tags (1..40), collections (1..80), per-question Organise sheet, Study filter, sync last-change-wins (parents before children, links after questions). Not yet: merge tags/collections, subject colours, bulk actions, tags inside question editor/merge |
| Import and export                                                         | Done (paste/copy only), **fixtures from web**  | JSON and CSV (same parser rules as the web, 30 import cases + byte-exact export compared with web code), md5 content hash for copy detection, preview with problems per row, skip copies, subjects/tags created on import. Not yet: pick a file, share a file, near-copy detection, institution/exam fields (not stored), question-level null difficulty (stored as 3) |
| Progress tab                                                              | Done, **hishab web-er sathe milano**           | Readiness (with range, quiet under 20 answers), overview, streak, 14-day activity, 30-day accuracy, by subject, weak chapters, reasons, confidence, exams, time per question, due-card forecast. Insights/readiness numbers compared with web code on 4 dates. Finished web sessions are pulled (newest 200). Sessions now freeze the subject path (before: empty). Not yet: achievements, week plan, exam target, charts beyond bars |
| Flashcards and Glossary | Done, tested with a fake server and web fixtures | Own flashcards (add, edit, delete, search, All/Due, study with Again/Hard/Good/Easy and next-interval labels, same scheduler as questions) and glossary (add, edit, delete, search, unique name). Text and schedule sync separately, so studying never overwrites an edit from another device. Rules compared with web code. Opened from the Review tab. Not yet: glossary underline in question text (logic ready); a duplicate term name made on two devices shows as a failed change |
| Achievements, exam target, week plan | Done, tested with a fake server and web fixtures | 11 achievements (progress bars, earned state) from finished sessions, opened from Home. Exam target (name, date, subjects it covers) set on Home, synced like the web, countdown, share of questions practised, daily pace, and the next days as a plan (study, revision-only, exam day). All rules compared with web code (achievements, longest streak, date maths, pace, week plan). Not yet: achievement toasts, Home layout customisation |
| Glossary underline | Done, widget-tested (fake data) | Your glossary terms are underlined in explanations (practice, results, review); tap shows the meaning. Whole words, ignoring case, longest term first, same rule as web. Question text itself is not underlined (web does not either) |
| Import from a file, share the export | Done, widget-tested with a fake file gateway | Choose a .json, .csv or .txt file (up to 10 MB) to import, and share the export as learivo-questions.json or .csv through the Android share sheet. Copy and paste still work. New packages: file_picker, share_plus. The real file chooser and share sheet are not exercised by tests (only on the phone) |
| Saved exams | Done, tested with a fake server and web fixtures (rule check) | Make, edit, delete and start saved exams (title, instructions, time, marking, shuffle, rules like "20 from Anatomy, 10 from Physiology" with a live warning when the bank is short). Syncs with the web `exams` table; sessions started from one carry its id. Local database is now version 3 (upgrade tested). Not yet: printable exam paper |
| Practice targeting | Done, tested with a fake server and web fixtures (random draw, filters, smart mix match the web code) | Practice can pick a subject (with its chapters), tag, collection and a filter (not tried, missed, missed by reason, sure but wrong, right but unsure, skipped, bookmarked), shows how many questions are available, leans towards your exam subjects when a future exam date is set, and has a Smart mix (due reviews, weak spots, new questions). Not yet checked on a real phone or real server data |
| Practise a weak chapter | Built; the chapter lookup is tested, the button itself is not widget-tested and not checked on a phone | On Progress, each chapter under 70% has a Practise button: 10 questions from that chapter that you missed before, or the whole chapter if none are left |
| Printable exam paper | Done, page is compared character for character with the page the web code makes; sharing not tried on a phone | Each saved exam has a print icon. It shares an HTML page (cover, instructions, marking, questions in sections by type, answer key and explanations). Open it in Chrome on the phone, choose Print, then Save as PDF. Not yet: a PDF made inside the app, picking different questions or turning the key off |
| PDF books (library and reader) | Library tested (add, validate, rename, remove, last page, database upgrade to version 4). Reader built with pdfrx but NOT tested: it cannot run in the test runner, and not tried on a phone | Study has a Books button. Add a PDF from the phone (up to 100 MB, kept on the phone only, like the web), list, rename, remove. Reader: scroll, zoom, select text, search with next and previous, remembers the page. Not yet: highlights, pen, bookmarks, reading themes, reading time, Bangla check |

CI at last run: analyze has no errors (7 old infos), all tests pass, debug APK built.

## Next

Phase 2 is nearly complete; Phase 3 has started (flashcards, glossary, achievements, exam target and week plan are done). Saved exams and practice targeting are done too. Printable exam paper is done too. Still to build: PDF highlights, pen and bookmarks (the reader itself is in), AI workflows, the nine games, then Phase 4 (background sync, focus timer, reminders, biometric lock, widget, share-sheet import) and Phase 5 (full test matrix, TalkBack, release signing, store checklist). Open from Phase 1: Google sign-in (owner steps, deferred), real staging login test, golden screenshots.

Owner staging check list: docs/android/STAGING_CHECK.md (not yet run by anyone).
