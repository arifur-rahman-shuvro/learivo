# Visual transformation: Phase 0 audit (Android app)

Written from the real code in `mobile/` on branch `android/phase1-foundation`, not from the docs. Nothing in the app was changed for this audit.

## What the app is

- Flutter 3.50 / Dart 3.14, Material 3 (`material_ui` package), `go_router` (5 bottom tabs: Home, Study, Practice, Review, Progress), Riverpod, Drift (offline database), Supabase.
- About 42 screens and 5 dialogs; 27 places open a dialog, bottom sheet or date picker. No tablet layout: there is no `NavigationRail`, and only 3 width checks outside the games.
- Tests: 49 widget/unit test files. CI builds the APK and now saves screenshots of 5 screens in 5 looks (`docs/android/screenshots/`).

## How it looks today (facts)

| Area            | Today                                                                                                                                  | Problem                                                                                                                                                                                                           |
| --------------- | -------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Theme           | `ColorScheme.fromSeed(seed)` for 4 themes (Default, Forest, Space, AMOLED). One seed colour each.                                      | The website has a full token set per theme (14 colours, radii, fonts, shadows, page backgrounds, motion). The app uses almost none of it, so the app does not look like the website.                              |
| Theme choice    | `appearanceProvider` exists, but **nothing calls `setTheme` or `setMode`**. No picker, no saving.                                      | Today the theme can never be changed on a phone, and would not be remembered. (The website lets you choose.)                                                                                                      |
| Typography      | Phone default font only. No bundled fonts.                                                                                             | The website uses Inter, Fraunces, Nunito Sans, Space Grotesk, JetBrains Mono (all open licence, files already in the repo). Bengali comes from the phone's own font, which is fine and must stay as the fallback. |
| Images          | 0 images in the app. Only the launcher icon.                                                                                           | No illustrations, no empty-state art, no brand moment.                                                                                                                                                            |
| Icons           | 85 different Material icons, filled/outlined mixed per screen.                                                                         | No single icon style.                                                                                                                                                                                             |
| Colours in code | 37 hard-coded `Colors.*` / `Color(0x..)`, almost all in the 3 canvas games (Racing, Table tennis, Cricket). Screens use `colorScheme`. | Good base: screens can be re-themed centrally. Games need their own token set.                                                                                                                                    |
| Motion          | No page transitions, no shared elements. Animations only inside 3 games and the PDF pen.                                               | Everything switches abruptly.                                                                                                                                                                                     |
| Shell           | Plain `NavigationBar`, `SafeArea` around everything. Status/navigation bars not styled, not edge-to-edge.                              | Looks like a default template.                                                                                                                                                                                    |
| Splash / icon   | Default splash. Launcher icon is the owner's own artwork.                                                                              | Keep the owner's icon.                                                                                                                                                                                            |
| Lists           | 55 `ListTile` and 66 `Card` uses.                                                                                                      | Most screens are stacked bordered cards. Hierarchy is flat.                                                                                                                                                       |

## Screen inventory (from code)

Main tabs: Home, Study (Library), Practice, Review, Progress.
Home area: Exam target/countdown, Focus timer, Achievements, Notes, Games, Account, Books (PDF library + Reader with pen).
Study: question list, Question editor, Conflicts, Find duplicates, Import/Export (Transfer), Make AI questions (Prompt maker), Connect your AI.
Practice: set-up, Player, Results, Exam editor, Exam dialog.
Review: card list, Review session, Flashcards, Flashcard study, Glossary.
Progress: charts, readiness, Achievements.
Games: list, Streak run, True or false blitz, Fill the gap, Weak spot boss, Tic-tac-toe, Penalty, Table tennis, Mini racing, Mini cricket.
Account: Login/Create account/Forgot password, Account, Change password, Change email, Delete account.
Dev only: PDF spike (`/spike/pdf`).
Plus loading, empty and error states on most lists (plain text today).

## Existing behaviour that must not change

Sign-in and sync, offline database, reminders, widget, background sync, AI writer, games rules, PDF reader/pen, backups. The redesign touches presentation only.

## Findings outside the redesign scope (reported, not silently fixed)

1. Theme can't be chosen or saved on Android (above). Adding a picker is the one UI addition I recommend, because the website has it. See DIRECTION.md.
2. `SectionScreen` is an unused placeholder.
3. `PdfSpikeScreen` is a developer test screen still routed at `/spike/pdf`.

## Visual transformation checklist (order of work)

1. Design tokens ported from the website (colours, radii, shadows, motion) into one Dart token file; theme builder reads them.
2. Fonts bundled (Inter, Fraunces, Nunito Sans, Space Grotesk, JetBrains Mono) with the phone font as Bengali fallback.
3. Shared surface widgets (page background, card, section header, empty state, stat tile, progress ring).
4. Shell (bottom bar, status bar, edge-to-edge), page transitions.
5. Screens, one feature at a time, each checked in CI screenshots in all themes: Home, Study, Practice, Review, Progress, Books, Focus, Games, Account/Auth, Transfer/AI.
6. Illustrations and empty states (Blender renders and SVG).
7. Games' own palettes.
8. Tablet/landscape layouts.
9. Accessibility pass (contrast, text scale 130%, TalkBack labels), performance pass.
