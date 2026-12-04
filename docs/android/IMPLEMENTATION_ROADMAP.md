# Implementation roadmap (Phase 0)

Sizes are relative engineering complexity (S, M, L, XL), not calendar promises. I cannot give a reliable calendar estimate because every build and test runs in CI (minutes per loop) and because package choices are not yet verified. Phase sizes below are my best judgement from the web code size (about 47,000 lines of source and 15,000 of tests) and will be refined at the end of Phase 1.

A phase is **done only when its workflows work end to end**, with tests passing in CI, not when screens exist. Work happens on branch `android/*`, in logical commits, no force-push, no automatic deploy, web untouched.

## Phase 0: Audit and planning (this document set)

Deliverables: the six documents in `docs/android/`. **Status: done and approved.**

## Phase 1: Foundation (size M)

**Status: mostly done, see `PROGRESS.md` for each step and what is still open (Google sign-in, real staging login, import and merge fixtures).**

| Step | Deliverable                                                                                                                                                | Exit test                                               |
| ---- | ---------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------- |
| 1.0  | **Toolchain proof**: hello-world Flutter app, CI workflow, emulator test, APK artifact, install on your phone                                              | APK installs on your phone; CI green                    |
| 1.1  | Package verification (web search + real build): Drift, Riverpod, GoRouter, `supabase_flutter`, secure storage, PDF candidate, Sentry; written decision log | Decision log reviewed                                   |
| 1.2  | Project structure, lints, design tokens, four themes, light/dark/AMOLED, adaptive layout shell                                                             | Widget tests, golden screenshots in CI                  |
| 1.3  | Supabase config, auth: sign-up, sign-in, confirm email, reset password, Google sign-in, session refresh, logout                                            | Existing account signs in; integration test on emulator |
| 1.4  | Drift schema for all tables, per-user database, migrations test                                                                                            | Unit tests with in-memory DB                            |
| 1.5  | Error handling, logging (no sensitive data), Sentry                                                                                                        | Tests                                                   |
| 1.6  | **PDF spike**: render, text selection, highlight, pen on a sample PDF                                                                                      | Go/no-go report on the PDF package                      |
| 1.7  | **Shared fixtures** generated from web: grading, scheduler, import parsing, merge                                                                          | Dart tests read the fixtures                            |

Owner actions in this phase: create the Google Android OAuth client (steps provided), add the Android redirect link to the Supabase Auth allow-list, decide the app id, allow installs from the download source on your phone.

## Phase 2: Core learning (size XL)

Order: question bank data layer and local search, Questions screens (list, reader, editor, import and export), Practice (setup, player, autosave, resume, results), grading ported, Review (FSRS port, due, mistakes, bookmarks), Notes, Home dashboard. Sync engine v1: outbox, pull, push, retry, conflict screen for questions.

Exit: sign in on the phone, add and edit questions offline, run a practice and an exam offline, kill the app mid-exam and resume, reconnect and see everything on the web with no duplicates; matching results with web on shared fixtures.

## Phase 3: Advanced learning (size XL)

Flashcards, Glossary, Progress (readiness, forecast, week plan, achievements), PDF reader (per the spike), AI workflows (prompt maker, own-key generation), the nine games in the order listed in `ARCHITECTURE_PROPOSAL.md`.

Exit: every feature row marked Implemented in `FEATURE_INVENTORY.md` works on Android, or is explicitly listed as not yet done.

## Phase 4: Offline hardening and native (size L)

Background sync (WorkManager), Focus timer foreground service and notification, local reminders, biometric lock, home widget, app shortcuts, share-sheet import, account switching if approved, optional FCM only with approval (backend changes B1, B2).

## Phase 5: Production hardening (size L)

Full test matrix (the twelve scenarios in the brief), performance profiling on a low-end phone, security review, accessibility (TalkBack), device matrix, crash monitoring, release signing in GitHub Secrets, Play Store checklist (data safety form, privacy policy, store listing), documentation (setup, build, release, troubleshooting, offline sync, AI, games).

## Dependencies and sequencing

1.0 blocks everything. 1.6 (PDF go/no-go) can change Phase 3 scope. Sync (Phase 2) must be correct before games and polish. Each phase ends with a short report and your confirmation before the next starts.

## What I will report after every step

What changed, what was run in CI (links), test counts, what was **not** tested (especially anything needing a real phone), and any owner action with numbered Android steps.

## Docs I will keep updating

`docs/android/*`, a progress log `docs/android/PROGRESS.md`, and the existing `README.md` and `docs/STATUS.md` when Android facts change.
