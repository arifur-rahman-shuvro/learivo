# Visual QA report (honest)

**Done and run (CI, every push):** flutter analyze (warnings fail), the full unit and widget suite, debug APK build, fixture/token drift guard.
New tests: theme (dark-only themes, contrast against the website's limits for all themes and modes, theme build, saved choice),
shell layout (phone bar, tablet rail, tab switch, width cap).
**Looked at myself:** CI screenshots (5 looks: default light/dark, forest, space, amoled) of Home, Study, Games, Focus, Account, Sign-in, Practice, Review, Progress and Books. Found and fixed: Focus mode labels wrapping mid-word. Everything else read cleanly (text, contrast, empty-state pictures, Appearance picker). Prompt maker and AI connection looked at earlier.
**Not done:** any run on a real phone or tablet, emulator, TalkBack, profiling or frame timing, filled-in states (screenshots show empty accounts only: no questions, no history), the running Focus timer, the reader. Pushed screens are not width-capped on tablets. No claims about on-device smoothness are made.
