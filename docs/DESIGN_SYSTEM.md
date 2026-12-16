# Learivo design system and theme architecture

Code lives in `src/ui-kit/themes/` and `src/ui-kit/`. The Design Lab (`src/App.tsx`) shows every core component in the active theme.

## Principles

1. Components use semantic tokens only, never raw colours.
2. A theme is data plus a few visual slots. It is not a colour swap.
3. Accessibility is enforced by tests, not by review alone.
4. Motion has a purpose, respects `prefers-reduced-motion`, and can be turned off with Low effects.
5. Mobile is designed first: 44px minimum touch targets, thumb-reach navigation.

## Token layers

| Layer             | Examples                                                                                                                                           | Where                               |
| ----------------- | -------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------- |
| Colour tokens     | `bg`, `surface1-3`, `text`, `textMuted`, `accent`, `accentContrast`, `border`, `borderStrong`, `focus`, `success`, `warning`, `danger`, `chart1-4` | `ThemeTokenSet.colors`              |
| Style tokens      | fonts, radii, shadows, button shadows, surface texture, page background, progress-ring cap and glow, motion durations and easing                   | `ThemeTokenSet.style`               |
| Component classes | `.lv-card`, `.lv-btn-*`, `.lv-input` in `src/styles/`                                                                                              | combine tokens into component looks |

Tokens compile to CSS custom properties named `--lv-<kebab-name>` under `[data-theme="<id>"][data-mode="<mode>"]` (see `src/ui-kit/themes/css.ts`). Tailwind utilities such as `bg-surface-1`, `text-muted` and `rounded-card` map to those variables in `src/styles/`.

## Theme registry

`src/ui-kit/themes/registry.ts` lists every theme. Adding a theme:

1. Create `src/ui-kit/themes/<id>/tokens.ts` exporting a `ThemeDefinition` (at least one mode).
2. Add the id to `ThemeId` in `src/ui-kit/themes/types.ts`.
3. Register it in `registry.ts`.
4. Add its slots (background, loader, empty-state art) in `src/ui-kit/themes/slots.tsx`.
5. Run `pnpm test`. The contrast and key-consistency tests cover the new theme automatically.

A mode a theme does not support falls back to its default mode (Space is dark only).

## Slots (structural differences)

| Slot            | Default                               | Forest                        | Space                          |
| --------------- | ------------------------------------- | ----------------------------- | ------------------------------ |
| Background      | gradient mesh (page background token) | tree line and drifting leaves | starfield, orbit rings, planet |
| Loader          | spinning ring                         | swaying sprout                | orbiting node                  |
| Empty-state art | card with check                       | sprout                        | planet with ring               |

The per-theme empty-state art is the fallback. The common empty and error screens use the shared scenes in `src/ui-kit/illustrations/Scenes.tsx` (questions, caught up, insights, search, saved, exams, cards, error). They are drawn only with `var(--lv-*)` colours, so they recolour in every theme, are `aria-hidden`, and are passed to `EmptyState` through its `art` prop.

## The three themes

|                       | Default              | Forest                                           | Space                       |
| --------------------- | -------------------- | ------------------------------------------------ | --------------------------- |
| Modes                 | light, dark          | light (parchment), dark (night forest)           | dark only                   |
| Headings and body     | Inter                | Fraunces (serif) and Nunito Sans                 | Space Grotesk               |
| Numbers               | JetBrains Mono       | JetBrains Mono                                   | JetBrains Mono              |
| Radii (control, card) | 10px, 16px           | 14px, 22px                                       | 8px, 14px                   |
| Depth                 | soft layered shadows | hard offset shadow plus soft shadow, paper grain | luminous 1px edges and glow |
| Progress ring         | round cap            | round cap                                        | flat cap with glow          |
| Motion                | 120ms and 220ms      | 160ms and 320ms (slower, organic)                | 100ms and 200ms (snappy)    |

Fonts are self-hosted Latin-only variable files in `src/ui-kit/themes/fonts/` (loaded by `fonts.css`), so they work offline and call no third-party server. Bangla text falls back to the system font.

## Accessibility rules (enforced in `src/ui-kit/themes/themes.test.ts`)

For every theme and mode:

- Body text at least 4.5:1 on bg and all three surfaces.
- Muted text at least 4.5:1 on bg, surface1 and surface2.
- Text on accent at least 4.5:1; accent at least 3:1 on bg and surface1.
- Control borders and focus ring at least 3:1.
- Status colours at least 4.5:1 as text on surface1; chart colours at least 3:1.

Also: visible focus ring on all interactive elements, labelled inputs with linked hints and errors, `role="progressbar"` with values, and 44px touch targets.

Also checked in a real browser by `pnpm a11y` and `pnpm design` (axe, tap targets, focus return). Not verified: screen-reader behaviour and contrast of text placed on gradient or textured backgrounds.

## Brand

- Mark: an L whose upright stroke is a notched bookmark ribbon, with a node dot suggesting a learning path. Code-generated SVG in `src/ui-kit/brand/Logo.tsx` and `public/favicon.svg`.
- Icons: a small custom stroke icon set in `src/ui-kit/icons/icons.tsx` (stroke width adjustable per theme with `--lv-icon-stroke`).
- Brand files: `public/favicon.svg`, app icons (`icon-192`, `icon-512`, `icon-maskable-512`, `apple-touch-icon`), `public/brand/` (mark, lockup, 240 px logo), `public/social/og-default.png` and `docs/brand/github-social-preview.png`. They are built by `scripts/brand.mjs`; do not edit them by hand.
- Art direction for any new picture: flat shapes, 1.75 px round-cap line, theme colours only, no gradients (except the icon tile), no text, people, photos or clinical imagery.

## Persistence

Theme and mode are stored in `localStorage` (`learivo.theme`, `learivo.mode`) and applied before first paint by `public/theme-init.js`. The choice is not saved to the account.

## The Glass theme

Glass is the default theme for a device that has not chosen one. It is frosted panels over a softly lit scene, in light and dark.

- **Tokens** (`src/ui-kit/themes/glass/tokens.ts`) are opaque colours. They are what the contrast tests check and what the browser falls back to.
- **Look** (`src/styles/glass.css`) makes cards, the bottom bar, dialogs and menus translucent with a backdrop blur, a bright upper edge and a sheen. Only `[data-theme="glass"]` is affected.
- **Scene** is the theme's Background slot: three slow light pools, a vignette and film grain, all drawn with gradients in code. No picture files, no cost, nothing to download.
- **Fallbacks**: no backdrop-filter support, the Low effects switch and reduced transparency give plain opaque panels; reduced motion stops the drifting light.
- **Limit**: it is built from gradients, not photographs. If you want a real photograph behind the glass, add one picture per mode and say so; the scene slot is the one place to change.
- **Checked**: `pnpm design` (axe contrast and tap targets at 360 px) passes for Glass light and dark. Real phones have not been tried.

## Home greeting

The top of Home says "Good morning / afternoon / evening, Name" (5 to 11, 12 to 16, 17 to 21; "Up late" from 22 to 4), today's date, the profile avatar and one line from the real streak and goal. The name comes from the student's profile (first word); with no name it is just the greeting. The profile is loaded once and shared by the account menu and Home (`ProfileProvider`).

## Settings screen

Settings is a screen (`#/settings`), not a stack of dialogs. The avatar menu has only Settings, User guide and Sign out. The screen is a profile card plus grouped rows: Account (Profile and email, Password and account), Look and feel (Appearance), Study (Revision, Notifications, AI connection), Your data (Back up and restore, Storage and clearing), Help (User guide, Report a problem, Send feedback), then Sign out. Rows open a short page (`#/settings/profile`, `password`, `appearance`, `study`, `notifications`) with a Back button, or a dialog for the bigger tools. To add a setting, add a row to the right group in `src/account/SettingsScreen.tsx`.

## Screen headers and the starter page

Every main screen (Study, Practice, Review, Progress, Questions, Settings) opens with `PageHeader`: one h1, one line of help, one action on the right. On a phone the Home greeting hides its avatar chip (the top bar already shows it) so the name and date fit in two lines. The starter Home page (no questions yet) holds only what a new student can act on: greeting, the three first actions, the features shelf and the three-step guide. It no longer shows empty counters or an empty daily goal.

## Review hub

Review opens on today's revision: one card with the number of cards to revise (questions due plus flashcards due) and a Start revision button, or "You are caught up" with a link to Practice. Under it the tools are in two groups, Revise (Due now, Mistakes, Flashcards) and Your library (Notes, Bookmarks, Glossary). `Tile` takes a `hue` (accent, success, warning, danger) so the icons are told apart by colour. Code: `ReviewHub.tsx`.

## Progress screen

Progress sections are pills (Overview, Subjects, Exams, Study time, Achievements). Overview opens with the accuracy ring and a row of four totals (answered, sessions, day streak, study time), then three labelled groups: Where you stand (readiness, strongest and weakest subject with a bar), How you study (why you lose marks, how sure you are) and Over time (12-week activity, 30-day accuracy). The group labels are the h2s; the cards inside are h3.

## Theme gallery

Settings, Appearance shows each theme as a large card: name, description and an "In use" or "Use <theme>" button on the left; on the right a swipeable strip of four real screenshots (Home, Practice, Review, Progress) with a caption and dots. The pictures follow the chosen mode (a dark-only theme always shows dark). They live in `public/themes/<theme>-<mode>-<screen>.webp` (about 12 KB each, loaded only when the page is open) and are made by `pnpm theme-shots`, which drives the app in a browser with sample data (needs Python with Pillow). Run it after changing a theme's look; a unit test fails if a picture is missing. To add a theme: add it to the registry, add its combos to `scripts/theme-shots.mjs`, and run the script. The small row of theme buttons (`ThemeSwitcher` without `variant="gallery"`) is still used in the landing page and small menus.

## Theme scenes

Forest, Default and Space have a full-screen scene behind the app, drawn in code (SVG, no pictures, no filters), in the spirit of quiet, minimal games: realistic shapes and light, calm flat colour. Forest is a misty pine valley at sunrise (light) or under the moon with fireflies (dark); Default is alpine peaks at dawn or at night; Space is a ringed planet lit from one side with a nebula and three depths of stars. Glass keeps its drifting light pools and AMOLED stays pure black.

How it looks real: ridges are fractal (midpoint displacement), not triangles; trees are tiered, drooping, leaning pines; far layers are paler (haze), near layers darker; mist banks lie between layers and drift; one light source touches the edges that face it, with a few slow rays. Code: `src/ui-kit/themes/scenes/` (`geometry.ts` makes shapes from seeds, `specs.ts` holds the colours and layers per theme and mode, `Scene.tsx` draws them). Motion (`src/styles/scenes.css`) is slow drift, breathing light and twinkle; reduced motion and Low effects stop it, and Low effects keeps the still picture.

Rule: text must stay readable over the scene. `themes.test.ts` checks every scene colour against the theme's text and muted text (4.5:1, or 3:1 for the bottom strip behind the navigation bar). Over a scene, cards and the navigation bar are 84% solid with a light blur so the picture shows faintly; plain surfaces stay opaque. To add a scene: add a spec for the theme and mode in `specs.ts`; the test and `pnpm theme-shots` pick it up.

## Falling leaves and themed buttons

**Leaves (Forest).** A canvas over the page, under the navigation bar, that ignores touches and is hidden from screen readers (`src/ui-kit/themes/scenes/leaves/`). Eight leaves on a phone, fourteen on a wide screen, in three shapes (five-lobed maple, toothed birch, lobed oak) with veins and light and shade, in autumn colours for light and dark. They fall by simple physics, not by a fixed path: air pushes on a tilted leaf at right angles to its surface, so it slides sideways, swings back past level, and flutters; wind (a steady drift, slow swells, now and then a gust) carries it along; small turbulence keeps every leaf different; it rolls over its length (drawn as narrowing and widening) and one face is a little darker. `physics.ts` holds the model (pure functions, tested in `physics.test.ts`: it falls at a gentle speed, flutters both ways, drifts with the wind, is repeatable and stays finite). Leaves stop when the tab is hidden, with reduced motion, and with Low effects.

**Buttons.** `src/styles/theme-buttons.css`: Forest buttons have leaf corners (opposite corners round and sharp), a moss surface with a lit top edge, and press down; the secondary one looks like parchment. Space buttons have a lit edge and a cyan glow. Default buttons are slightly raised with a fine highlight. Colours still come from the theme tokens, so contrast is unchanged; Glass and AMOLED keep their own.

## Forest redesign (morning forest and deep woodland)

Only the look changed; layouts, components and navigation are the same.

- Palette (tokens in `themes/forest/tokens.ts`): light is ivory and sage (#F1F5EC, #E4EDDF, white cards); dark is deep evergreen (#101F17, #1A3325, cards #203B2B, accent #80B88A). The light accent is a slightly deeper green (#27704F) than the brand green so green text on tinted chips stays readable (design audit).
- Background: the pine-valley scene is recoloured to sage and evergreen. `scenes/Foliage.tsx` adds leafy branches in the top corners and one at the side, made from numbers (`scenes/foliage.ts`, seeded). On Questions, Practice, PDF and Study the foliage fades to 45% so reading stays clean. Foliage colours are checked for text contrast in `themes.test.ts`.
- Cards are 94% solid (almost no glass); borders are soft green.
- Buttons: primary is a green gradient with a lit top edge, secondary is sage, ghost is plain, danger stays red. All use pill corners, a restrained shadow and a press-down state.
- Low effects and reduced motion keep the scene but drop the textures and falling leaves.

## Forest, faded look and leaves switch

- Buttons (`styles/theme-buttons.css`): primary is a green gradient pill with a faint leaf pattern on the right and a lit top edge (deeper green with white text in dark mode); secondary is pale sage with dark text; ghost is green text; danger is a filled red. Hover lifts, press sinks.
- Cards and bars are faded: a soft sage-to-white wash, a light green edge, about 86% opaque so the forest shows through. Colours of the scene stay contrast-checked.
- Foliage now also sits at the bottom corners (behind the navigation bar).
- Settings, Appearance has a "Falling leaves" switch when Forest is chosen. It is saved in the browser (`learivo.leaves`), sets `data-leaves` on the page, and stops the falling-leaves canvas. Default is on.

## Forest blending (like the reference)

- Cards (not menus or dialogs) are translucent, softly blurred, with a soft halo so their edges melt into the forest. The Home greeting (`lv-card-bare`) has no box at all; its words sit on the forest.
- Buttons stay solid and full forest green (no fading); only the boxes around them blend.
- Optional real photo background: put `forest-bg-light.webp` and `forest-bg-dark.webp` in `public/themes/` (portrait, about 1080 x 1920, under 200 KB). `ForestPhoto` shows them only once loaded, under a veil that keeps text readable (stronger on reading pages). Without the files the drawn scene stays. Photo contrast cannot be unit-tested, so pick soft, low-contrast pictures.

## Forest audit (all screens, both modes, phone, tablet, desktop)

Checked 13 screens and the add-questions dialog in light and dark at 390, 820 and 1366 px. Changes from the audit:

- The falling-leaves canvas now sits behind the content (z-index 5, content is 10), so leaves never cover text; they show through the translucent cards and in the gaps.
- Dark-mode secondary buttons are a little dimmer so they no longer glare.

## Forest photo backgrounds (added)

`public/themes/forest-bg-light.webp` (misty green forest, 1000x1500) and `forest-bg-dark.webp` (sunset woodland, 900x1599) are now in the repo and used as the Forest background under a veil (light 22-38%, dark 22-38%; reading pages 50-62%). On landscape screens the app first looks for `forest-bg-light-wide.webp` / `forest-bg-dark-wide.webp` (for example 1920x1080); if they do not exist it uses the portrait picture anchored low, so trees fill the screen. Wide pictures are optional.

## Forest photo sizes

`ForestPhoto` picks by screen shape, falling back to the phone picture: `forest-bg-{light,dark}.webp` (phone, about 9:16), `-tablet.webp` (about 3:4, for near-square screens) and `-wide.webp` (16:9, laptops and desktops). Each should be a remake of the same scene at that shape, not a crop. This replaces the earlier note that only `-wide` was looked for.

## Forest pictures (all sizes) and button texture

All six Forest backgrounds are in `public/themes/`: phone (`forest-bg-{light,dark}.webp`), tablet (`-tablet.webp`, 1086x1448) and wide (`-wide.webp`, 1672x941). The drawn corner foliage is hidden when a picture is showing (the pictures have their own leaves); it is still the fallback if a picture cannot load. Primary buttons tile `forest-button-texture.webp` (white leaves at about 30% opacity) over the green gradient. A transparent corner-branch PNG was supplied but is not used yet because the pictures already frame the corners.

## Forest scene: the living background (layers + WebGL)

`scenes/forest/ForestScene.tsx` is the Forest background. The owner's layered pictures (phone set, light and dark; originals in `assets-src/forest/phone/`) are cut into transparent WebP layers by `scripts/forest-layers.py` (magenta backgrounds keyed and de-spilled, black backgrounds turned into alpha by brightness) and land in `public/themes/forest/<mode>/`: `plate`, `clouds`, `fog-far`, `fog-near`, `river`, `rays` (light), branches and plants, plus `flat.webp`, the whole scene at rest.

- **Motion Off (default):** only `flat.webp` is shown. Nothing else is downloaded.
- **Subtle / Full:** a WebGL canvas (`engine.ts`) draws every layer over the flat picture. Three layered sets exist: **phone** (portrait, 756x1344, `public/themes/forest/<mode>/`) for screens up to 0.65 wide over high, **tablet** (portrait 3:4, 864x1152, `public/themes/forest/<mode>-tablet/`) for 0.65 to 1.15 (tablets held upright and near-square windows), and **wide** (landscape, 1344x756, `public/themes/forest/<mode>-wide/`) for screens wider than 1.15:1 (laptops, tablets sideways). Every screen shape is animated: `shapeFor()` in `config.ts` picks the set nearest the screen (the boundaries are the geometric means of the sets' shapes, so cropping is about equal either way) and re-picks on resize, rotate or fold. When the screen is shorter than the picture, `FOCUS_Y` decides which part stays (light centre, dark 80% down so the river and waterfall stay in view; `scene.css` matches it for the flat picture). Turning a screen between upright and sideways rebuilds the scene with the other set. `config.ts` has one config per layout and mode (anchors and reaches measured from the pictures; `kx` scales sideways speeds so they look equally fast on the wider picture; birds, butterflies and the waterfall rectangle are per layout). The shaders are written for the phone shape and `tune()` in `shaders.ts` fills in the picture shape, so the sun glow, rays, bending and the size of ripples and streaks stay right on the wide picture.
- **Wind (`wind.ts`):** one wind for the whole scene, a pure function of time: breeze, slow swells, and a gust about every 57 s. Branches and plants are damped springs (frequency 0.5 to 1.25 Hz, damping 0.16 to 0.22, so they overshoot and ring) pushed by air drag (wind speed squared). A gust reaches each part a moment later (left to right). A faster second spring adds leaf wobble; a small shader flutter adds shimmer. Falling leaves read the same wind, so a gust that bends a branch also carries leaves.
- **Bending:** each layer is a grid of points; points move in proportion to their distance from where the layer is fixed squared (a lever), so roots stay put and tips swing on a slight arc.
- **Water:** ripples travel towards the viewer (stronger near the bottom), sparkles run as short dashes, and in the dark scene the waterfall region has falling streaks and a pulse of spray. The cut-out mask stays still, so shores never move.
- **Sky:** clouds slide on a mirrored loop (no seam), far mist breathes, near mist rolls over the water (Full adds a second band the other way), the sun glow breathes, light rays turn slowly about the sun.
- **Full only:** fireflies (dark) or pollen (light) drift on the wind, and layers shift a little with phone tilt or the pointer (parallax; layers are drawn 5% larger so no edge shows).
- **Quiet pages** (Questions, Practice, PDF, Study): motion is halved and the veil is stronger.
- **No device limits:** there are no reduced-motion, Low-effects, Data Saver, RAM or CPU limits. Canvas resolution is capped (1.5x, and about 0.9 million pixels) and it pauses when the tab is hidden. If WebGL is missing or lost, the flat picture stays.

**Settings, Appearance:** "Background motion" Off (default) / Subtle / Full, saved as `learivo.motion`, mirrored on the page as `data-motion`. Off also stops falling leaves.

**Limits:** the pictures were sent through chat as 756x1344 JPEGs, so layers are softer than a PNG upload would be. The dark `waterfall` upload does not line up with the dark plate, so it is not used; the waterfall is animated inside the `river` layer instead. The wide set (also sent through chat, 1344x756) is wired in: light has two branches and two plant clumps, dark has one branch, plants, a river with the waterfall and a sunset; the wide light mist is drawn lighter (0.55 and 0.5) to keep the trees visible. The tablet set (sent through chat, 864x1152) has light with two branches and two plant clumps and dark with one branch, plants and the river with the waterfall; its dark `waterfall` upload is unused too. The old still `forest-bg-*-tablet.webp` pictures are no longer used by the animated scene. `scripts/forest-layers.py` now takes the colour of edge pixels from the nearest solid pixel, which removes most of the pink fringe the magenta background left on thin leaves (all three sets were regenerated).

**Performance:** measured only in headless Chromium with software GL (no GPU), which is far slower than a phone GPU and says nothing about real frame rates; not yet tested on a real phone.

### Forest extras: buttons, decorations and creatures

Pictures from the owner (originals in `assets-src/forest/extras/`, cut by `python3 scripts/forest-layers.py --extras` into `public/themes/forest/extras/`). Styles are in `src/styles/forest-extras.css`; everything that moves runs only when Background motion is not Off.

- **Main buttons:** new leaf tile (light and dark) on the green. With motion on, a sheen sweeps across on hover, focus and press. Pressing also makes vines sprout from both ends (`data-bloom`, about 1.2 s, clipped inside the button) and throws 7 leaves (`scenes/forest/buttonFx.ts`): launched up, then gravity, air drag, the shared wind and spin act on each, sampled into keyframes and played with the Web Animations API.
- **Progress bars:** filled with flowing green (seamless tile that slides).
- **Loading spinner:** a leaf that tumbles. It always moves, even with motion Off, because a still spinner looks broken.
- **Home main card:** a vine in its top-left corner that sways gently (`lv-vine-corner`).
- **Falling leaves:** the owner's 8 leaves (`leaves/atlas.ts`) replace the drawn ones once loaded (dimmed a little in the dark scene).
- **Birds and butterflies (Full):** birds cross the sky every 14 to 36 s (four wing poses, drift with the wind); two butterflies wander over the flowers in the light scene.
- **Cards:** panels are more see-through (about 64% fill instead of 82% / 76%) with a smaller halo, so the picture shows through.
- Not used: `fireflies-glow` (the engine draws the same glow in code).

### Forest sound and settings

- The Forest card in Settings → Appearance has a **Settings** button beside "Use Forest". It opens an inline panel: Animation (on/off, Calm or Full), Falling leaves (on/off) and Sound effects (on/off, then sliders Volume, Nature, Wildlife and Buttons). The old separate "Background motion" and "Falling leaves" cards were removed. Choices are kept in `learivo.motion`, `learivo.leaves` and `learivo.sound` (JSON).
- Code: `src/ui-kit/themes/sound/`. `soundSettings.ts` (saved choices), `soundLogic.ts` (pure decisions: wind to loudness and pitch, which bird, volume curve, which sound a control makes; unit tested), `voices.ts` (one-shot sounds: birds, button sounds, wind chime), `ambience.ts` (wind, water, rustle, crickets, bubbles, birds, scheduled 1.5 s ahead), `soundEngine.ts` (the AudioContext, mixer with limiter and one outdoor reverb, pause on hidden tab, tap sounds, recordings loader), `ForestSound.tsx` (mounted in the Forest background so it exists only in Forest).
- The wind sound reads the same `windSpeed`/`gustAt`/`turbulence` as the picture, shifted to audio time, so a gust that bends the branches is also heard rising. A bird that crosses the picture sends `lv:bird`, and the sound calls a few times while it moves from one ear to the other.
- Browsers only allow sound after a tap: switching sound on is a tap; after a reload the first tap wakes it. Nothing plays in the background and the audio device is released when sound is switched off.
- Checked by an offline render of the synth in Chromium (no clipping, peak 0.47 with button sounds, gust about 5 dB above a lull) and by running the app with sound on. Not heard on a real phone: levels are set by measurement and need the owner's ears.
- Sound levels were raised after the first version was not heard on a phone speaker: speakers play almost nothing below about 300 Hz and are quiet, so wind and water sit higher in pitch, low notes (owl, dove, button pops) carry a second tone an octave up, and each group has a louder trim. Measured through a 320 Hz high-pass (a phone-speaker model): about -22 to -28 dBFS bed, peak 0.5. The Forest settings panel has a **Test sound** button (a chime and a bird) that says so when the browser is still holding the sound back; every tap retries until the audio runs.

### Forest offline download

The app files are installed by the service worker (`public/sw.js`, list in `asset-manifest.json`), so every screen opens offline. Forest's pictures (about 4 MB: three layer sets in light and dark, the extras and the button texture) are left out of that install on purpose and offered as an optional download.

- Build: `forestOffline()` in `vite.config.ts` writes `/forest-offline.json` (also served by the dev server) from `buildForestManifest()` in `src/ui-kit/themes/offline/manifest.ts`: every file under `public/themes/forest/` plus `themes/forest-button-texture.webp`, each with size and a 10-digit SHA-1 hash, and a version. New or changed Forest pictures are included automatically; nothing needs listing by hand.
- App: `src/ui-kit/themes/offline/forestOffline.ts` saves each file in the Cache Storage cache `lv-theme-forest` under `<url>?v=<hash>` (4 at a time, skipping what is already saved, rejecting an HTML answer for a picture, asking the browser to keep the files with `storage.persist()`), and reports `idle / downloading / ready / update / error / unsupported` through `useForestOffline()`. A stopped or dropped download keeps what it saved and continues. `ForestOfflineSync` (mounted with the Forest background) quietly fetches only changed pictures at app start if the student saved Forest before.
- Service worker: reads `lv-theme-forest` as well as the build caches (the clean-up of old builds never touches it), so saved pictures load with no connection. `/forest-offline.json` is never cached (`_headers`: no-cache).
- Screen: Forest settings > Use offline: Download for offline (disabled with a note when there is no internet), progress bar, Cancel, Update / Continue download, Remove download.
- Limits: the files are not saved until the student asks (data use); the browser may still clear them if the phone runs very low on space (the screen then shows Update / Download again); sound is synthesized on the device and needs no files, optional recordings in `public/themes/forest/sound/` are included if present.
