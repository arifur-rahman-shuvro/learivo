# Android design system (as built)

Source of truth: the website's `src/ui-kit/themes/*/tokens.ts`. `scripts/android-fixtures.mjs` writes
`mobile/lib/app/theme_tokens.g.dart` from it, and CI fails if the generated file is out of date.

## Themes

Default and Forest have light and dark. Space and AMOLED are dark only (as on the website). The choice (theme +
System/Light/Dark) is set in Account > Appearance and saved on the phone only (shared_preferences), loaded before the first frame.

## Tokens (per theme and mode)

bg, surface1-3, text, textMuted, accent, accentContrast, border, borderStrong, focus, success, warning, danger,
chart1-4, radiusControl, radiusCard, heading/body/mono font family, motion 120 and 220 ms, ring cap round or flat.
Screens read them with `context.tokens`; `buildTheme()` maps them to a Material ColorScheme and component themes
(cards, inputs, buttons, chips, dialogs, sheets, nav bar, progress, floating button, page transitions).

## Shared pieces (`mobile/lib/app/`)

- `page_glow.dart`: page background (Default two soft glows, Forest gold and green, Space stars, AMOLED none). No blur, painted once.
- `widgets/progress_ring.dart`: animated ring (Home, Progress, Focus). Instant when the phone has animations off.
- `widgets/empty_state.dart`: drawn pictures for empty Study, Notes, Progress, Cards, Glossary, Books.
- `widgets/icon_badge.dart`: accent tile behind list icons (Home, Games).
- Shell: bottom bar on phones; side rail from 720 px wide, tab content capped at 720 px.

## Rules

No hard-coded colours in screens (game playfields excepted on purpose). No live blur. Fonts: Latin only, Bengali comes from the phone.
