# Full audit: Android app and web app (2026-12-12)

How to read this: **Measured** = I ran a command and saw the result. **Read from code** = I looked at files. **Not checked** = I could not (no phone, no emulator).

## 1. Web app

| Check            | Result                                                                                                       | How                               |
| ---------------- | ------------------------------------------------------------------------------------------------------------ | --------------------------------- |
| Type check       | Pass                                                                                                         | Measured (`pnpm typecheck`)       |
| Tests            | 1208 of 1208 pass, 121 files                                                                                 | Measured                          |
| Build            | Pass                                                                                                         | Measured                          |
| Circular imports | None                                                                                                         | Measured                          |
| Lint             | **Failed on the Android branch** (3 errors in `scripts/android-fixtures.mjs`)                                | Measured. Fixed in commit 402f561 |
| Format check     | **Failed on the Android branch** (12 files: Android docs, two workflows, the fixtures script). `main` passes | Measured. Fixed in 402f561        |

Meaning: web itself is healthy. The only web problem was **my Android branch would have broken web CI if merged**. That is now fixed; the same CI would have caught it on the PR.

Web gaps worth knowing (read from docs/code): the game audio and vibration code lives only in the web (`games/*/audio.ts`); Space and AMOLED are dark-only by design.

## 2. Android app: size and structure (measured)

130 Dart files, about 23,500 lines, 79 test files. Layers are clean: `domain` (pure logic), `data` (repositories, database), `sync`, `platform` (Android bridges), `features` (screens), `app` (theme, router, shell).

Findings:

| #   | Problem                                                                                                                                                                                                                                                                                                    | Evidence       | Severity |
| --- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------- | -------- |
| S1  | **Navigation is almost all hand-pushed.** Only 2 routes exist (the tab shell and a PDF spike). 36 screens are opened with `MaterialPageRoute`. No route names, no deep links to a screen, no state restore after the system kills the app, notification taps and widget taps cannot open a specific screen | Measured       | High     |
| S2  | **Leftover spike route** `/spike/pdf` is still in the router; `SectionScreen` placeholder is still in the router fallback                                                                                                                                                                                  | Read from code | Low      |
| S3  | `mobile/README.md` is the Flutter template ("This project is a starting point"). No real developer doc there                                                                                                                                                                                               | Measured       | Low      |
| S4  | `lib/data` is a flat folder of 20 files; `lib/domain` a flat folder of about 26 files. Works, but hard to navigate. `features/library` vs `features/study` vs `features/transfer` names do not match the tab names (Study, Practice, Review)                                                               | Read from code | Medium   |
| S5  | Big files: `sync_engine.dart` 813 lines, `questions_remote.dart` 773, `cricket.dart` 648, `pingpong_core.dart` 581, `import_export.dart` 592. Sync files are covered by tests; the rest are covered by logic tests                                                                                         | Measured       | Low      |
| S6  | No Android integration test, no on-device test of any kind (CI runs unit and widget tests and builds a debug APK only)                                                                                                                                                                                     | Read from CI   | High     |

## 3. Theme and visuals (measured)

- Only **5** colour literals remain outside the games and the theme files, and all five are fine (transparent colour, ink colour names stored as data).
- **Games hold 70 colour literals** (cricket 24, pingpong 22, racing 18, penalty 6; tic-tac-toe and brain games 0). I left them on purpose as game art, but **the games' menus, buttons, score text and overlays are mixed in with the art in the same files**, so some of those 70 are UI and should follow the theme. Not separated yet. (T1, Medium)
- T2: **Pushed screens are not width-capped on tablets** (only the 5 tab screens are). (Medium)
- T3: **Account is one long list** of unrelated blocks (appearance, background sync, change email/password, AI, backup, delete). No grouping or section headers beyond the new Appearance block. (Medium)
- T4: Screenshots only show **empty accounts**. No filled-state, running-timer, reader or dialog pictures, so layout bugs with real data (long Bangla text, 100 questions) are not seen. (Medium)
- T5: Fonts are **Latin only**. Bangla text uses the phone's default font, so Bangla and English headings can look different in weight and size. Not tested with real Bangla content. (Medium)
- T6: Only 3 progress rings, 1 page transition. Press feedback, list entry, correct/wrong answer feedback are default Material only. (Low)

## 4. Games (measured and read from code)

| #   | Problem                                                                                                                                                                                                                                                  | Severity            |
| --- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------- |
| G1  | **No sound, no vibration, no volume, no sensitivity setting** in any Android game. Web Pingpong and Cricket have all of these (`audio.ts`, settings). Web docs list "sound, volume, vibration, sensitivity, three table colours, statistics" as features | High (parity gap)   |
| G2  | Android games have no settings screen at all                                                                                                                                                                                                             | High                |
| G3  | Table colours (Pingpong) and game statistics not on Android                                                                                                                                                                                              | Medium              |
| G4  | No pause-on-app-background check in tests for the canvas games (rule 7 in `docs/GAMES.md` requires pause-safe)                                                                                                                                           | Medium (unverified) |
| G5  | Games read touch only; no tablet or landscape tuning, not tested on small screens                                                                                                                                                                        | Medium              |
| G6  | Game screens are 475 to 528 lines mixing input, drawing, UI and settings in one file                                                                                                                                                                     | Low                 |

## 5. Features the web has and Android lacks (read from `docs/FEATURES.md` and Android code)

| #   | Missing on Android                                                                                                                                                                                 | Notes                                                                                                      | Severity |
| --- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------- | -------- |
| F1  | **Backup and restore file** (version 3, record counts, SHA-256, optional passphrase)                                                                                                               | Android only has paste/copy import and export, no file backup                                              | High     |
| F2  | **Coach notifications**: voices (Mix, Motivating, Funny, Firm), streak guard, revision due, exam countdown, weak-spot challenge, quiet hours, 1-3 per day, Later/snooze, tap opens the right place | Android has one simple daily reminder only                                                                 | High     |
| F3  | **Home extras**: Next step card, Getting started list, Customize (hide and reorder sections)                                                                                                       | Not on Android                                                                                             | Medium   |
| F4  | Profile: name and avatar colour; "add a password to a Google account"                                                                                                                              | Not on Android                                                                                             | Medium   |
| F5  | Command palette and global search of every question                                                                                                                                                | Study has a search box; no global search                                                                   | Medium   |
| F6  | Review hub shows six big tiles with live counts                                                                                                                                                    | Android review screen is a list                                                                            | Low      |
| F7  | Visitor pages (landing, Guide, Features dialog), forgot-password page                                                                                                                              | Not needed for a private app, except forgot password. Forgot password exists on the Android sign-in screen | Low      |
| F8  | Marks display and percentage setting                                                                                                                                                               | Not verified on Android                                                                                    | Low      |

## 6. Quality and risk

- R1: **Nothing has run on a real phone.** The test matrix in `docs/android/TEST_MATRIX.md` is empty. This is the largest unknown: sync with a real server on poor networks, background sync, widget, app lock, PDF reader memory use, Bangla input, keyboard overlap, back button behaviour.
- R2: Google sign-in is tested with a fake only; the real browser round trip is not confirmed by the owner yet.
- R3: Background tasks (WorkManager, widget) are untested on real Android versions and battery savers.
- R4: Release signing and store listing are not done (not needed while the owner installs from the GitHub release).
- R5: Performance has not been measured (no profile, no frame times, no APK size report).
- R6: Accessibility: tap sizes, contrast of the four themes are tested by code; TalkBack, font scale 200 percent, and Bangla screen reader are **not tested**.
- R7: Two tablet-only paths (rail, 720 px cap) are tested with widget tests only.

## 7. What is good (so we do not break it)

Offline-first data layer and sync engine with fixtures shared with the web (CI fails if they drift), strict analyzer, 79 test files, clean layers, tokens generated from the website so colours cannot drift, secrets are not in the app, web is untouched by the Android work.
