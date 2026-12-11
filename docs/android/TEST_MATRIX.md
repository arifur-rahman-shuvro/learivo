# Android test matrix (Phase 5)

Nothing in the "Result" column is filled until someone runs it on a real device. CI only proves the unit and widget tests and that the debug APK builds.

How to fill: install the debug APK, do the check, write Pass / Fail / Not tried and the date. Put the phone model and Android version at the top of each column.

## Devices

| Device                     | Android | Screen | Result |
| -------------------------- | ------- | ------ | ------ |
| Owner phone (model: )      |         |        |        |
| Small / old phone (if any) | 8 to 10 | small  |        |
| Tablet (if any)            |         | large  |        |

## Checks

| #   | Area          | Check                                                            | Expected                                      | Result |
| --- | ------------- | ---------------------------------------------------------------- | --------------------------------------------- | ------ |
| 1   | Install       | Install the APK, open the app                                    | Opens, no crash                               |        |
| 2   | Auth          | Sign up and log in with email                                    | Lands on Home                                 |        |
| 3   | Auth          | Close the app and open again                                     | Still signed in                               |        |
| 4   | Sync          | Add a question, open the web app with the same account           | Question appears on web                       |        |
| 5   | Sync          | Add a question on web, pull to refresh on phone                  | Question appears on phone                     |        |
| 6   | Offline       | Turn on airplane mode, answer questions, turn it off             | Answers sync, nothing lost                    |        |
| 7   | Practice      | Pick a subject, filter and Smart mix                             | Questions load, counts look right             |        |
| 8   | Exam          | Take a timed exam and submit                                     | Score and review shown                        |        |
| 9   | Paper         | Print icon on a saved exam, open the page in Chrome, Save as PDF | Paper and key look right                      |        |
| 10  | Books         | Add a PDF, open, zoom, search, bookmark, highlight               | Works, highlights stay after reopening        |        |
| 11  | Books         | Add a PDF in Bangla                                              | Text shows correctly                          |        |
| 12  | Focus         | Start a 1 minute countdown, lock the phone                       | Alert at the end, session saved               |        |
| 13  | Reminder      | Set a reminder 2 minutes ahead                                   | Alert arrives                                 |        |
| 14  | Lock          | Turn on App lock, leave 40 seconds, return                       | Unlock prompt appears; cancel keeps it locked |        |
| 15  | Back / rotate | Rotate the phone during a practice question                      | Answer state is kept                          |        |
| 16  | Dark mode     | Switch phone to dark mode                                        | Readable everywhere                           |        |
| 17  | Large text    | Set phone font size to largest                                   | No cut-off or overlap                         |        |
| 18  | TalkBack      | Turn on TalkBack, go through Home, Practice, one question        | Buttons are named and reachable               |        |
| 19  | Updates       | Install a newer APK over the old one                             | Data and login kept                           |        |
| 20  | Staging       | Run docs/android/STAGING_CHECK.md                                | All pass                                      |        |

## Not covered yet

Google sign-in, background sync, widget, share-sheet import, games, AI workflows.
