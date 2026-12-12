# Fix roadmap (from AUDIT.md)

Rules for every item: no web changes, no production database changes, $0, CI green, tests added for what can be tested, `docs/android/PROGRESS.md` updated, report in Banglish with honest limits. Order is by value to the owner and by risk. Each phase is one or more small pushes.

## Phase A: parity gaps the owner will feel (High)

| Step | Fixes      | Work                                                                                                                                                                                                                                                                          |
| ---- | ---------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| A1   | G1, G2, G3 | Game settings: sound (off by default, respects silent mode), vibration, volume, sensitivity, Pingpong table colours; saved on the phone. Sound with free generated tones (no downloaded files) or Android system sounds. Logic tested; the sound itself cannot be heard in CI |
| A2   | F1         | Backup and restore file, same format as web (version 3, counts, SHA-256, optional passphrase), through the system share and file picker; fixtures shared with web so both read each other's files                                                                             |
| A3   | F2         | Coach notifications: kinds, voices, quiet hours, 1-3 a day, Later; build the message text from real numbers using the web's wording as fixtures; tap opens the right screen (needs B1)                                                                                        |
| A4   | F3, F4, F6 | Home: Next step card, Getting started, Customize; Profile (name, avatar colour); add password to a Google account; Review hub tiles with counts                                                                                                                               |

## Phase B: structure (High, makes everything after cheaper)

| Step | Fixes  | Work                                                                                                                                                                                                                   |
| ---- | ------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| B1   | S1     | Move all 36 pushed screens to named go_router routes (same screens, same behaviour); then notification and widget taps can open a screen; state restore after the app is killed                                        |
| B2   | S2, S3 | Remove the PDF spike route and `SectionScreen`; write a real `mobile/README.md`                                                                                                                                        |
| B3   | S4     | Group `data` and `domain` into sub-folders by area (questions, practice, review, books, games, sync); rename `library` and `transfer` features to match the tabs; pure moves, no logic change, CI proves nothing broke |
| B4   | S5, G6 | Split the biggest game screens into input, painting, UI and settings files                                                                                                                                             |

## Phase C: look and feel (Medium)

| Step | Fixes  | Work                                                                                                                              |
| ---- | ------ | --------------------------------------------------------------------------------------------------------------------------------- |
| C1   | T1     | Separate game UI (menus, buttons, score text, overlays) from game art; UI follows the theme, playfield colours stay               |
| C2   | T2, G5 | Width cap and layout for pushed screens on tablet, landscape for the games                                                        |
| C3   | T3     | Account grouped into sections with headers (Appearance, Sync, Security, AI, Data, Danger zone)                                    |
| C4   | T4     | Screenshots with filled data (questions, history, due cards, running timer, dialogs, long Bangla text) in the four themes         |
| C5   | T5     | Bangla check: add a free Bangla font only if the screenshot with Bangla text shows a real mismatch; otherwise keep the phone font |
| C6   | T6     | Motion pass: press feedback, list entry, correct/wrong answer feedback, all off when the phone has animations off                 |

## Phase D: proof (High, but needs the owner's phone)

| Step | Fixes          | Work                                                                                                                                                                                        |
| ---- | -------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| D1   | R1, R2, R3, S6 | Owner runs the test matrix on the phone from the latest APK; I give a short numbered checklist of about 15 checks, owner sends Pass or Fail and a screenshot for any Fail. I fix every Fail |
| D2   | R5             | CI report of APK size and a release-mode build check; real speed is only knowable on the phone                                                                                              |
| D3   | R6             | Accessibility pass: font scale 200 percent screenshots, semantics labels on all icon-only buttons (tested by code); TalkBack only on the phone                                              |
| D4   | R4             | Release signing and store listing: only if the owner decides to publish; skipped for now                                                                                                    |

## Order

A1 -> B1 -> A3 -> A2 -> B2 -> B3 -> A4 -> C3 -> C1 -> C2 -> C4 -> C5 -> C6 -> B4 -> D2 -> D3 -> D1.
B1 comes early because Coach notification taps and the widget need real routes. D1 is the owner's part and can start any time; the earlier the phone test, the fewer surprises.

## What I cannot do

Run a real phone or emulator, hear game sound, test TalkBack, sign a release, upload to the Play Store, or merge for the owner.
