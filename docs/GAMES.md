# Mini games: design and how to build one

This file is the single source of truth for the Mini games area. It is written so a developer or an AI assistant can add a game without asking anyone. Read sections 1 to 4 first, then follow section 6.

## 1. Where it lives

| Thing                | Place                                                                                                                                           |
| -------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| List of games        | `src/modules/games/registry.tsx` (`GAMES`, `GROUPS`)                                                                                            |
| Hub and list screens | `src/modules/games/GamesScreen.tsx`                                                                                                             |
| Shared types         | `src/modules/games/types.ts` (`GameProps`, `GameResult`)                                                                                        |
| Tests                | `src/modules/games/Games.test.tsx`                                                                                                              |
| Route                | `#/games` (hub), `#/games/brain`, `#/games/break`                                                                                               |
| Module registration  | `src/shell/navigation/registry.ts` (`id: "games"`, `navParent: "home"`, not in the bottom bar; reached from the Home tile and the feature list) |

A game with `status: "soon"` shows a dimmed tile that says **Coming soon** and cannot be tapped. Nothing fake is playable. A game is only `ready` when it really plays and has tests. **Ready today: all five Break Room games** (Tic-tac-toe, Mini table tennis, Mini cricket, Penalty shootout, Mini racing in `src/modules/games/racing/`); four Brain Gym games are ready (Streak run, Weak spot boss, True or false blitz, Fill the gap in `src/modules/games/brain/`); Speed round, Match pairs, Word scramble and Daily five are still Coming soon. Tic-tac-toe is the working example to copy: `rules.ts` (pure rules and the bot, no React), `rules.test.ts`, `TicTacToe.tsx` (the screen) and `TicTacToe.test.tsx`.

## 2. The two groups

- **Brain Gym** (`group: "brain"`): study games. They are built from the student's own questions, flashcards and glossary. A finished round counts as study time and may count toward the daily goal and streak.
- **Break Room** (`group: "break"`): entertainment. They never read the question bank, never write attempts, never touch the streak or the daily goal. They exist to rest the head between sessions.

Keep this split strict. A study game that does not use the student's content belongs in Break Room; a fun game must never be counted as study.

## 3. Rules every game follows

0. **Full screen.** `GamesScreen` already calls `useRequestFocus()` (from `src/core/focus.ts`), so on a phone the tab bar and top bar are hidden for every page under `#/games`. A game must therefore bring its own Back button (`PageHeader` with `onBack`, as the existing games do) and must not assume the tab bar is there. Leave a margin at the bottom for the phone's gesture bar.

1. **Private and offline-friendly.** A game must run with no network. Brain Gym reads data the app already has in memory or in the offline store; it adds no new server calls.
2. **Text only.** No image-based features (a standing product rule). Draw with CSS, SVG or canvas shapes and text. Do not use pictures of anatomy or any uploaded image.
3. **No invented pressure.** No fake timers that punish, no "only 2 left!" tricks. A timer is part of the game only when the tile says so (Speed round).
4. **Accessible.** 44 px tap targets, keyboard play where the game allows it, a visible focus ring, all text meets contrast in all six theme/mode combinations (default, forest, space, AMOLED; light and dark), and `prefers-reduced-motion` turns animation down. The `a11y` and `design` scripts in `scripts/` must pass with the game open.
5. **Phone first.** 360 px wide, one hand, no sideways scroll. Landscape is a bonus.
6. **Same bones.** Use `PageHeader` (with Back), `Tile`, `Button` and the colours from `src/ui-kit`. Do not add a new colour or a new button style.
7. **Pause-safe.** Leaving the tab or locking the phone must not end a round unfairly. Use timestamps, not tick counting (see `src/modules/focus/domain/engine.ts` for the pattern).
8. **No secrets, no keys, no third-party scripts.** Games are plain React code in this repo.

## 4. Data a game may use

Only through the existing providers, never by calling Supabase directly (the layer rules in `eslint.config.js` enforce this):

- Questions: `useBank()` from `src/modules/question-bank/ui/bank.tsx`. `QuestionRepo.list`, `getMany` and `get` give `QuestionRecord`s (stem, options, explanation, path, tags, type).
- Flashcards and glossary: `useWorkspace()` from `src/modules/workspace/ui/workspace.tsx` (`flashcards()`, `glossary()`).
- Weak topics: `useInsightsData` / `src/modules/workspace/domain/insights.ts`.
- Attempts (Brain Gym only, when it should count): `usePractice()` and `AttemptRepo` in `src/modules/practice`. Reuse the existing grading helpers in `practice/domain/grading.ts` so marks and percentages match the rest of the app.

A game module may import from other modules (the layer rules allow modules to import modules) but not from `shell`, `platform` or `account`.

## 5. The idea list

Every game below has a one-line idea, the data it needs and a rough size (S = a day, M = a few days). Items marked **first** are the recommended build order.

### Brain Gym (study)

| Id         | Name                | Idea                                                                                                                                                                                                                                                | Data needed            | Size         |
| ---------- | ------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------- | ------------ |
| `speed`    | Speed round         | 60 seconds, as many answers as possible, score = right answers                                                                                                                                                                                      | questions              | S, **first** |
| `streak`   | Streak run          | **Ready.** Single-answer questions in random order until the first wrong answer (or the whole bank is cleared); best streak kept on the phone                                                                                                       | questions              | S, **first** |
| `boss`     | Weak spot boss      | **Ready.** Pick a boss from your weakest topics (needs 3+ past answers; topics with no history come next; the whole bank if no topic has 4 questions). 10 health, 3 hearts; each right answer hits 1, and after three right in a row every hit is 2 | questions, weak topics | M            |
| `match`    | Match pairs         | Match terms to meanings (glossary or flashcards) against the clock                                                                                                                                                                                  | glossary / cards       | S, **first** |
| `blitz`    | True or false blitz | **Ready.** Up to 15 statements: each statement of a true or false question, plus a true and a false claim made from each single-answer question. No timer; the reason shows after each tap                                                          | T/F questions          | S            |
| `gap`      | Fill the gap        | **Ready.** Up to 10 sentences with one word hidden: from fill in the blank questions, and from explanations that mention a glossary term. Choose from 3 to 4 words taken from your own answers and terms                                            | explanations, glossary | M            |
| `scramble` | Word scramble       | Unscramble a glossary term, with its meaning as the hint                                                                                                                                                                                            | glossary               | S            |
| `daily`    | Daily five          | Five questions a day, one try each, same for the whole day                                                                                                                                                                                          | questions              | M            |

More ideas, not yet in the list: Odd one out (three terms from one topic and one from another), Order the steps (put a process in order), Elimination duel (remove wrong options before answering), Flash sprint (race through due flashcards), Mnemonic maker (the student writes a mnemonic, saved to Notes).

### Break Room (entertainment)

Arcade and sports games, short rounds (one to three minutes), played with one thumb. The owner's brief: Tic-tac-toe, mini table tennis, mini cricket, penalty shootout and games of that kind. Build them as our own simple versions (our own rules, shapes and names); do not copy any other app's artwork, characters or code, and do not use a company's game or trademark by name.

| Id          | Name              | Idea                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           | Controls                                                                    | Size |
| ----------- | ----------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------- | ---- |
| `tictactoe` | Tic-tac-toe       | **Ready.** Easy, medium and hard (unbeatable) bot, or two players on one phone; the first move alternates each round                                                                                                                                                                                                                                                                                                                                                                                                                                                                           | Tap a square                                                                | S    |
| `pingpong`  | Mini table tennis | Ready. Hybrid top-down: the ball is simulated in 3D (height shown by a shadow, lift and size), real singles rules (tap to serve, there is no net (owner's request): a serve must bounce on both halves, one bounce per return, 11 win by two, serve changes every two points and every point at 10-10, best of 3 or 5). Vs Computer (Easy, Normal, Hard, Expert), 2 Players on one phone with simultaneous multi-touch, Practice with a ball machine and a landing marker. Spin from how the paddle moves, sound, volume, vibration, sensitivity, three table colours, statistics on the phone | Drag the paddle, tap or hold to serve (arrows and A/D on a keyboard)        | L    |
| `cricket`   | Mini cricket      | Ready. One tap swings; timing (PERFECT 80 ms, GOOD 160, AVERAGE 250, POOR) sets power, early goes left, late goes right and a tap on the left or right side of the screen aims a little. Fielders chase, catch or stop the ball; runs come from distance, never from a dice roll. Modes: Quick Play, 6-Ball, 10-Wicket, Target Chase. Easy, Medium, Hard. Sound, vibration, pause, best score per mode kept on the phone                                                                                                                                                                       | Tap anywhere (or Space) to swing                                            | L    |
| `penalty`   | Penalty shootout  | Five kicks each against a keeper who dives; choose a corner and power                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          | Swipe to aim and shoot                                                      | M    |
| `racing`    | Mini racing       | **Ready, and the last Break Room game.** Top-down road of four lanes. Drag to steer, hold Nitro to boost; traffic comes in rows that always leave one open lane (never more than a lane from the last), a close pass scores +5 and fills a little nitro, blue bolts refill nitro, three crashes end the run. Speed grows with distance. Best score and run count kept on the phone (`learivo.racing.best`)                                                                                                                                                                                     | Drag left and right, hold the Nitro button (arrows and Space on a keyboard) | M    |

The Break Room is finished: Tic-tac-toe, Penalty shootout, Mini cricket, Mini table tennis and Mini racing are done, and the owner decided no other Break Room games will be added (the earlier ideas Basket shots, Snake, Memory match and Breathing break were removed from the list on 2026-11-29). Work continues in Brain Gym. Penalty shootout shows a turn-based way to do "sports": rules and dice are pure functions with an injected random source (`rules.ts`), the animation is CSS only (no game loop). Mini cricket is the real-time example: `cricket/engine.ts` is a state machine (ready, bowling, swung, play, result, paused, over) driven by a clock and a dice function that tests pass in, so it needs no screen; `cricket/fielding.ts` decides the outcome of a shot from where the ball goes and who can reach it; `cricket/render.ts` only draws a `View` on a canvas (with a camera that zooms in while the ball is coming); all tuning numbers are in `cricket/config.ts`. Mini table tennis is the second real-time example: `pingpong/game.ts` is a state machine (idle, countdown, serve, rally, point, paused, setComplete, matchComplete, restarting) that runs the physics in fixed 1/120 s steps from whatever time the screen gives it, so the frame rate never changes the game; `physics.ts` (continuous collision, so the ball cannot pass a paddle), `scoring.ts`, `ai.ts` (reaction delay, prediction, placement, mistakes: levels differ in skill, not in ball speed), `controls.ts` (which finger owns which paddle) are all pure and tested; `render.ts` only draws a `View`. Each of them is a template for the next real-time game, so a shared loop was not needed. They need a small shared game loop (a `requestAnimationFrame` loop that uses timestamps, with a pause when the tab is hidden); write it once in `src/modules/games/shared/` when Table tennis is built.

More ideas: Minesweeper, Simon says (repeat the pattern), Mini sudoku, Stack the tower (tap to drop blocks), Quick maths, Word guess (hidden five-letter word), Number slide (merge tiles), Reaction test (tap when the screen changes), Air hockey, Darts, Bowling, Carrom.

## 6. How to add a game (step by step)

1. **Add the manifest.** In `registry.tsx` add one entry to `GAMES` with a new unique `id` (never rename an id once it ships), `group`, `title`, a one-line `help` and an icon from `src/ui-kit`. Keep `status: "soon"` until it works. `Games.test.tsx` already checks ids are unique and that each group shows only its own games.
2. **Make the screen.** Create `src/modules/games/<id>/<Name>.tsx` with `export default function Name(props: GameProps)`. Put the rules (scoring, shuffling, win and lose) in plain TypeScript files next to it, with no React, so they can be unit tested.
3. **Routing is already built.** A running game lives at `#/games/<group>/<id>`. `GamesScreen.tsx` finds the game in `GAMES`; when it is `ready` and has a `load`, it opens it lazily (its own chunk) and passes `GameProps` (`onExit`, `onFinish`). You do not edit `GamesScreen.tsx`.
4. **Make it ready.** In your `registry.tsx` entry set `status: "ready"` and `load: () => import("./<id>/<Name>.tsx")`. The tile becomes tappable by itself.
5. **Finish a round.** Call `onFinish(result)` exactly once, then show the game's own result screen with Play again and Back to games.
6. **Test.** Unit tests for the rules (include a test that fails when the scoring is broken: change the rule, watch the test fail, change it back). A component test that plays one round with `MemoryRepo` data. Add the game's route to the `routes` lists in `scripts/a11y.mjs` and `scripts/design.mjs`.
7. **Run the full set:** `pnpm format; pnpm typecheck; pnpm lint; pnpm test; pnpm build; pnpm e2e; pnpm a11y; pnpm design; pnpm envcheck; pnpm paper`.
8. **Update the docs in the same commit:** set the game to ready in section 5, add a line to `docs/FEATURES.md` and `docs/STATUS.md`.

## 7. Saving scores (not built yet)

Nothing is saved today. When the first game ships, scores should be stored per student, never shared:

- Local first: keep best score and last played per `gameId` in the existing offline store, so it works with no network.
- Sync: a new table `game_scores (user_id, game_id, best_score, plays, updated_at)` with row security "own rows only", added as an additive migration listed in `docs/MIGRATIONS.md`. Do not change existing tables. Do not apply a migration to the live project without the owner's go-ahead.
- Brain Gym rounds that should count as study time can be saved as a Focus session (`focus_sessions`, kind `custom`) so Progress shows them with the rest.

## 8. Things to avoid

- Playable-looking tiles for games that do not exist.
- Leaderboards against other people (the app is private, single student).
- Streak or daily-goal credit from Break Room games.
- Sound as the only feedback; if sound is added it must be off by default and respect the phone's silent mode.
- Adding a game that needs a new library. Prefer plain React and CSS.

## 9. Mini table tennis: design decisions

Built from the owner's PDF briefs (2026-11-28). The first version was a flat 2D arcade game; the second PDF ("Hybrid Gameplay, Top-Down Camera, Authentic Table Tennis Mechanics") replaced it. Short log of the choices:

- **Three layers, three files.** `physics.ts` moves the ball in 3D (x across, y along the table, z up, metres) and only reports events (bounce on a half, ball lost). `rules.ts` (`RallyRules`) decides what the events mean: legal serve, one bounce per return, fault, and who scores. `game.ts` (the match state machine) owns the clock and applies each verdict once. Rendering (`render.ts`) only reads a `View`.
- **Real table sizes.** 2.74 m by 1.525 m, no net, 40 mm ball (drawn about 2.3 times larger so it can be seen). Time runs about half as fast as real, so a ball's arc has the real low flat shape but is readable on a phone.
- **Fixed-step physics** (`PHYSICS.step`, 1/120 s): gravity, air drag, table bounce loss, top/back spin (dip and kick) and side spin (curve). A long freeze (hidden tab) is cut short (`maxSteps`), never replayed. Tests check the same flight at different frame rates.
- **Camera and height.** The camera looks straight down at the table (owner's request, 2026-11-29, replacing the slanted view), so the two halves are mirror images: the table is centred, both ends and both bats have the same room, and there is no net at all: only a very faint dashed middle line shows where the two halves meet. A ball's height shows as a shadow that stays on the table while the ball lifts off it and grows. `project` and `unproject` in `render.ts` convert between table metres and the picture; the touch layer uses `unproject`, so a finger lands on the table spot under it. Practice also shows a landing marker.
- **A real bat that goes anywhere on its own half.** The bat follows the finger across the whole of its own half, up to the middle line (`PADDLE.forwardReach`) and a little behind the end line (`backReach`); it is eased so it moves smoothly (`follow`, `followD`). It is drawn like a real bat: a round blade with red forehand or black backhand rubber (pimples, sheen, a sponge band), wooden edge wrapped in tape in the player's colour, and a flared wooden handle with grip grooves; it turns toward the ball's side (edge-on in between), leans into a sideways sweep, and a fast stroke leaves a tapered swoosh. A ball that has already bounced behind the bat cannot be hit: step back to meet it.
- **The stroke makes the shot, no shot buttons.** A fast forward swing gives pace and topspin; a slow or backward-moving bat slides under the ball for backspin (a push); a sideways sweep or catching the ball off-centre gives sidespin; a ball struck high is hit flat (a smash, less spin). The offset from the blade centre sets the angle. A planner searches the launch lift so the ball lands in play; a player eases off if a fast low ball cannot stay on the table, and only an all-out smash is left to fly long.
- **Spin you can see and feel.** The ball's marking rolls with its spin and each shot names its spin (Topspin, Backspin, Sidespin with an arrow). The path curves in the air (Magnus). On the bounce topspin shoots on and stays low, backspin brakes hard and lifts, and sidespin throws the ball sideways by more than a metre per second; an arrow at the bounce shows the kick. The computer swaps a stroke that would miss the table for a plain one.
- **Computer strokes.** A computer player has no finger: it chooses a stroke (a push on low balls with probability `push`, otherwise a drive) and shows it as a short swing.
- **Rules (`rules.ts`, `scoring.ts`).** First to 11 (or 5, 7, 21), win by two; serve changes every two points and every point at 10-10; best of 3 (default) or 5. A point is awarded exactly once (the judge goes quiet after a verdict; tested, and a mutation check showed the tests fail when it is broken).
- **Assisted serve.** A person taps (or rests a thumb for about a second) to start the toss; the ball rises at least 16 cm and is struck on the way down. The assisted serve is always legal. The computer serves by itself.
- **Touch ownership:** in a 2 Players match a finger takes the paddle of the half it lands in and keeps it until it lifts or the touch is cancelled, so fingers cannot cross over or fight. Pause, a hidden tab or a lost window releases every finger.
- **AI levels differ in reaction delay, movement speed, aiming error, mistake chance, placement and aggression (`drive`)**, never only in ball speed. A test plays the levels against each other and a stronger level must beat a weaker one.
- **Every tuning number is in `pingpong/config.ts`.** Change there, not in the engine.
- **Intentional simplifications:** no doubles, no end change between games, spin comes from how the bat moves (no separate spin control), no arm or body is drawn, the bat is seen from above as a flat blade, the table edge is not collision-simulated. AI, practice and statistics were "later options" in the brief; they are kept from the first version.
- **Not built (kept out on purpose):** online play, accounts, leaderboards, coins, cosmetics, tournaments, replay.

## 10. Brain Gym games: design decisions

Built 2026-11-29 (owner asked for Streak run, Weak spot boss, True or false blitz and Fill the gap).

- **One shared screen, four games.** `brain/items.ts` turns the student's own questions and glossary into `Item`s (a prompt, options, the right index, the explanation) and has no React. `brain/run.ts` is the round's rules (streak, boss, counted round) as pure functions. `brain/Round.tsx` shows one item at a time with instant feedback and the explanation; `Streak.tsx`, `Boss.tsx`, `Blitz.tsx` and `Gap.tsx` only choose the items and the rules. `Gate.tsx` loads the data (`useBrainData`) and shows loading, an error with Try again, "Not enough to play yet" with what is missing, and a short how-to with Start.
- **Data.** Only single best answer and single choice questions are used as multiple choice. Fill in the blank questions and explanations with glossary terms make gaps. Past results for the boss come from `attempts.facts` through `byArea` (subject and chapter).
- **Not counted as study yet.** A finished round calls `onFinish` and keeps a best score on the phone (`learivo.brain.<game>`), but it does not write attempts, study time or the streak, so Insights and Progress are never changed by a game. Counting rounds as study (see section 7) is a later, separate decision.
- **No pressure.** No timers; wrong answers just show the right one and why.
