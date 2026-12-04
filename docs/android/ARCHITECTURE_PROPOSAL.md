# Architecture proposal (Phase 0)

Nothing here is built yet. Packages named below are **candidates**: pub.dev (the Dart package site) cannot be reached from the build sandbox used for this audit, so maintenance, licence and compatibility of every package must be checked (by web search, then by a real build) at the start of Phase 1. No version numbers are claimed in this document on purpose.

## 1. Summary of the recommendation

- Flutter app in a new top-level folder `mobile/` of the **same repository**. Same Supabase project, same users, same tables. **No new tables and no backend change for Phases 1 to 3.**
- Offline-first with a real local database (Drift on SQLite), an outbox of pending changes, and the **same conflict rules the web app already uses** (three-way merge for questions, idempotent client ids for sessions, last change wins for the small items).
- Domain logic (grading, FSRS scheduler, readiness, import parsing, focus engine, prompt builder) is **ported to Dart and proven identical with shared test fixtures** generated from the web code.
- All compiling, testing and APK building runs in **GitHub Actions**, because this sandbox cannot download the Flutter or Android toolchains (see section 10 and RISK_REGISTER R1).

## 2. Challenges to the brief (things I would do differently, and why)

| Brief says                                 | My view                                                                                                                                                                                                                                               | Recommendation                                                                                                                                                        |
| ------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Flutter full rewrite                       | It is the right call for a "designed for Android" app, but it is large: the web app is about 47,000 lines plus about 15,000 lines of tests, and games alone are about 8,000 lines. A web-view wrapper (TWA or Capacitor) would take days, not months. | Follow the brief (Flutter). Be aware the wrapper exists as a **stop-gap** if you want an Android install sooner; it does not replace the Flutter plan. Your decision. |
| Riverpod, GoRouter, Drift                  | Good, mainstream choices and fit offline-first.                                                                                                                                                                                                       | Keep as the starting stack, verified in Phase 1.                                                                                                                      |
| Firebase Crashlytics                       | Needs a Firebase project and Google account setup that you would have to do on a phone. The web app already uses Sentry.                                                                                                                              | Prefer Sentry for Flutter (same dashboard). Decide in Phase 1.                                                                                                        |
| FCM push from the start                    | Needs a Firebase project, a service-account secret in the Edge Function, and a schema change. High effort for low early value (2 users today).                                                                                                        | Local notifications and WorkManager first; server push in Phase 4 only if wanted.                                                                                     |
| Biometric lock, account switching, widgets | Nice, but each adds surface for data bugs. Account switching needs one local database per user to avoid leaks.                                                                                                                                        | Phase 4, after the core is solid. Biometric lock is cheap; account switching is the expensive one.                                                                    |
| Use Flame for games                        | The nine games already have pure engines (`engine.ts`, `rules.ts`, `ai.ts`) separate from rendering.                                                                                                                                                  | Port the engines 1:1 with their tests and draw with `CustomPainter` and a `Ticker`; add Flame only if a real need appears. Fewer dependencies.                        |
| "Charts: fl_chart or alternative"          | The web charts are small hand-written SVG.                                                                                                                                                                                                            | Start with plain `CustomPainter` charts; use a package only if it saves real time.                                                                                    |

## 3. Technology stack (proposed, to be verified)

| Layer               | Choice                                                                                                                                                                   | Reason                                                                          | Alternative                                     |
| ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------- | ----------------------------------------------- |
| Language, framework | Dart, Flutter (stable channel)                                                                                                                                           | Brief                                                                           | none                                            |
| UI                  | Material 3 + own token design system (colours, type, spacing from `ui-kit/themes`)                                                                                       | Same identity as web, four themes                                               | none                                            |
| State               | Riverpod                                                                                                                                                                 | Testable, compile-safe, no global singletons                                    | Bloc                                            |
| Navigation          | GoRouter                                                                                                                                                                 | Deep links for email confirm and recovery                                       | auto_route                                      |
| Supabase            | `supabase_flutter`                                                                                                                                                       | Same auth and API as web                                                        | plain HTTP                                      |
| Local DB            | Drift (SQLite)                                                                                                                                                           | Relational queries, paging, indexes, migrations, tests on host                  | Isar and ObjectBox (check maintenance first)    |
| Secure storage      | Android Keystore through a secure-storage plugin                                                                                                                         | AI keys, session                                                                | none                                            |
| Background          | WorkManager plugin for periodic sync and reminders; **foreground service** for the Focus timer                                                                           | Exact timestamps + ongoing notification survive Doze better than a periodic job | none                                            |
| Notifications       | Local notifications plugin; FCM only if approved                                                                                                                         | See above                                                                       | none                                            |
| PDF                 | Candidate: a PDFium-based renderer (for example pdfrx). **Highest technical risk**: highlight needs text positions and selection, and the web feature has pen and eraser | Must be proven in a spike in Phase 1                                            | WebView with pdf.js as fallback (not preferred) |
| Charts              | CustomPainter (maybe fl_chart)                                                                                                                                           | See above                                                                       |                                                 |
| Crash monitoring    | Sentry Flutter                                                                                                                                                           | Same as web                                                                     | Crashlytics                                     |
| Tests               | `flutter_test`, `integration_test`, Drift in-memory, shared JSON fixtures                                                                                                |                                                                                 |                                                 |
| Lints               | `flutter_lints` plus stricter rules; `flutter analyze` must be clean in CI                                                                                               |                                                                                 |                                                 |

## 4. Project structure

```
mobile/
  pubspec.yaml, pubspec.lock, analysis_options.yaml
  android/                      Gradle, manifest, icons, splash, signing config (no keys)
  lib/
    main.dart
    app/            bootstrap, router, lifecycle, app shell
    core/           config, theme + design_system, database (Drift), network, sync (outbox, engine),
                    notifications, security, errors, logging, utilities
    features/
      auth/ home/ questions/ practice/ review/ flashcards/ glossary/ notes/
      insights/ focus/ pdf_reader/ games/ notifications/ profile/ settings/
        data/ (repository impl, DAOs, remote)  domain/ (pure Dart)  presentation/ (widgets, providers)
    shared/         widgets, models, extensions
  test/             unit and widget tests, fixtures/ (shared with web)
  integration_test/
```

Rules: `domain/` imports nothing from Flutter or Supabase. Screens never call Supabase; they call repositories. One screen is one file group, not a monolith. This mirrors the web modules, so each web module has one Android counterpart.

## 5. Offline-first and sync design

**Local database mirrors the user's rows** (questions, taxonomy, tags, collections, bookmarks, notes, review cards, flashcards, glossary, attempts, attempt items, exams, focus sessions and settings, preferences). Every user has their own database file named by user id, so logout and account switching cannot leak data.

**Outbox table:** every local write adds an outbox row (`entity`, `op`, `payload`, `client_id`, `base_version`, `created_at`, `attempts`, `last_error`). The UI reads the local database only; it never waits for the network.

**Conflict rules (copied from the web app so both platforms agree):**

| Data                                                              | Rule                                                                                                                                                                                                                                                                                                                  |
| ----------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Questions                                                         | Optimistic version: send `base_version`; if the server version moved, do the three-way merge (base, mine, theirs). Non-clashing fields merge automatically; clashes and edit-vs-delete go to a conflict screen. Never overwrite silently.                                                                             |
| Practice and exam sessions                                        | Client creates the session id; create is an upsert by id, so a retry cannot duplicate (the `id` column accepts a client value and the focus table already works this way; confirm the insert policy for `attempts` in Phase 1). Items are written after the session exists. A submitted session is never overwritten. |
| Focus sessions                                                    | Client-supplied id (the column has no default), so insert is idempotent.                                                                                                                                                                                                                                              |
| Notes, bookmarks, review cards, flashcards, glossary, preferences | Last change wins per row, as on web.                                                                                                                                                                                                                                                                                  |
| Subjects, tags, collections                                       | Queued "organize" operations with local ids swapped for real ids when sent, as on web.                                                                                                                                                                                                                                |

**Pull:** first sign-in downloads in pages (bank first, then the rest) with a visible progress. Afterwards, incremental pull by `updated_at` where the table has it. Tables without it (for example `attempt_items`) are pulled by parent. The database has **no delete markers**, so remote deletions are found by comparing id lists; this is cheap at the expected size and avoids a schema change.

**Push:** drain the outbox in order, with the same back-off as web (2 s doubling to 5 min), on app start, on connectivity return, and from WorkManager. Failed items stay visible and are never dropped. Logout with pending items is blocked until sent or exported (backup file), never silently discarded.

**What the user always sees:** a count of waiting changes, a list of what is waiting, the last error, and a "confirmed on server" mark for submitted sessions, as the brief requires.

## 6. AI strategy

Keep the web model: the student's own key (Gemini, OpenAI, OpenRouter, Anthropic), stored with Android Keystore (never in logs, never backed up), requests sent directly from the phone to the provider. The prompt builder, response parsing and validation are ported with the web test vectors. The copy-paste prompt maker keeps working with no key and offline. There is no Learivo AI secret to protect. Any future Learivo-hosted AI would need a backend proxy and is out of scope.

## 7. Notifications

Web reminders are Web Push (VAPID) sent by the `push` Edge Function; **an Android app cannot receive them.** Plan: (1) Phase 4a local scheduled notifications from the student's own `push_settings` (study time, quiet hours, daily cap), computed on the device with the same rules as `coach.ts`; (2) Phase 4b optional FCM with a Firebase project, a new token type (backend change B1, B2 in `DATABASE_MAPPING.md`) and your approval.

## 8. Games

Port each game's engine and rules as pure Dart with the same test cases; draw with `CustomPainter`; touch controls designed per game (swipe for Cricket shots, drag for Ping Pong paddle, tilt or buttons for Racing); sound through a low-latency audio plugin; best scores stored locally (as on web). The four quiz games (Streak, Boss, Blitz, Gap) use the question bank and its due and mistake data. Migration order: Tic Tac Toe, Penalty, Streak, Blitz, Gap, Boss, Ping Pong, Racing, Cricket (simplest first). **Nothing is removed or simplified without your approval.**

## 9. Focus timer

Port `focus/domain/engine.ts` unchanged in spirit (timestamps only, no tick counting). Add an Android **foreground service** with an ongoing notification (pause, resume, stop), recovery after process death and after restart using the saved start and pause timestamps, and the same "gone a while" prompt (web: 2 minutes). Finished sessions go through the same outbox. OEM battery killers (common on budget phones) are handled by timestamps plus a one-time battery-settings guide.

## 10. Build and delivery (important)

This sandbox **cannot** download the Flutter engine, the Android SDK, or Dart packages (those hosts are blocked; only GitHub is reachable). Therefore:

1. A new workflow `mobile.yml` in GitHub Actions runs `flutter pub get`, `flutter analyze`, `flutter test`, builds a debug and (later) a release APK, and uploads the APK as a build artifact. It is path-filtered to `mobile/**` and does **not** affect the web required checks (`frontend`, `database`).
2. Integration tests run on an Android emulator inside CI.
3. I read CI logs through the GitHub API to fix failures. Each loop takes minutes, not seconds, so I will work in small steps.
4. You install by downloading the APK artifact on your phone (steps provided). Play Store release needs your Google Play developer account and a signing key kept in GitHub Secrets (never in the repo).
5. **First proof before real work:** a hello-world app that builds, runs a test, produces an APK, and installs on your phone. If this loop does not work, the plan changes before any feature is written.

## 11. Security

No service-role key or AI secret in the app (none needed). Session in secure storage. All access goes through RLS, never a hidden button. Local database per user, wiped on "clear device data". Logs never contain question text, keys, tokens or emails. Dependency and licence review at every phase. Release builds use code shrinking and no debug flags.

## 12. Design

Same identity (indigo brand, four themes) rebuilt for thumbs: bottom navigation with Home, Study, Practice, Review, Progress; large touch targets; adjustable question text size; pinch-to-zoom images; swipe between questions; light, dark and AMOLED; tablet two-pane layouts for the question bank and results. Colours and spacing tokens come from `ui-kit/themes` so the two apps stay consistent.

## 13. Proposed new product ideas (each needs a user benefit)

1. **Offline-first speed:** list and search from the local database instead of the network.
2. **Resume anywhere:** an unfinished practice or exam resumes after a kill or restart (already a web idea, stronger on Android).
3. **Home widget:** "N cards due, streak X" tapping into Review.
4. **Share-sheet import:** send a PDF or a question file from another app straight into Learivo.
5. **Study-time reminders that respect quiet hours** with no server.
6. **Shared fixtures:** one set of grading, scheduling and merge test cases run on both web and Android, so the two never drift.
