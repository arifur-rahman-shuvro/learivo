# Storm asset prompts

Theme: **Storm**, a sea-coast thunderstorm (light = stormy day, dark = stormy night). Same method as Forest: first one finished BASE picture per mode and size, then one prompt per layer using that base as the reference.

Send the files in chat (or upload to `assets-src/storm/<size>/`). File name: `{mode}-{size}-{layer}.png` e.g. `dark-phone-sea.png`.

**Not needed as pictures** (the app draws them in code): rain (3 depths), rain running down the glass, lightning bolts and the flash, wave shimmer, lighthouse lamp turning, ripples on buttons, falling debris, sound.

## Order

1. Base pictures (4 prompts below): light-phone, dark-phone. Check they look right, tell me if you want changes.
2. Phone layers (11 light + 10 dark = 21 files).
3. Wide base + layers, then tablet base + layers (same prompts, only size changes).

## Step 1: base pictures

### `light-phone-base.png` (reference for everything)

Size: 1080x1920 | opaque

```
Create a PNG of exactly 1080x1920 px (9:16 portrait): a stormy DAY on a rugged sea coast: heavy slate-grey clouds, cold green-grey sea with white-capped waves, a dark rocky cliff with a tall white-and-red striped lighthouse on the right third, a wind-bent pine tree at the top-left, windswept grass on the cliff in the foreground, pale diffused daylight, wet rocks, rain in the air. Moody, cinematic, painterly, rich detail, no people, no boats, no text. Composition: sky in the top 40%, lighthouse on its cliff in the right third at about 45% height, the sea across the middle, dark rocks and grass in the bottom 20%. Keep the centre of the picture calm and darker so app text stays readable.
```

### `dark-phone-base.png` (reference for everything)

Size: 1080x1920 | opaque

```
Create a PNG of exactly 1080x1920 px (9:16 portrait): a stormy NIGHT on the same rugged sea coast: near-black blue-violet clouds lit from inside by hidden lightning, deep navy sea with silver-white wave crests, the same dark rocky cliff, the same lighthouse with its lamp glowing warm yellow and a faint beam, the same wind-bent pine tree at top-left, windswept grass in the foreground, wet rocks glistening. Moody, cinematic, painterly, rich detail, no people, no boats, no text. Composition: sky in the top 40%, lighthouse on its cliff in the right third at about 45% height, the sea across the middle, dark rocks and grass in the bottom 20%. Keep the centre of the picture calm and darker so app text stays readable.
```

For the dark base, attach the finished light base as a reference and say: "Same exact composition, framing and objects, but at night as described."

### Wide and tablet bases

Attach the finished phone base and say: "Recompose this exact scene as a <1920x1080 16:9 landscape | 1536x2048 3:4 portrait> picture: same objects, same style and lighting, extend the sea and sky naturally, keep the lighthouse on the right third, keep the centre calm." Do light and dark for each.

## Light phone (1080x1920, 11 files)

### `light-phone-plate.png`

Size: 1080x1920 | Background: normal picture (opaque)

```
Use the attached picture (the current Storm light phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output the scene with these parts REMOVED and the holes filled in naturally: clouds' moving detail is kept as a plain stormy sky, mist/fog, spray, the lighthouse beam, the hanging pine branch and the foreground grass. KEEP the sea, cliff, lighthouse, rocks and lighting identical. The sea must be calm-looking and fully filled in because a separate wave layer is drawn on top.
```

### `light-phone-clouds-far.png`

Size: 1080x1920 | Background: pure black

```
Use the attached picture (the current Storm light phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the far, high storm clouds, nothing else, big heavy layered shapes with soft natural edges, on flat pure black #000000 (the app turns brightness into transparency, so keep the clouds light grey/blue against the black).
```

### `light-phone-clouds-near.png`

Size: 1080x1920 | Background: pure black

```
Use the attached picture (the current Storm light phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the nearer, lower, darker storm clouds that hang over the sea, nothing else, ragged shapes with soft edges, on flat pure black #000000. Keep them light grey/blue against the black.
```

### `light-phone-fog-far.png`

Size: 1080x1920 | Background: pure black

```
Use the attached picture (the current Storm light phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the distant mist/haze band over the far sea and horizon, soft drifting haze, horizontally SEAMLESS (left edge matches right edge), on flat pure black #000000.
```

### `light-phone-fog-near.png`

Size: 1080x1920 | Background: pure black

```
Use the attached picture (the current Storm light phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the nearer mist low over the cliff and the water, slightly denser than the far layer, horizontally SEAMLESS, on flat pure black #000000.
```

### `light-phone-sea.png`

Size: 1080x1920 | Background: flat pure magenta #FF00FF

```
Use the attached picture (the current Storm light phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the water surface of the sea (the waves with their white foam crests), nothing else, cut cleanly along the shore and the cliff base, on flat pure magenta #FF00FF. No magenta inside the water.
```

### `light-phone-spray.png`

Size: 1080x1920 | Background: pure black

```
Use the attached picture (the current Storm light phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the white sea spray and foam bursting where the waves hit the rocks at the base of the cliff, nothing else, soft edges, on flat pure black #000000.
```

### `light-phone-branch-left.png`

Size: 1080x1920 | Background: flat pure magenta #FF00FF

```
Use the attached picture (the current Storm light phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the wind-bent pine branch with needles hanging in the top-left corner, nothing else, on flat pure magenta #FF00FF. No magenta inside the needles.
```

### `light-phone-branch-right.png`

Size: 1080x1920 | Background: flat pure magenta #FF00FF

```
Use the attached picture (the current Storm light phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the wind-bent pine branch with needles hanging in the top-right corner, nothing else (if the scene has none, draw a matching branch in the same style entering from the top-right), on flat pure magenta #FF00FF.
```

### `light-phone-grass-left.png`

Size: 1080x1920 | Background: flat pure magenta #FF00FF

```
Use the attached picture (the current Storm light phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the foreground windswept grass, reeds and wildflowers at the bottom-left, nothing else, on flat pure magenta #FF00FF.
```

### `light-phone-grass-right.png`

Size: 1080x1920 | Background: flat pure magenta #FF00FF

```
Use the attached picture (the current Storm light phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the foreground windswept grass, reeds and wildflowers at the bottom-right, nothing else, on flat pure magenta #FF00FF.
```

## Dark phone (1080x1920, 10 files)

### `dark-phone-plate.png`

Size: 1080x1920 | Background: normal picture (opaque)

```
Use the attached picture (the current Storm dark phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output the scene with these parts REMOVED and the holes filled in naturally: clouds' moving detail is kept as a plain stormy sky, mist/fog, spray, the lighthouse beam, the hanging pine branch and the foreground grass. KEEP the sea, cliff, lighthouse, rocks and lighting identical. The sea must be calm-looking and fully filled in because a separate wave layer is drawn on top.
```

### `dark-phone-clouds-far.png`

Size: 1080x1920 | Background: pure black

```
Use the attached picture (the current Storm dark phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the far, high storm clouds, nothing else, big heavy layered shapes with soft natural edges, on flat pure black #000000 (the app turns brightness into transparency, so keep the clouds light grey/blue against the black).
```

### `dark-phone-clouds-near.png`

Size: 1080x1920 | Background: pure black

```
Use the attached picture (the current Storm dark phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the nearer, lower, darker storm clouds that hang over the sea, nothing else, ragged shapes with soft edges, on flat pure black #000000. Keep them light grey/blue against the black.
```

### `dark-phone-fog-far.png`

Size: 1080x1920 | Background: pure black

```
Use the attached picture (the current Storm dark phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the distant mist/haze band over the far sea and horizon, soft drifting haze, horizontally SEAMLESS (left edge matches right edge), on flat pure black #000000.
```

### `dark-phone-fog-near.png`

Size: 1080x1920 | Background: pure black

```
Use the attached picture (the current Storm dark phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the nearer mist low over the cliff and the water, slightly denser than the far layer, horizontally SEAMLESS, on flat pure black #000000.
```

### `dark-phone-sea.png`

Size: 1080x1920 | Background: flat pure magenta #FF00FF

```
Use the attached picture (the current Storm dark phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the water surface of the sea (the waves with their white foam crests), nothing else, cut cleanly along the shore and the cliff base, on flat pure magenta #FF00FF. No magenta inside the water.
```

### `dark-phone-spray.png`

Size: 1080x1920 | Background: pure black

```
Use the attached picture (the current Storm dark phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the white sea spray and foam bursting where the waves hit the rocks at the base of the cliff, nothing else, soft edges, on flat pure black #000000.
```

### `dark-phone-branch-left.png`

Size: 1080x1920 | Background: flat pure magenta #FF00FF

```
Use the attached picture (the current Storm dark phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the wind-bent pine branch with needles hanging in the top-left corner, nothing else, on flat pure magenta #FF00FF. No magenta inside the needles.
```

### `dark-phone-grass-left.png`

Size: 1080x1920 | Background: flat pure magenta #FF00FF

```
Use the attached picture (the current Storm dark phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the foreground windswept grass, reeds and wildflowers at the bottom-left, nothing else, on flat pure magenta #FF00FF.
```

### `dark-phone-beam.png`

Size: 1080x1920 | Background: pure black

```
Use the attached picture (the current Storm dark phone base picture) as exact reference. Output a PNG of exactly 1080x1920 px (9:16 portrait). Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark. Output ONLY the soft lighthouse light beam (a long cone of pale yellow-white light going out over the sea) and the glow around the lamp, nothing else, on flat pure black #000000.
```

## Wide (1920x1080): use the same layer prompts as phone

Change only the size line (`1920x1080 px (16:9 landscape)`) and attach the wide base of the same mode as the reference. File names `{mode}-wide-{layer}.png`.

## Tablet (1536x2048): use the same layer prompts as phone

Change only the size line (`1536x2048 px (3:4 portrait)`) and attach the tablet base of the same mode as the reference. File names `{mode}-tablet-{layer}.png`.

## Extras (single set, any mode)

### `storm-gulls.png`

Size: 2048x512 | Background: flat pure magenta #FF00FF

```
A sprite sheet of 4 frames in a row, each 512x512: a seagull in four wing-beat poses (wings up, mid, down, mid), side view, struggling against the wind, soft grey-white feathers, painterly. No text, no shadow, on flat pure magenta #FF00FF.
```

### `storm-debris.png`

Size: 2048x512 | Background: flat pure magenta #FF00FF

```
A sprite sheet of 4 items in a row, each 512x512: a wet autumn leaf, a pine needle cluster, a torn grass blade bunch, a small twig. Painterly, side-lit, blown by wind. No text, no shadow, on flat pure magenta #FF00FF.
```

### `storm-button-texture.png`

Size: 1024x256 | Background: pure black

```
A seamless horizontally tileable texture of wet dark slate with fine rain streaks and tiny water beads, WHITE detail on flat pure black #000000, subtle, high-contrast, no text. Left edge must match right edge.
```

### `storm-droplets.png`

Size: 1536x256 | Background: flat pure magenta #FF00FF

```
A sprite sheet of 6 water droplets in a row, each 256x256: round beads and elongated running drops with a clear highlight and dark rim, realistic, on flat pure magenta #FF00FF. No text.
```

### `storm-bolts.png`

Size: 2048x2048 | Background: pure black

```
A sprite sheet of 4 lightning bolts side by side, each 512x2048 cropped into the 2048x2048 sheet, each a different long branching forked bolt from top to bottom, white-blue core with a soft violet glow, thin side branches, realistic, on flat pure black #000000. No text, no clouds.
```
