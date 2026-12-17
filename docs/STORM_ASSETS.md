# Storm asset prompts

Theme: **Storm**, dark only (no light mode), a dark aesthetic sea-coast thunderstorm. Same method as Forest: one finished BASE picture per size, then one prompt per layer using that base as the reference.

Send the files in chat (or upload to `assets-src/storm/<size>/`). File name: `dark-{size}-{layer}.png`, e.g. `dark-phone-sea.png`. Only 10 layers per size, 30 in all, plus 5 extras.

**Not pictures** (drawn by the app in code): rain, rain running down the glass, lightning bolts and flash, wave shimmer, lamp turning, ripples on buttons, sound.

## Order

1. `dark-phone-base.png`. Check it, tell me if the look is wrong before anything else.
2. Phone layers (10 files).
3. Wide base + layers, then tablet base + layers (same prompts, only the size line changes).

## Step 1: base picture

### `dark-phone-base.png`

Size: 1080x1920 | opaque

```
Create a PNG of exactly 1080x1920 px (9:16 portrait): a stormy night on a rugged sea coast: huge dark indigo storm clouds with faint inner lightning glow, a deep navy sea with thin silver-white wave crests, a black rocky cliff on the right with a slim lighthouse (warm yellow lamp, faint beam), a wind-bent pine branch hanging at the top-left, windswept grass in the bottom foreground, wet glistening rocks. Dark aesthetic: a restrained palette of ink-black navy, deep indigo and cold teal-silver, with ONE warm yellow accent (the lighthouse lamp). Stylised painterly look in the spirit of a moody lo-fi anime night, soft film grain, clean silhouettes, simple shapes, lots of dark negative space, no clutter, no people, no boats, no text. Composition: sky in the top 40%, lighthouse on its cliff in the right third at about 45% height, the sea across the middle, dark rocks and grass in the bottom 20%. Keep the centre calm and dark so app text stays readable.
```

### Wide and tablet bases

Attach the finished phone base and say: "Recompose this exact scene as a <1920x1080 16:9 landscape | 1536x2048 3:4 portrait> picture: same objects, same style and lighting, extend the sea and sky naturally, keep the lighthouse on the right third, keep the centre calm."

## Phone layers (1080x1920, 10 files)

### `dark-phone-plate.png`

Size: 1080x1920 | Background: normal picture (opaque)

```
Use the attached picture (the current Storm phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output the scene with these parts REMOVED and the holes filled in naturally: mist/fog, spray, the lighthouse beam, the hanging pine branch and the foreground grass. Keep the sky as a plain stormy sky, and keep the sea, cliff, lighthouse, rocks and lighting identical. The sea must look calm and be fully filled in because a separate wave layer is drawn on top.
```

### `dark-phone-clouds-far.png`

Size: 1080x1920 | Background: pure black

```
Use the attached picture (the current Storm phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the far, high storm clouds, big layered shapes with soft edges, on flat pure black #000000. Keep the clouds light blue-grey against the black (the app turns brightness into transparency).
```

### `dark-phone-clouds-near.png`

Size: 1080x1920 | Background: pure black

```
Use the attached picture (the current Storm phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the nearer, lower, darker storm clouds hanging over the sea, ragged soft shapes, on flat pure black #000000. Keep them light blue-grey against the black.
```

### `dark-phone-fog-far.png`

Size: 1080x1920 | Background: pure black

```
Use the attached picture (the current Storm phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the distant mist band over the far sea and horizon, soft drifting haze, horizontally SEAMLESS (left edge matches right edge), on flat pure black #000000.
```

### `dark-phone-fog-near.png`

Size: 1080x1920 | Background: pure black

```
Use the attached picture (the current Storm phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the nearer mist low over the cliff and the water, slightly denser than the far layer, horizontally SEAMLESS, on flat pure black #000000.
```

### `dark-phone-sea.png`

Size: 1080x1920 | Background: flat pure magenta #FF00FF

```
Use the attached picture (the current Storm phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the water surface of the sea (waves with white foam crests), cut cleanly along the shore and cliff base, on flat pure magenta #FF00FF. No magenta inside the water.
```

### `dark-phone-spray.png`

Size: 1080x1920 | Background: pure black

```
Use the attached picture (the current Storm phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the white sea spray and foam bursting where the waves hit the rocks at the base of the cliff, soft edges, on flat pure black #000000.
```

### `dark-phone-branch-left.png`

Size: 1080x1920 | Background: flat pure magenta #FF00FF

```
Use the attached picture (the current Storm phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the wind-bent pine branch with needles hanging in the top-left corner, on flat pure magenta #FF00FF. No magenta inside the needles.
```

### `dark-phone-grass-left.png`

Size: 1080x1920 | Background: flat pure magenta #FF00FF

```
Use the attached picture (the current Storm phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the foreground windswept grass, reeds and small flowers at the bottom-left, on flat pure magenta #FF00FF.
```

### `dark-phone-beam.png`

Size: 1080x1920 | Background: pure black

```
Use the attached picture (the current Storm phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the soft lighthouse beam (a long cone of pale yellow-white light over the sea) and the glow around the lamp, on flat pure black #000000.
```

## Wide (1920x1080)

Same 10 layer prompts as phone. Change only the size line to `1920x1080 px (16:9 landscape)` and attach the wide base. File names `dark-wide-{layer}.png`.

## Tablet (1536x2048)

Same 10 layer prompts as phone. Change only the size line to `1536x2048 px (3:4 portrait)` and attach the tablet base. File names `dark-tablet-{layer}.png`.

## Extras (one set)

### `storm-gulls.png`

Size: 2048x512 | Background: flat pure magenta #FF00FF

```
A sprite sheet of 4 frames in a row, each 512x512: a seagull in four wing-beat poses, side view, struggling against the wind, dark silhouette with a pale rim light, stylised. No text, no shadow, on flat pure magenta #FF00FF.
```

### `storm-debris.png`

Size: 2048x512 | Background: flat pure magenta #FF00FF

```
A sprite sheet of 4 items in a row, each 512x512: a wet leaf, a pine needle cluster, a torn grass bunch, a small twig. Stylised, dark with a cold rim light. No text, no shadow, on flat pure magenta #FF00FF.
```

### `storm-button-texture.png`

Size: 1024x256 | Background: pure black

```
A seamless horizontally tileable texture of wet dark slate with fine rain streaks and tiny water beads, WHITE detail on flat pure black #000000, subtle, no text. Left edge must match right edge.
```

### `storm-droplets.png`

Size: 1536x256 | Background: flat pure magenta #FF00FF

```
A sprite sheet of 6 water droplets in a row, each 256x256: round beads and elongated running drops with a clear highlight and dark rim, on flat pure magenta #FF00FF. No text.
```

### `storm-bolts.png`

Size: 2048x2048 | Background: pure black

```
Four lightning bolts side by side (each 512 wide, full height), each a different long forked bolt from top to bottom, white-blue core with a soft violet glow, thin side branches, on flat pure black #000000. No text, no clouds.
```
