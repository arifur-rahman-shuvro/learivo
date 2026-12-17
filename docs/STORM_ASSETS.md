# Thunderstorm asset plan and prompts

**Status: plan, waiting for owner approval. No code written yet.**

Theme: **Thunderstorm** (id `storm`), dark only, cinematic and realistic. Look from the owner's reference picture (941x1672): near-black navy sky, huge layered cumulonimbus, lightning inside the clouds, hills and a stormy sea, wet rocks, a tree and grass at the left.

## What is a picture and what is code

| Part                                        | How                                         | Why                                                        |
| ------------------------------------------- | ------------------------------------------- | ---------------------------------------------------------- |
| Dark sky, hills, sea, rocks                 | picture (`plate`)                           | the realistic base                                         |
| Cloud masses (far, near)                    | pictures, drift slowly with parallax        | the main thing the eye sees                                |
| Cloud detail during lightning               | pictures (`*-lit` twins) added for a moment | lightning must reveal cloud texture, not draw a white line |
| Mist (far, near)                            | pictures, seamless, drift                   | realistic haze                                             |
| Sea, spray, tree, grass                     | pictures, animated by the app               | depth and life                                             |
| Rain (3 depths, wind angle)                 | code                                        | cheaper and sharper than any picture                       |
| Lightning bolt (forked, glowing)            | code (random branching)                     | never repeats                                              |
| Flash, cloud-edge light, brightness changes | code                                        | no picture needed                                          |
| Rain running on the glass                   | code                                        | no picture needed                                          |
| Sound, ripples on buttons                   | code                                        | no picture needed                                          |

No gulls, no leaf sprites, no bolt sprite sheet, no button texture picture: not needed, so not requested.

## Sizes and folders

Per size 12 pictures: 12 phone, 12 wide, 12 tablet = **36 files**, all PNG (the app converts to WebP).

| Size   | Canvas                                               |
| ------ | ---------------------------------------------------- |
| phone  | same size as your reference (941x1672), or 1080x1920 |
| wide   | 1920x1080                                            |
| tablet | 1536x2048                                            |

Send the files in chat, or upload to `assets-src/storm/<size>/`. File name `{size}-{layer}.png`, e.g. `phone-clouds-near.png`. Processed copies are written by the app build to `public/themes/storm/<size>/`.

## Order

1. `phone-plate` first. Check it lines up with your reference.
2. The other 11 phone layers.
3. Wide base (recomposed from the phone base), then its 12 layers. Then tablet the same way.

## Rules for every layer

- Same canvas, same framing, every element in the same place as the base picture.
- Soft layers: flat pure black background (the app turns brightness into transparency).
- Hard layers: flat pure magenta #FF00FF background (the app keys it out).
- Never add rain, lightning bolts, text, borders or watermarks.
- Keep the palette: obsidian #080B10, storm navy #101925, cloud charcoal #252E3A, lightning silver #AAB8CA, cold blue #627F9F.

## Wide and tablet bases

Attach the finished phone base and say: "Recompose this exact scene as a <1920x1080 16:9 landscape | 1536x2048 3:4 portrait> picture: same objects, style, lighting and darkness, extend the sky, clouds and sea naturally, keep the big cloud mass and the lightning side on the right, keep the centre calm and dark." Then use the layer prompts below with that base and the size line changed.

## Layer specifications

### `{size}-plate.png`

- Format: PNG, 8-bit RGB (no alpha; the background colour below is keyed by the app)
- Size: phone / wide / tablet as above
- Background: opaque
- Seamless / tileable: no
- Used for: Bottom of the stack. Static. Gives the app its darkest sky, the hills, the sea and the foreground rocks.

```
Use the attached picture (the current Thunderstorm {size} base picture) as exact reference. Output a PNG of exactly the same canvas size. Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark, no rain streaks, no lightning bolt (the app draws those). Output the scene with these parts REMOVED and the holes filled in naturally: all storm clouds (leave only a smooth, almost-black navy-to-charcoal sky gradient with a very faint cold glow near the right), mist and fog, sea spray, the tree on the left and the foreground grass. KEEP the far hills, the cliffs, the sea with its small silver wave crests, the wet foreground rocks and the overall dark lighting identical. The sea must look calm and be fully filled in because a separate sea layer is drawn on top.
```

### `{size}-plate-lit.png`

- Format: PNG, 8-bit RGB (no alpha; the background colour below is keyed by the app)
- Size: phone / wide / tablet as above
- Background: opaque
- Seamless / tileable: no
- Used for: Added over the plate for a moment during lightning so the hills, sea and rocks light up. Must line up with the plate.

```
Use the attached picture (the current Thunderstorm {size} base picture) as exact reference. Output a PNG of exactly the same canvas size. Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark, no rain streaks, no lightning bolt (the app draws those). Output exactly the same scene as the plate (clouds, mist, spray, tree and grass removed, everything else in the same place) but as if a strong lightning flash from the upper right lights it for a moment: hills, cliff edges, wet rocks and the sea get a cold blue-white rim light and bright silver highlights, shadows stay deep. Nothing moves, only the lighting changes. Cold silver-blue #AAB8CA light, no warm colours.
```

### `{size}-clouds-far.png`

- Format: PNG, 8-bit RGB (no alpha; the background colour below is keyed by the app)
- Size: phone / wide / tablet as above
- Background: soft: flat pure black #000000
- Seamless / tileable: no
- Used for: Slow drifting high cloud deck (back parallax layer).

```
Use the attached picture (the current Thunderstorm {size} base picture) as exact reference. Output a PNG of exactly the same canvas size. Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark, no rain streaks, no lightning bolt (the app draws those). Output ONLY the far, high storm clouds across the upper sky: dense layered cumulonimbus shapes, large and soft, with natural volume and depth, almost no light inside. Light blue-grey #252E3A to #627F9F on flat pure black #000000 (the app turns brightness into transparency, so the black becomes see-through). Leave the sky outside the clouds pure black.
```

### `{size}-clouds-far-lit.png`

- Format: PNG, 8-bit RGB (no alpha; the background colour below is keyed by the app)
- Size: phone / wide / tablet as above
- Background: soft: flat pure black #000000
- Seamless / tileable: no
- Used for: Added over clouds-far during lightning so cloud detail appears. Must line up with clouds-far.

```
Use the attached picture (the current Thunderstorm {size} base picture) as exact reference. Output a PNG of exactly the same canvas size. Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark, no rain streaks, no lightning bolt (the app draws those). Output exactly the same far storm clouds as the clouds-far picture, same shapes in the same places, but lit from inside and behind by lightning: bright cold silver-blue #AAB8CA glowing edges and inner light, visible billowing texture, deep shadow in the folds. On flat pure black #000000.
```

### `{size}-clouds-near.png`

- Format: PNG, 8-bit RGB (no alpha; the background colour below is keyed by the app)
- Size: phone / wide / tablet as above
- Background: soft: flat pure black #000000
- Seamless / tileable: no
- Used for: Slow drifting big front cloud masses (front parallax layer), the main thing the eye sees.

```
Use the attached picture (the current Thunderstorm {size} base picture) as exact reference. Output a PNG of exactly the same canvas size. Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark, no rain streaks, no lightning bolt (the app draws those). Output ONLY the large, nearer, darker cumulonimbus masses (the big heavy cloud banks in the middle and on the right, and the ragged lower clouds), nothing else, with strong volume, soft billowing edges and deep dark undersides. Light blue-grey against flat pure black #000000. No lightning.
```

### `{size}-clouds-near-lit.png`

- Format: PNG, 8-bit RGB (no alpha; the background colour below is keyed by the app)
- Size: phone / wide / tablet as above
- Background: soft: flat pure black #000000
- Seamless / tileable: no
- Used for: Added over clouds-near during lightning. Must line up with clouds-near.

```
Use the attached picture (the current Thunderstorm {size} base picture) as exact reference. Output a PNG of exactly the same canvas size. Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark, no rain streaks, no lightning bolt (the app draws those). Output exactly the same near cloud masses as clouds-near, same shapes in the same places, but lit strongly by lightning from the upper right: bright silver-blue rim light along the billowing edges, a glowing core where the bolt sits behind the clouds, fine cloud detail revealed, left side stays dark. On flat pure black #000000.
```

### `{size}-fog-far.png`

- Format: PNG, 8-bit RGB (no alpha; the background colour below is keyed by the app)
- Size: phone / wide / tablet as above
- Background: soft: flat pure black #000000
- Seamless / tileable: YES, left edge must match right edge
- Used for: Distant mist band over the hills and the horizon, drifting sideways.

```
Use the attached picture (the current Thunderstorm {size} base picture) as exact reference. Output a PNG of exactly the same canvas size. Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark, no rain streaks, no lightning bolt (the app draws those). Output ONLY a distant, thin mist band at the height of the far hills and the horizon, soft drifting haze, wider than tall. It must tile HORIZONTALLY: the left edge matches the right edge exactly. Pale blue-grey on flat pure black #000000.
```

### `{size}-fog-near.png`

- Format: PNG, 8-bit RGB (no alpha; the background colour below is keyed by the app)
- Size: phone / wide / tablet as above
- Background: soft: flat pure black #000000
- Seamless / tileable: YES, left edge must match right edge
- Used for: Denser low mist over the cliffs and the water, drifting faster.

```
Use the attached picture (the current Thunderstorm {size} base picture) as exact reference. Output a PNG of exactly the same canvas size. Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark, no rain streaks, no lightning bolt (the app draws those). Output ONLY the nearer, denser mist that hangs low over the cliffs and the water, like in the reference. It must tile HORIZONTALLY: the left edge matches the right edge exactly. Pale blue-grey on flat pure black #000000.
```

### `{size}-sea.png`

- Format: PNG, 8-bit RGB (no alpha; the background colour below is keyed by the app)
- Size: phone / wide / tablet as above
- Background: hard: flat pure magenta #FF00FF
- Seamless / tileable: no
- Used for: Moving water: the app ripples it and runs light across the wave crests.

```
Use the attached picture (the current Thunderstorm {size} base picture) as exact reference. Output a PNG of exactly the same canvas size. Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark, no rain streaks, no lightning bolt (the app draws those). Output ONLY the water surface of the sea (the dark waves with their thin silver-white crests and foam), cut cleanly along the shore, the rocks and the cliff base, on flat pure magenta #FF00FF. No magenta inside the water, no rocks.
```

### `{size}-spray.png`

- Format: PNG, 8-bit RGB (no alpha; the background colour below is keyed by the app)
- Size: phone / wide / tablet as above
- Background: soft: flat pure black #000000
- Seamless / tileable: no
- Used for: Sea foam that pulses where waves hit the rocks.

```
Use the attached picture (the current Thunderstorm {size} base picture) as exact reference. Output a PNG of exactly the same canvas size. Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark, no rain streaks, no lightning bolt (the app draws those). Output ONLY the white sea spray and foam bursting where the waves hit the rocks, soft edges, on flat pure black #000000.
```

### `{size}-tree-left.png`

- Format: PNG, 8-bit RGB (no alpha; the background colour below is keyed by the app)
- Size: phone / wide / tablet as above
- Background: hard: flat pure magenta #FF00FF
- Seamless / tileable: no
- Used for: Sways and bends with the wind gusts.

```
Use the attached picture (the current Thunderstorm {size} base picture) as exact reference. Output a PNG of exactly the same canvas size. Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark, no rain streaks, no lightning bolt (the app draws those). Output ONLY the dark tree silhouette on the left with its leaves and fine branches, nothing else, on flat pure magenta #FF00FF. No magenta inside the leaves, keep the thin twigs clean.
```

### `{size}-grass-left.png`

- Format: PNG, 8-bit RGB (no alpha; the background colour below is keyed by the app)
- Size: phone / wide / tablet as above
- Background: hard: flat pure magenta #FF00FF
- Seamless / tileable: no
- Used for: Foreground grass; whips in the wind (front parallax).

```
Use the attached picture (the current Thunderstorm {size} base picture) as exact reference. Output a PNG of exactly the same canvas size. Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark, no rain streaks, no lightning bolt (the app draws those). Output ONLY the foreground windswept grass blades at the bottom-left, nothing else, dark with a faint cold rim light, on flat pure magenta #FF00FF.
```

## Button and progress pictures (added 2026-12-18)

All optional, one set for every size, put in `assets-src/storm/extras/` (JPG or PNG; the script reads `.jpg`). Full prompts are on the Storm assets page (HTML).

| File                 | Size                        | Background | Used for                                                 |
| -------------------- | --------------------------- | ---------- | -------------------------------------------------------- |
| `button-silver-tile` | 1024x256, tiles both ways   | black      | silver crack veins on main buttons                       |
| `button-arc`         | 512x128                     | black      | electric arc at the button ends (mirrored for the right) |
| `button-sparks`      | 1280x128, 10 sprites of 128 | magenta    | sparks and droplets thrown by a press                    |
| `button-crown`       | 1152x192, 6 frames of 192   | black      | water crown splash under the finger                      |
| `progress-energy`    | 960x96, tiles sideways      | black      | flowing light in progress bars                           |

Then run `python3 scripts/storm-layers.py --extras` and set the matching variable in `src/styles/storm.css` from `none` to the picture (`tile`, `arc`, `energy`; sparks and crown are found by the code on their own).
