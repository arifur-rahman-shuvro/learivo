# Claude's independent creative recommendations (design direction)

## 1. Overall direction: "calm clinic, warm paper"

The website already has a calm, editorial look. The app should feel like the same product, but richer. Learivo is used for long sessions, often at night, on a phone. So: low-glare surfaces, one confident accent per theme, soft depth, and motion that confirms what you did rather than decorating.

## 2. Biggest wins first (why)

1. **Port the website's tokens** (14 colours, radii, shadows, page gradients, fonts, motion timings) so the app matches the site and every theme looks designed, not generated from one seed colour. Cheapest change with the largest effect.
2. **Fonts**: Inter / Fraunces / Nunito Sans / Space Grotesk per theme, Bengali from the phone font. Typography carries most of the premium feel.
3. **One surface language**: a page background (the website's soft radial gradients), flat cards with a hairline border and one layered shadow, section headers, stat tiles, and the progress ring with round caps (the website's ring style). Used everywhere, so screens stop looking like stacked list tiles.
4. **Motion with meaning**: page fade-through, card press scale, answer correct/wrong feedback, progress ring fill, streak count-up. 120 / 220 ms with the website's easing curve. Respects the phone's "remove animations" setting.
5. **Illustration where it helps**: empty states, sign-in hero, achievements, section headers on Home. About 12 pre-rendered 3D objects (glass, clay and paper materials) in neutral light, tinted per theme at runtime (one image, four themes). No 3D engine on the phone.

## 3. Illustration concepts

Objects that fit a medical question bank without clichés: a stack of index cards, an hourglass, a bookmarked book, a flask, a trophy cup, a lock (app lock), a cloud with a check (sync), a target. Soft clay with a glass accent. Rendered in Blender (Cycles CPU, 1024 px, transparent background), compressed to WebP, kept small (aim under 40 KB each).

## 4. Animation language

Short, calm, ease-out. Enter: 8 px rise + fade, 220 ms, 40 ms stagger (max 6 items). Press: scale 0.98, 120 ms. Numbers count up once. Nothing loops except the focus timer ring and game canvases. Reduced-motion switches everything to a plain fade.

## 5. Theme ideas

Keep Default, Forest, Space, AMOLED exactly as identities (colours from the website). The brief lists Midnight, Aurora, Ocean, Sunset, Minimal and Paper. I recommend **not** adding all of them: each theme doubles the testing and the website has only four. Recommendation: keep the four now; if wanted later, add **Paper** (warm light, serif headings) as one extra, designed after the rest is stable.

## 6. Free techniques worth using

Procedural noise grain baked into a tiny tiled PNG for paper texture; Blender "shader on a plane" to bake soft gradient backgrounds; `ColorFiltered` tinting of neutral renders; SVG for icons with a consistent 2 px stroke; screenshots from CI to review every screen in every theme.

## 7. Performance rules

No live `BackdropFilter` on lists or during scroll (glass only on a few static headers). Images decoded at display size, WebP, `cacheWidth`. No full-screen animated backgrounds. Games keep their own lean painters.

## 8. Unconventional touches

- The progress ring doubles as the brand mark (home, splash, loading).
- A subtle time-of-day tint of the page background (warmer after sunset) from the phone clock, no data needed. Optional, off in AMOLED.

## 9. Mistakes to avoid

Glass everywhere, five fonts on one screen, a different icon set per screen, animating long lists, hard-coded colours in screens, changing text content or flows while restyling.

## 10. Where I disagree with the brief (improving the plan)

- **Figma / Rive / Lottie**: not used (reason in TOOLS.md). The code token file is the editable design source.
- **Eight themes**: four now (see 5).
- **Release APK in the final step**: signing keys and store steps are separate and owner-controlled; I will deliver the test APK from CI as before.
- **Theme picker**: the app has no way to change or save the theme today. The website has one. I will add a small Appearance section (theme + light/dark/system, saved on the phone only). It is an existing website feature, not a new product feature; tell me if you do not want it.

## 11. Implementation strategy

Small CI-checked steps, each pushed to `android/phase1-foundation`: tokens + fonts, surfaces + shell, then screens by area, then illustrations and motion, then tablet and polish. After every step the screenshots in `docs/android/screenshots/` are re-rendered and inspected. All existing tests stay green; behaviour is not touched.
