# Snow theme: asset plan and prompts

**Status: plan and prompts only. Pictures not generated yet; no theme code yet.**

Theme `snow`, Light and Dark, from the owner's two reference pictures (941x1672, saved as `assets-src/snow/base-light-phone.jpg` and `base-dark-phone.jpg`). The HTML prompt page (Artifact, with copy buttons and a checklist) is the working copy; this file is the record.

## Sizes and folders

| Size   | Canvas                    | Folder                                    |
| ------ | ------------------------- | ----------------------------------------- |
| phone  | 756x1344 (9:16 portrait)  | `assets-src/snow/<light or dark>/phone/`  |
| tablet | 864x1152 (3:4 portrait)   | `assets-src/snow/<light or dark>/tablet/` |
| wide   | 1344x756 (16:9 landscape) | `assets-src/snow/<light or dark>/wide/`   |

Layers: Light 10 and Dark 11 per size (63 in all), 4 recomposed bases (tablet and wide, per mood), 14 extras. Chat file name `<mode>-<size>-<layer>.png`; stored as `assets-src/snow/<mode>/<size>/<layer>.jpg`; built to `public/themes/snow/<mode>/<size>/<layer>.webp`. Extras: `assets-src/snow/extras/<name>.jpg` to `public/themes/snow/extras/<name>.webp`. Audio (optional): `assets-src/snow/audio/` to `public/themes/snow/sound/`.

Soft layers use flat pure black #000000 (brightness becomes transparency); hard layers use flat pure magenta #FF00FF (keyed out).

## Layers: Snow Light

Prompt = head + layer text + background rule. Head: Use the attached picture (the current Snow Light {size} base picture) as the exact reference. Output a picture of exactly {W}x{H} px. Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark, no falling snow and no shooting star (the app draws those).

### `light-<size>-plate` (opaque, must)

- Used for: The calm base of the Snow Light scene: sky gradient, three snowy mountain ranges, distant forest, cabin, lantern post, fence, rocks, snow banks, still lake.
- Animation: Static. Bottom of the stack; the only picture shown when Animation is Off (the app joins the layers into a flat picture).
- Technical: Must line up pixel for pixel with the reference. The app puts every other layer on top of it.
- Prompt: Output the scene with these parts REMOVED and the holes filled in naturally: all clouds; the sun glow and bloom (keep only a small plain pale sun disc low on the horizon); the valley mist and fog banks; the chimney smoke; the snowy blossom branch at the top-left; the big snowy pines at the left and the tall pines at the right (continue the distant forest, the bank and the sky behind them); the berry and blossom bush at the bottom-left; the lantern halo and the window glow (keep the lantern and the lit windows themselves, no bloom); and everything reflected in the lake (the lake stays a calm mirror of soft icy blue and lilac, no reflections, no ripples). Keep exactly: the sky gradient (deep cobalt at the top, then periwinkle, lavender and peach-pink at the horizon), the three snowy mountain ranges, the distant fir forest, the cabin, the lantern post, the wooden fence, the rocks, the snow banks and the foreground snow.
- Negative: text, watermark, border, frame, logo, people, animals, falling snow, snowflakes in the air, shooting star, aurora (unless in the reference), changed composition, moved or resized objects, different art style, blur, oversaturated blue, white glare, extra buildings, extra trees

### `light-<size>-clouds-far` (black, must)

- Used for: High thin clouds in the upper sky. Slow, far away.
- Animation: Animated: drifts slowly sideways, breathes in opacity, a little parallax with tilt.
- Technical: Soft layer: the app turns brightness into transparency.
- Prompt: Output ONLY the high, thin clouds: the fine cirrus streaks and the small clouds in the upper sky and near the sun, with their sunrise colours (white, pale pink #F6C9DC, lavender #C9B8F0). Leave out the big thick cloud banks on the right. Every pixel that is not part of this layer must be flat pure black #000000: no vignette, no haze, no gradient. Soft parts fade smoothly into the black.
- Negative: text, watermark, border, frame, any background that is not pure black, vignette, grey haze, gradient background, extra objects, changed composition, moved or resized objects, falling snowflakes, shooting star, different art style, hard outlines

### `light-<size>-clouds-near` (black, must)

- Used for: The big thick cloud banks on the right and the low banks behind the mountains.
- Animation: Animated: drifts sideways a little faster than the far clouds, stronger parallax.
- Technical: Soft layer (black becomes transparent).
- Prompt: Output ONLY the big thick cumulus cloud banks on the right side and the low cloud banks behind the mountains, with their sunrise colours (white, peach #FFD9C2, pink #F6C9DC, lavender #C9B8F0). Leave out the thin high clouds and the valley mist. Every pixel that is not part of this layer must be flat pure black #000000: no vignette, no haze, no gradient. Soft parts fade smoothly into the black.
- Negative: text, watermark, border, frame, any background that is not pure black, vignette, grey haze, gradient background, extra objects, changed composition, moved or resized objects, falling snowflakes, shooting star, different art style, hard outlines

### `light-<size>-mist` (black, nice)

- Used for: Low valley mist between the mountains and over the forest and the lake shore. Adds depth.
- Animation: Animated: slow sideways drift, gentle fade in and out, moves a little with the wind setting.
- Technical: Soft layer. Wider than tall, soft top edge.
- Prompt: Output ONLY the low valley mist: the soft fog banks lying between the mountains, over the distant forest and along the lake shore. Soft white with a lilac tint (#E8E4FA), thin and airy. Every pixel that is not part of this layer must be flat pure black #000000: no vignette, no haze, no gradient. Soft parts fade smoothly into the black.
- Negative: text, watermark, border, frame, any background that is not pure black, vignette, grey haze, gradient background, extra objects, changed composition, moved or resized objects, falling snowflakes, shooting star, different art style, hard outlines

### `light-<size>-lake` (magenta, must)

- Used for: The lake and its reflections (mountains, pines, cabin, lantern, sky colours, warm window reflections).
- Animation: Animated: the water is cut into thin strips that slide a little, the nearer ones more (frozen-lake shimmer).
- Technical: The exact shoreline matters: the app draws this over the plate and the plate lake must be hidden under it. Add very faint horizontal ripple lines in the reflections.
- Prompt: Output ONLY the lake: the whole water surface with its reflections (mountains, pines, cabin, lantern, sky colours, the warm window reflections) and the small floating ice sheets, with the exact shoreline of the reference. Everything else (sky, mountains, forest, cabin, banks, rocks, fence, foreground snow) is magenta. Add very faint horizontal ripple lines inside the reflections. Every pixel that is not part of this layer must be flat pure magenta #FF00FF with a crisp edge: no gradient, no shadow, no halo, no magenta inside the object.
- Negative: text, watermark, border, frame, any background that is not flat pure magenta #FF00FF, magenta tint or magenta glow on the object, gradient background, drop shadow, halo, outline, extra objects, changed composition, moved or resized objects, falling snowflakes, different art style, blur

### `light-<size>-glow-warm` (black, nice)

- Used for: Warm glow of the lantern and the cabin windows.
- Animation: Animated: a slow candle-like flicker of brightness (about 4 to 8 percent), never a flash.
- Technical: Added on top as light (additive). Only the glow, not the objects.
- Prompt: Output ONLY the warm light of the lantern and the cabin windows: a soft amber halo (#FFB347 to #FFE0A3) around the lantern, a glow around each lit window and a faint warm spill on the snow close to them. The lantern and the windows themselves are NOT drawn, only their glow. Every pixel that is not part of this layer must be flat pure black #000000: no vignette, no haze, no gradient. Soft parts fade smoothly into the black.
- Negative: text, watermark, border, frame, any background that is not pure black, vignette, grey haze, gradient background, extra objects, changed composition, moved or resized objects, falling snowflakes, shooting star, different art style, hard outlines

### `light-<size>-sun-glow` (black, nice)

- Used for: The sunrise bloom at the sun. Light mode only.
- Animation: Animated: very slow breathing of size and brightness.
- Technical: Added on top as light (additive). Keep it gentle: no white glare.
- Prompt: Output ONLY the sunrise: a soft pale-gold and pink bloom (#FFE7B8 to #F6B8D0) around the sun low on the horizon, with a very faint widening haze above it. The sun disc itself is not drawn. Every pixel that is not part of this layer must be flat pure black #000000: no vignette, no haze, no gradient. Soft parts fade smoothly into the black.
- Negative: text, watermark, border, frame, any background that is not pure black, vignette, grey haze, gradient background, extra objects, changed composition, moved or resized objects, falling snowflakes, shooting star, different art style, hard outlines

### `light-<size>-branch` (magenta, must)

- Used for: The big snow-laden blossom branch at the top-left, the signature of the scene.
- Animation: Animated: sways gently from where it leaves the left edge, drops a few snow puffs in Full.
- Technical: Keep every twig. No magenta inside blossoms or snow.
- Prompt: Output ONLY the big snow-laden blossom branch at the top-left: every twig, snow clump and white-pink blossom exactly as in the reference. Every pixel that is not part of this layer must be flat pure magenta #FF00FF with a crisp edge: no gradient, no shadow, no halo, no magenta inside the object.
- Negative: text, watermark, border, frame, any background that is not flat pure magenta #FF00FF, magenta tint or magenta glow on the object, gradient background, drop shadow, halo, outline, extra objects, changed composition, moved or resized objects, falling snowflakes, different art style, blur

### `light-<size>-pines` (magenta, must)

- Used for: The snow-covered conifers in front: big pines at the left, tall pines at the right of the cabin.
- Animation: Animated: the left and right groups bend slightly in the wind from their roots (the app treats the two halves separately).
- Technical: Left group and right group must not touch each other in the picture.
- Prompt: Output ONLY the conifer trees in front: the big snow-covered pines at the left and the tall pines at the right of the cabin (every needle, snow clump and branch). Leave out the blossom branch, the lantern post, the fence, the cabin and the distant forest. Every pixel that is not part of this layer must be flat pure magenta #FF00FF with a crisp edge: no gradient, no shadow, no halo, no magenta inside the object.
- Negative: text, watermark, border, frame, any background that is not flat pure magenta #FF00FF, magenta tint or magenta glow on the object, gradient background, drop shadow, halo, outline, extra objects, changed composition, moved or resized objects, falling snowflakes, different art style, blur

### `light-<size>-bush-front` (magenta, nice)

- Used for: The foreground berry and blossom bush at the bottom-left. Adds depth.
- Animation: Animated: a very small sway, the strongest parallax of all layers (it is closest).
- Technical: Keep it inside the bottom-left corner.
- Prompt: Output ONLY the foreground berry and blossom bush at the bottom-left with the snow on it, plus the small snowy shrubs along the bottom-left edge. Leave out the rocks, the fence and the snow banks. Every pixel that is not part of this layer must be flat pure magenta #FF00FF with a crisp edge: no gradient, no shadow, no halo, no magenta inside the object.
- Negative: text, watermark, border, frame, any background that is not flat pure magenta #FF00FF, magenta tint or magenta glow on the object, gradient background, drop shadow, halo, outline, extra objects, changed composition, moved or resized objects, falling snowflakes, different art style, blur

Tablet and wide bases:

- **tablet**: Recompose this exact scene (the Snow Light phone picture) as a 864x1152 px 3:4 portrait picture: same objects, same soft anime-realistic style, same sunrise lighting and colours. Extend the sky and the lake sideways, keep the blossom branch at the top-left, the big pine at the left with the lantern post, the cabin and the tall pines at the right, the sun low on the left horizon and the mountain peak right of centre. Keep the centre calm for text. No text, no watermark.
- **wide**: Recompose this exact scene (the Snow Light phone picture) as a 1344x756 px 16:9 landscape picture: same objects, same soft anime-realistic style, same sunrise lighting and colours. Widen the sky, the mountain ranges, the forest and the lake. Keep the blossom branch at the top-left, the big pine and the lantern post on the left third, the cabin and the pines on the right third, the sun low on the left, the lake in the lower middle. Keep the middle calm for text. No text, no watermark.

## Layers: Snow Dark

Prompt = head + layer text + background rule. Head: Use the attached picture (the current Snow Dark {size} base picture) as the exact reference. Output a picture of exactly {W}x{H} px. Keep the same framing, scale and position of every element; do not move, resize, redraw or restyle anything. No text, no border, no watermark, no falling snow and no shooting star (the app draws those).

### `dark-<size>-plate` (opaque, must)

- Used for: The calm base of the Snow Dark scene: midnight sky with tiny stars, crescent moon, snowy mountains, distant dark forest, cabin, lantern post, pier, rocks, snow banks, still dark lake.
- Animation: Static. Bottom of the stack; the only picture shown when Animation is Off.
- Technical: Must line up pixel for pixel with the reference. Keep it AMOLED-dark.
- Prompt: Output the scene with these parts REMOVED and the holes filled in naturally: the aurora; all clouds; the moon halo (keep the thin crescent moon itself); the valley mist and fog; the chimney smoke; the snowy blossom branch at the top-left; the big snowy pines at the left and the tall pines at the right (continue the forest, the bank and the sky behind them); the red-berry bush at the bottom-left; the lantern halo and the window glow (keep the lantern and the lit windows themselves, no bloom); and everything reflected in the lake (a calm black-navy mirror, no reflections, no ripples). Keep exactly: the deep midnight-navy sky with its small distant stars, the snowy mountain range, the distant dark forest, the cabin, the lantern post, the wooden pier with its rope railing, the rocks, the snow banks and the foreground snow.
- Negative: text, watermark, border, frame, logo, people, animals, falling snow, snowflakes in the air, shooting star, aurora (unless in the reference), changed composition, moved or resized objects, different art style, blur, oversaturated blue, white glare, extra buildings, extra trees

### `dark-<size>-clouds-far` (black, nice)

- Used for: Faint small clouds high in the night sky.
- Animation: Animated: drifts very slowly, breathes in opacity.
- Technical: Soft layer (black becomes transparent). Very dim.
- Prompt: Output ONLY the small, faint clouds high in the sky: dark navy clouds with a thin silver edge light from the moon (#AEB9D8). Leave out the larger cloud clusters on the right edge. Every pixel that is not part of this layer must be flat pure black #000000: no vignette, no haze, no gradient. Soft parts fade smoothly into the black.
- Negative: text, watermark, border, frame, any background that is not pure black, vignette, grey haze, gradient background, extra objects, changed composition, moved or resized objects, falling snowflakes, shooting star, different art style, hard outlines

### `dark-<size>-clouds-near` (black, must)

- Used for: The larger cloud clusters on the right edge of the sky.
- Animation: Animated: drifts slowly with parallax.
- Technical: Soft layer.
- Prompt: Output ONLY the larger cloud clusters on the right side of the sky: dark navy clouds with silver moonlit edges (#AEB9D8). Leave out the small faint clouds. Every pixel that is not part of this layer must be flat pure black #000000: no vignette, no haze, no gradient. Soft parts fade smoothly into the black.
- Negative: text, watermark, border, frame, any background that is not pure black, vignette, grey haze, gradient background, extra objects, changed composition, moved or resized objects, falling snowflakes, shooting star, different art style, hard outlines

### `dark-<size>-mist` (black, nice)

- Used for: Low valley mist between the mountain and the forest, and over the lake shore.
- Animation: Animated: slow sideways drift, gentle fade.
- Technical: Soft layer. Dim and cool.
- Prompt: Output ONLY the low valley mist: soft fog banks between the mountain and the forest and along the lake shore, cool blue-violet (#3A4A78) with silver tops (#AEB9D8), thin and faint. Every pixel that is not part of this layer must be flat pure black #000000: no vignette, no haze, no gradient. Soft parts fade smoothly into the black.
- Negative: text, watermark, border, frame, any background that is not pure black, vignette, grey haze, gradient background, extra objects, changed composition, moved or resized objects, falling snowflakes, shooting star, different art style, hard outlines

### `dark-<size>-lake` (magenta, must)

- Used for: The dark lake and its reflections (mountain, pines, cabin, the amber window streaks, sky, floating ice).
- Animation: Animated: strips slide a little (frozen-lake shimmer).
- Technical: The exact shoreline matters. Faint horizontal ripple lines.
- Prompt: Output ONLY the lake: the whole water surface with its reflections (mountain, pines, cabin, the amber window reflections, sky) and the small floating ice sheets, with the exact shoreline of the reference. Everything else is magenta. Add very faint horizontal ripple lines inside the reflections. Every pixel that is not part of this layer must be flat pure magenta #FF00FF with a crisp edge: no gradient, no shadow, no halo, no magenta inside the object.
- Negative: text, watermark, border, frame, any background that is not flat pure magenta #FF00FF, magenta tint or magenta glow on the object, gradient background, drop shadow, halo, outline, extra objects, changed composition, moved or resized objects, falling snowflakes, different art style, blur

### `dark-<size>-glow-warm` (black, nice)

- Used for: Warm glow of the lantern and the cabin windows.
- Animation: Animated: slow candle-like flicker (4 to 8 percent).
- Technical: Added as light (additive). Only the glow.
- Prompt: Output ONLY the warm light of the lantern and the cabin windows: a soft amber halo (#FFB347 to #FFE0A3) around the lantern, a glow around each lit window and a faint warm spill on the snow and the pier close to them. The lantern and the windows themselves are NOT drawn, only their glow. Every pixel that is not part of this layer must be flat pure black #000000: no vignette, no haze, no gradient. Soft parts fade smoothly into the black.
- Negative: text, watermark, border, frame, any background that is not pure black, vignette, grey haze, gradient background, extra objects, changed composition, moved or resized objects, falling snowflakes, shooting star, different art style, hard outlines

### `dark-<size>-aurora` (black, must)

- Used for: The northern lights: dim emerald and teal ribbons across the sky.
- Animation: Animated: the ribbons drift and fade slowly, strength set by the Aurora setting. Dark mode only.
- Technical: Must stay dim: this is the layer people will want to turn up, the app caps its brightness.
- Prompt: Output ONLY the aurora borealis ribbons: soft curtains of emerald and teal (#1FA187 to #3FD0B0, with deep teal #0E5E66 edges) and faint vertical rays, blurred and elegant, spreading from the left-centre through the middle to the upper right as in the reference. Keep it dim: about 45 percent of the brightness in the reference. No purple, no bright green. Every pixel that is not part of this layer must be flat pure black #000000: no vignette, no haze, no gradient. Soft parts fade smoothly into the black.
- Negative: text, watermark, border, frame, any background that is not pure black, vignette, grey haze, gradient background, extra objects, changed composition, moved or resized objects, falling snowflakes, shooting star, different art style, hard outlines

### `dark-<size>-moon-glow` (black, nice)

- Used for: A small cool halo around the crescent moon.
- Animation: Animated: very slow breathing.
- Technical: Added as light (additive). Small radius.
- Prompt: Output ONLY a soft cool halo around the crescent moon: silver-blue (#AEB9D8), small radius (about 6 percent of the picture width), very gentle. The moon itself is NOT drawn. Every pixel that is not part of this layer must be flat pure black #000000: no vignette, no haze, no gradient. Soft parts fade smoothly into the black.
- Negative: text, watermark, border, frame, any background that is not pure black, vignette, grey haze, gradient background, extra objects, changed composition, moved or resized objects, falling snowflakes, shooting star, different art style, hard outlines

### `dark-<size>-branch` (magenta, must)

- Used for: The big snow-laden branch at the top-left (frosted blossoms in the night).
- Animation: Animated: sways gently, a few snow puffs fall in Full.
- Technical: Keep every twig. No magenta inside the object.
- Prompt: Output ONLY the big snow-laden branch at the top-left: every twig, snow clump and frosted blossom exactly as in the reference. Every pixel that is not part of this layer must be flat pure magenta #FF00FF with a crisp edge: no gradient, no shadow, no halo, no magenta inside the object.
- Negative: text, watermark, border, frame, any background that is not flat pure magenta #FF00FF, magenta tint or magenta glow on the object, gradient background, drop shadow, halo, outline, extra objects, changed composition, moved or resized objects, falling snowflakes, different art style, blur

### `dark-<size>-pines` (magenta, must)

- Used for: The snow-covered conifers in front: big pines at the left, tall pines at the right of the cabin.
- Animation: Animated: the left and right groups bend slightly in the wind.
- Technical: Left group and right group must not touch each other in the picture.
- Prompt: Output ONLY the conifer trees in front: the big snow-covered pines at the left and the tall pines at the right of the cabin (every needle, snow clump and branch). Leave out the branch, the lantern post, the pier, the cabin and the distant forest. Every pixel that is not part of this layer must be flat pure magenta #FF00FF with a crisp edge: no gradient, no shadow, no halo, no magenta inside the object.
- Negative: text, watermark, border, frame, any background that is not flat pure magenta #FF00FF, magenta tint or magenta glow on the object, gradient background, drop shadow, halo, outline, extra objects, changed composition, moved or resized objects, falling snowflakes, different art style, blur

### `dark-<size>-bush-front` (magenta, nice)

- Used for: The foreground red-berry bush at the bottom-left.
- Animation: Animated: a very small sway, strongest parallax.
- Technical: Keep it inside the bottom-left corner.
- Prompt: Output ONLY the foreground red-berry bush at the bottom-left with the snow on it, plus the small snowy shrubs along the bottom-left edge. Leave out the rocks, the pier and the snow banks. Every pixel that is not part of this layer must be flat pure magenta #FF00FF with a crisp edge: no gradient, no shadow, no halo, no magenta inside the object.
- Negative: text, watermark, border, frame, any background that is not flat pure magenta #FF00FF, magenta tint or magenta glow on the object, gradient background, drop shadow, halo, outline, extra objects, changed composition, moved or resized objects, falling snowflakes, different art style, blur

Tablet and wide bases:

- **tablet**: Recompose this exact scene (the Snow Dark phone picture) as a 864x1152 px 3:4 portrait picture: same objects, same style, same deep midnight lighting. Extend the sky with its stars, the aurora and the lake sideways, keep the snowy branch at the top-left, the big pines and the lantern at the left, the cabin and the tall pines at the right, the crescent moon at the upper right and the mountain in the middle. Stay AMOLED-dark, aurora dim. Keep the centre calm for text. No text, no watermark.
- **wide**: Recompose this exact scene (the Snow Dark phone picture) as a 1344x756 px 16:9 landscape picture: same objects, same style, same deep midnight lighting. Widen the sky with its stars, the dim aurora, the mountain range, the forest and the lake. Keep the snowy branch at the top-left, the big pines, the lantern and the pier on the left third, the cabin and the pines on the right third, the crescent moon at the upper right. Stay AMOLED-dark. Keep the middle calm for text. No text, no watermark.

## Extras

### `snow-flakes` (must, Both)

- Format: PNG, 1280x128, 10 sprites of 128x128 in one row; background magenta; tileable: no; type: Sprite sheet (static frames)
- Used for: The falling snow. The app draws hundreds of these at three depths: the small soft round ones far away, the crystals and clumps close up. Wind slants and spins them.
- Technical: Sprite 1..10 left to right, one per cell, centred, with clear space. The app cuts them by cells. No animation frames: the app does the falling.
- Prompt: A sprite sheet of 10 snowflakes in one row, each centred in its own 128x128 square with clear space around it: sprites 1 to 4 are soft round flakes (a plain soft white disc, a slightly bigger soft disc, a small crisp disc, a fuzzy dandelion-like puff), sprites 5 to 8 are six-armed ice crystals (four different delicate dendrite shapes, thin and elegant), sprites 9 and 10 are small tight clusters of two or three flakes stuck together. Pure white with a very faint pale-blue shading on one side so they still read on a white snowy background. Crisp edges, no shadows, no outlines, no text. Flat pure magenta #FF00FF background with no magenta inside the flakes. Output exactly 1280x128 px.
- Negative: text, watermark, cartoon snowflake icon, thick outline, symmetrical clip-art, glow halo, shadow, background that is not flat magenta, magenta tint, blur, coloured flakes

### `snow-drift` (nice, Both)

- Format: PNG, 1536x256; background black; tileable: YES, left edge must match right edge; type: Seamless strip (moves sideways)
- Used for: Ground-level snow blown along the snow banks by the wind: thin wisps that slide across the lower fifth of the screen.
- Technical: Added as light (screen) with low opacity. Brighter in the middle, black at the top and bottom edges.
- Prompt: A seamless horizontally tileable band of wind-blown ground snow: thin, long, soft white wisps and veils of powder snow streaming left to right close to the ground, denser in the middle of the band and fading to black at the top and bottom edges, a few tiny flakes inside the wisps. White with a faint ice-blue tint (#DCE8FF) on flat pure black #000000, delicate, realistic, no text. Output exactly 1536x256 px. The left edge matches the right edge exactly.
- Negative: text, watermark, hard edges, thick clouds, smoke, grey background, vignette, visible seam, footprints, ground, trees

### `sparkles` (nice, Both)

- Format: PNG, 768x128, 6 frames of 128x128 in one row; background black; tileable: no; type: Sprite sheet (animation, played in order)
- Used for: Tiny ice glints on the frozen lake and the snow, and at a button corner when it is pressed. Each glint plays the 6 frames once.
- Technical: Frames left to right: seed, grow, peak, shrink, fade, gone-almost. Centred. Added as light (screen).
- Prompt: A 6-frame animation strip of an ice glint (a tiny four-point star twinkle), one frame per 128x128 square, left to right: 1) a tiny bright dot, 2) a small four-point cross with short arms, 3) the peak: a bright four-point star with long thin horizontal arm and shorter vertical arm and a soft glow, 4) shrinking cross, 5) a small faint cross, 6) an almost invisible dot. White core with pale ice-blue arms (#BFD8FF). Every frame centred on the same point. Flat pure black #000000 background, no text, no ring, no extra sparkles. Output exactly 768x128 px.
- Negative: text, watermark, rainbow colours, lens flare circles, multiple stars per frame, off-centre frames, grey background, cartoon star

### `smoke-puffs` (nice, Both)

- Format: PNG, 1024x256, 4 puffs of 256x256 in one row; background black; tileable: no; type: Sprite sheet (static, the app moves them)
- Used for: The chimney smoke. A few puffs rise from the cabin chimney, grow, drift with the wind and fade.
- Technical: Four different soft puffs, each centred in its cell. Black becomes transparent.
- Prompt: A sprite sheet of 4 soft chimney smoke puffs in one row, each centred in its own 256x256 square: a small round puff, a larger billowing puff, an elongated wispy puff leaning to the right, a thin curl. Soft white with a faint lilac-blue tint (#E4E6FA), airy and translucent, fading smoothly to black at the edges of every puff. Flat pure black #000000 background, no text, no chimney, no sky. Output exactly 1024x256 px.
- Negative: text, watermark, fire, sparks, hard edges, grey background, chimney, house, orange tint, black smoke

### `birds` (optional, Light only)

- Format: PNG, 768x128, 6 frames of 128x128 in one row; background magenta; tileable: no; type: Sprite sheet (wing-beat loop)
- Used for: A few small birds that cross the light sky once in a while in Full motion. Adds life. Skipped in Dark.
- Technical: A 6-frame wing-beat loop; the same group of three birds in every frame, same position.
- Prompt: A 6-frame wing-beat loop of three small distant birds flying together (a loose group, seen from the side, simple elegant silhouettes), one frame per 128x128 square, left to right: wings fully up, wings half up, wings level, wings half down, wings fully down, wings half up again. Soft blue-grey (#6F7FA8), a little lighter than a pure silhouette, no detail, no outline. The three birds sit at the same positions in every frame. Flat pure magenta #FF00FF background with no magenta inside the birds, no text. Output exactly 768x128 px.
- Negative: text, watermark, realistic feathers, close-up, black silhouette, cartoon, outline, magenta tint, different positions between frames, crows, large birds

### `frost-corner` (nice, Both)

- Format: PNG, 1024x1024; background black; tileable: no; type: Static overlay (the app mirrors it into other corners)
- Used for: Frost creeping in from the screen corners (Frost effects, Full motion, after a quiet moment) and a small version as a card corner accent.
- Technical: Frost sits in the TOP-LEFT corner. Black becomes transparent. The app mirrors it, scales it and keeps it faint.
- Prompt: Ice frost crystals growing on glass from the top-left corner of the picture: delicate fern-like ice dendrites and fine branching frost patterns, densest right in the corner and thinning out to nothing before the centre, nothing at all in the bottom-right half. Pale ice-blue (#9CC4F0) with white highlights, fine and elegant, realistic window frost. Flat pure black #000000 background, no text, no window frame. Output exactly 1024x1024 px.
- Negative: text, watermark, window frame, glass reflections, snowflake icons, thick blobs, colourful, rainbow, grey background, frost everywhere, even coverage

### `frost-glass` (must, Both)

- Format: PNG, 640x640; background opaque neutral mid-grey #808080; tileable: YES, both ways (left-right and top-bottom); type: Seamless texture
- Used for: The texture of secondary buttons and chips: frosted glass. Blended softly so it works in Light and in Dark.
- Technical: Mostly flat mid-grey (about #808080) so the soft-light blend changes the surface only a little: slightly lighter and darker fine crystals.
- Prompt: A seamless tileable frosted-glass texture seen straight on: fine ice grain with tiny faint crystal dendrites and soft micro-bumps, very low contrast. The picture is mostly neutral mid-grey (#808080) with very slightly lighter and darker crystalline details (never darker than #606060 or lighter than #A0A0A0). No colour, no text, no big shapes. Output exactly 640x640 px. Left edge matches right edge and top edge matches bottom edge exactly.
- Negative: text, watermark, colour, strong contrast, big snowflake shapes, visible seam, vignette, bright spots, dark spots

### `button-light-tile` (must, Light)

- Format: PNG, 1024x256; background opaque, near-white; tileable: YES, both ways; type: Seamless texture
- Used for: The surface of main buttons in Snow Light: pearl satin with faint crystal facets. Multiplied over the button's blue gradient, so the blue stays.
- Technical: Near-white overall (values 215 to 255). The darker facets are only slightly darker and slightly blue-grey.
- Prompt: A seamless tileable pearl-white satin texture with faint crystalline ice facets and hair-thin frost veins, like polished frozen pearl. Almost white overall (between #D7E0F2 and #FFFFFF), the facets and veins just a little darker in cool blue-grey (#C3D0EA), a few tiny lavender glints, very soft and elegant, no strong pattern. No text. Output exactly 1024x256 px. Left edge matches right edge and top edge matches bottom edge exactly.
- Negative: text, watermark, strong pattern, dark areas, saturated colour, glitter, visible seam, snowflake icons, metal rivets

### `button-dark-tile` (must, Dark)

- Format: PNG, 1024x256; background black; tileable: YES, both ways; type: Seamless texture
- Used for: The surface of main buttons in Snow Dark: fine silver ice glints over the icy blue button. Added as light on top.
- Technical: Mostly black so only the glints show. Low density: the label must stay readable.
- Prompt: A seamless tileable texture of fine silver ice crystals and hair-thin frost veins glinting in the dark: sparse tiny bright silver-white points and thin branching veins (#AEB9D8 to #FFFFFF), most of the picture empty, very elegant and subtle. Flat pure black #000000 background, no text. Output exactly 1024x256 px. Left edge matches right edge and top edge matches bottom edge exactly.
- Negative: text, watermark, big sparkles, lens flare, colourful glitter, dense pattern, grey background, visible seam, snowflake icons

### `snow-burst` (must, Both)

- Format: PNG, 1280x128, 10 sprites of 128x128 in one row; background magenta; tileable: no; type: Sprite sheet (static frames)
- Used for: The burst of snow thrown out of a main button when it is pressed (the app flies 8 of them with real physics).
- Technical: Sprite 1..10 left to right, centred. They must read on a white card (Light) and on a dark card (Dark), so each has a soft ice-blue edge shading.
- Prompt: A sprite sheet of 10 small items in one row, each centred in its own 128x128 square with clear space: sprites 1 to 4 are six-armed ice crystals (four different shapes), sprites 5 to 7 are small round snow puffs (soft white clumps), sprites 8 to 10 are tiny glassy ice shards (sharp, transparent, bright edge). All white with clear ice-blue (#7FA8E0) edge shading and a bright white highlight, so they are visible on both a white and a dark background. Crisp edges, no shadows, no text. Flat pure magenta #FF00FF background with no magenta inside the items. Output exactly 1280x128 px.
- Negative: text, watermark, pure white without shading, thick outline, cartoon, glow halo, drop shadow, magenta tint, background that is not flat magenta, blur

### `frost-ring` (nice, Both)

- Format: PNG, 1152x192, 6 frames of 192x192 in one row; background black; tileable: no; type: Sprite sheet (animation, played once)
- Used for: Frost that spreads in a ring around the finger for a moment when a main button is pressed (Frost effects).
- Technical: Frames left to right: seed, ring starts, ring grows, ring at full size with fine fern crystals, fading, almost gone. Every frame centred on the same point.
- Prompt: A 6-frame animation strip of frost spreading outward in a ring, one frame per 192x192 square, left to right: 1) a few tiny ice crystals at the centre, 2) a small ring of fine crystals, 3) a bigger ring with short fern branches, 4) the ring at full size with delicate fern-like ice dendrites reaching outward, 5) the ring fading, crystals thinning, 6) a very faint ghost of the ring. Pale ice-blue (#9CC4F0) with white highlights, thin and elegant, every frame centred on the same point. Flat pure black #000000 background, no text. Output exactly 1152x192 px.
- Negative: text, watermark, thick ring, solid disc, rainbow colours, snowflake icons, off-centre frames, grey background, glow blob, shadow

### `progress-ice` (nice, Both)

- Format: PNG, 960x96; background black; tileable: YES, left edge must match right edge; type: Seamless strip (moves sideways)
- Used for: Inside progress bars: a cool streak of light with tiny crystals runs along the filled part.
- Technical: Bright in the middle, fading to black at the top and bottom edges. Added as light on top of the bar colour.
- Prompt: A seamless horizontally tileable band of flowing ice light: soft wavy pale-blue streaks with a few tiny bright crystal glints and hair-thin frost veins drifting along the band, brightest in the middle and fading to black at the top and bottom edges. Ice-blue (#9CC4F0) to white on flat pure black #000000, delicate, no text. Output exactly 960x96 px. The left edge matches the right edge exactly.
- Negative: text, watermark, electric lightning, thick blobs, colourful, grey background, visible seam, hard edges

### `empty-light` (optional, Light)

- Format: PNG, 512x512; background magenta; tileable: no; type: Static illustration
- Used for: The picture shown on empty screens (no questions yet, nothing to review) in Snow Light.
- Technical: Centred, with space around it. Same art style as the scene.
- Prompt: A small cosy winter illustration, centred: a little snow-covered pine tree on a snowy mound with a tiny lit lantern hanging from a short wooden post beside it, a few soft snow clumps, pastel icy blues, lavender and a warm amber lantern glow, soft anime-realistic style like a winter sunrise postcard. Flat pure magenta #FF00FF background with no magenta inside the picture, no text, no ground shadow outside the mound. Output exactly 512x512 px.
- Negative: text, watermark, people, animals, snowman face, cartoon outline, magenta tint, background that is not flat magenta, clutter, multiple trees

### `empty-dark` (optional, Dark)

- Format: PNG, 512x512; background magenta; tileable: no; type: Static illustration
- Used for: The picture shown on empty screens in Snow Dark.
- Technical: Centred, with space around it. Same art style as the night scene.
- Prompt: A small cosy winter illustration at night, centred: a little snow-covered pine tree on a snowy mound with a tiny lit lantern hanging from a short wooden post beside it, deep blue shadows, silver snow highlights, a warm amber lantern glow and a tiny crescent moon above, soft anime-realistic style like a quiet winter night postcard. Flat pure magenta #FF00FF background with no magenta inside the picture, no text. Output exactly 512x512 px.
- Negative: text, watermark, people, animals, snowman face, cartoon outline, bright aurora, magenta tint, background that is not flat magenta, clutter, multiple trees

## Audio (optional; the app synthesizes its own by default)

### `wind-loop`

- Length: 60 s, seamless loop; format: OGG (Opus, 96 kbps, mono) plus MP3 fallback
- Used for: Base ambience: gentle winter wind.
- Prompt: Gentle winter wind over a snowy valley at night: soft low airy whoosh with slow natural swells every 8 to 12 seconds, no howling, no whistling, no voices, no rattling. Warm, distant, calm, very low-key. Mono, constant level, no sudden peaks. Must loop seamlessly (crossfade the last 2 seconds into the first 2 seconds).

### `snowfall-loop`

- Length: 45 s, seamless loop; format: OGG plus MP3 fallback
- Used for: Soft snowfall ambience: the hush of snow.
- Prompt: The near-silence of snowfall: a very soft, wide, hushed airy texture with extremely faint tiny crystalline ticks now and then, like snow landing on a pine branch. No wind, no melody, no voices. Mono, very quiet, evenly spread, no sudden sounds. Seamless loop (2 second crossfade).

### `hearth-loop`

- Length: 45 s, seamless loop; format: OGG plus MP3 fallback
- Used for: Distant warm hearth from the cabin. Optional extra ambience.
- Prompt: A small wood fire crackling softly inside a distant cabin, heard from outside through snow: muffled, warm, low crackles and gentle pops, nothing sharp or loud, no voices, no music. Mono, quiet, even. Seamless loop (2 second crossfade).

### `far-gust`

- Length: 6 s, one shot (2 variants: far-gust-1, far-gust-2); format: OGG plus MP3 fallback
- Used for: A rare far gust of wind that passes now and then, played while the wind in the scene gusts.
- Prompt: A single soft gust of cold wind passing in the distance: starts almost silent, swells gently over 3 seconds, fades away over 3 seconds, no whistling, no howl, no voices. Mono, no clipping.

### `ice-creak`

- Length: 1.5 to 3 s each, 3 variants (ice-creak-1..3); format: OGG plus MP3 fallback
- Used for: An occasional soft creak from the frozen lake (rare, Full only).
- Prompt: A single soft creak and a faint low ping of thick ice on a frozen lake, far away: slow, low, short, calm, a little resonant, not scary, no cracking, no splash, no voices. Mono, quiet, clean start and end.

### `snow-crunch`

- Length: 0.3 to 0.4 s each, 3 variants (snow-crunch-1..3); format: OGG plus MP3 fallback
- Used for: Soft interface sound when a main button is pressed (UI sounds on).
- Prompt: A single very soft footstep crunch in fresh powder snow, close, gentle and short, like pressing snow lightly with a glove: dry, quiet, no thump, no voice. Mono, clean start and end, no reverb.

### `chime-soft`

- Length: 0.8 s; format: OGG plus MP3 fallback
- Used for: A quiet glassy chime for small confirmations (UI sounds on).
- Prompt: A single soft ice-glass chime, two gentle notes in a major second, like tapping a tiny icicle bell, short natural decay, very quiet, warm and clean. Mono, no reverb tail longer than 0.5 s, no melody.

### `chime-success`

- Length: 1.2 s; format: OGG plus MP3 fallback
- Used for: A slightly warmer chime for a good result (UI sounds on).
- Prompt: A soft rising three-note chime of tiny ice bells (a gentle major arpeggio), warm, short decay, calm and rewarding, very quiet, not a jingle, no sleigh bells. Mono, no reverb tail longer than 0.7 s.

## Manifest

| Filename                       | Destination                                    | Size                                               | Mode       | Purpose                                                                                                                                                                                 |
| ------------------------------ | ---------------------------------------------- | -------------------------------------------------- | ---------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `light-phone-plate.png`        | `assets-src/snow/light/phone/plate.jpg`        | 756x1344                                           | Light      | The calm base of the Snow Light scene: sky gradient, three snowy mountain ranges, distant forest, cabin, lantern post, fence, rocks, snow banks, still lake.                            |
| `light-phone-clouds-far.png`   | `assets-src/snow/light/phone/clouds-far.jpg`   | 756x1344                                           | Light      | High thin clouds in the upper sky. Slow, far away.                                                                                                                                      |
| `light-phone-clouds-near.png`  | `assets-src/snow/light/phone/clouds-near.jpg`  | 756x1344                                           | Light      | The big thick cloud banks on the right and the low banks behind the mountains.                                                                                                          |
| `light-phone-mist.png`         | `assets-src/snow/light/phone/mist.jpg`         | 756x1344                                           | Light      | Low valley mist between the mountains and over the forest and the lake shore. Adds depth.                                                                                               |
| `light-phone-lake.png`         | `assets-src/snow/light/phone/lake.jpg`         | 756x1344                                           | Light      | The lake and its reflections (mountains, pines, cabin, lantern, sky colours, warm window reflections).                                                                                  |
| `light-phone-glow-warm.png`    | `assets-src/snow/light/phone/glow-warm.jpg`    | 756x1344                                           | Light      | Warm glow of the lantern and the cabin windows.                                                                                                                                         |
| `light-phone-sun-glow.png`     | `assets-src/snow/light/phone/sun-glow.jpg`     | 756x1344                                           | Light      | The sunrise bloom at the sun. Light mode only.                                                                                                                                          |
| `light-phone-branch.png`       | `assets-src/snow/light/phone/branch.jpg`       | 756x1344                                           | Light      | The big snow-laden blossom branch at the top-left, the signature of the scene.                                                                                                          |
| `light-phone-pines.png`        | `assets-src/snow/light/phone/pines.jpg`        | 756x1344                                           | Light      | The snow-covered conifers in front: big pines at the left, tall pines at the right of the cabin.                                                                                        |
| `light-phone-bush-front.png`   | `assets-src/snow/light/phone/bush-front.jpg`   | 756x1344                                           | Light      | The foreground berry and blossom bush at the bottom-left. Adds depth.                                                                                                                   |
| `light-tablet-base.png`        | `assets-src/snow/base-light-tablet.jpg`        | 864x1152                                           | Light      | recomposed base                                                                                                                                                                         |
| `light-tablet-plate.png`       | `assets-src/snow/light/tablet/plate.jpg`       | 864x1152                                           | Light      | The calm base of the Snow Light scene: sky gradient, three snowy mountain ranges, distant forest, cabin, lantern post, fence, rocks, snow banks, still lake.                            |
| `light-tablet-clouds-far.png`  | `assets-src/snow/light/tablet/clouds-far.jpg`  | 864x1152                                           | Light      | High thin clouds in the upper sky. Slow, far away.                                                                                                                                      |
| `light-tablet-clouds-near.png` | `assets-src/snow/light/tablet/clouds-near.jpg` | 864x1152                                           | Light      | The big thick cloud banks on the right and the low banks behind the mountains.                                                                                                          |
| `light-tablet-mist.png`        | `assets-src/snow/light/tablet/mist.jpg`        | 864x1152                                           | Light      | Low valley mist between the mountains and over the forest and the lake shore. Adds depth.                                                                                               |
| `light-tablet-lake.png`        | `assets-src/snow/light/tablet/lake.jpg`        | 864x1152                                           | Light      | The lake and its reflections (mountains, pines, cabin, lantern, sky colours, warm window reflections).                                                                                  |
| `light-tablet-glow-warm.png`   | `assets-src/snow/light/tablet/glow-warm.jpg`   | 864x1152                                           | Light      | Warm glow of the lantern and the cabin windows.                                                                                                                                         |
| `light-tablet-sun-glow.png`    | `assets-src/snow/light/tablet/sun-glow.jpg`    | 864x1152                                           | Light      | The sunrise bloom at the sun. Light mode only.                                                                                                                                          |
| `light-tablet-branch.png`      | `assets-src/snow/light/tablet/branch.jpg`      | 864x1152                                           | Light      | The big snow-laden blossom branch at the top-left, the signature of the scene.                                                                                                          |
| `light-tablet-pines.png`       | `assets-src/snow/light/tablet/pines.jpg`       | 864x1152                                           | Light      | The snow-covered conifers in front: big pines at the left, tall pines at the right of the cabin.                                                                                        |
| `light-tablet-bush-front.png`  | `assets-src/snow/light/tablet/bush-front.jpg`  | 864x1152                                           | Light      | The foreground berry and blossom bush at the bottom-left. Adds depth.                                                                                                                   |
| `light-wide-base.png`          | `assets-src/snow/base-light-wide.jpg`          | 1344x756                                           | Light      | recomposed base                                                                                                                                                                         |
| `light-wide-plate.png`         | `assets-src/snow/light/wide/plate.jpg`         | 1344x756                                           | Light      | The calm base of the Snow Light scene: sky gradient, three snowy mountain ranges, distant forest, cabin, lantern post, fence, rocks, snow banks, still lake.                            |
| `light-wide-clouds-far.png`    | `assets-src/snow/light/wide/clouds-far.jpg`    | 1344x756                                           | Light      | High thin clouds in the upper sky. Slow, far away.                                                                                                                                      |
| `light-wide-clouds-near.png`   | `assets-src/snow/light/wide/clouds-near.jpg`   | 1344x756                                           | Light      | The big thick cloud banks on the right and the low banks behind the mountains.                                                                                                          |
| `light-wide-mist.png`          | `assets-src/snow/light/wide/mist.jpg`          | 1344x756                                           | Light      | Low valley mist between the mountains and over the forest and the lake shore. Adds depth.                                                                                               |
| `light-wide-lake.png`          | `assets-src/snow/light/wide/lake.jpg`          | 1344x756                                           | Light      | The lake and its reflections (mountains, pines, cabin, lantern, sky colours, warm window reflections).                                                                                  |
| `light-wide-glow-warm.png`     | `assets-src/snow/light/wide/glow-warm.jpg`     | 1344x756                                           | Light      | Warm glow of the lantern and the cabin windows.                                                                                                                                         |
| `light-wide-sun-glow.png`      | `assets-src/snow/light/wide/sun-glow.jpg`      | 1344x756                                           | Light      | The sunrise bloom at the sun. Light mode only.                                                                                                                                          |
| `light-wide-branch.png`        | `assets-src/snow/light/wide/branch.jpg`        | 1344x756                                           | Light      | The big snow-laden blossom branch at the top-left, the signature of the scene.                                                                                                          |
| `light-wide-pines.png`         | `assets-src/snow/light/wide/pines.jpg`         | 1344x756                                           | Light      | The snow-covered conifers in front: big pines at the left, tall pines at the right of the cabin.                                                                                        |
| `light-wide-bush-front.png`    | `assets-src/snow/light/wide/bush-front.jpg`    | 1344x756                                           | Light      | The foreground berry and blossom bush at the bottom-left. Adds depth.                                                                                                                   |
| `dark-phone-plate.png`         | `assets-src/snow/dark/phone/plate.jpg`         | 756x1344                                           | Dark       | The calm base of the Snow Dark scene: midnight sky with tiny stars, crescent moon, snowy mountains, distant dark forest, cabin, lantern post, pier, rocks, snow banks, still dark lake. |
| `dark-phone-clouds-far.png`    | `assets-src/snow/dark/phone/clouds-far.jpg`    | 756x1344                                           | Dark       | Faint small clouds high in the night sky.                                                                                                                                               |
| `dark-phone-clouds-near.png`   | `assets-src/snow/dark/phone/clouds-near.jpg`   | 756x1344                                           | Dark       | The larger cloud clusters on the right edge of the sky.                                                                                                                                 |
| `dark-phone-mist.png`          | `assets-src/snow/dark/phone/mist.jpg`          | 756x1344                                           | Dark       | Low valley mist between the mountain and the forest, and over the lake shore.                                                                                                           |
| `dark-phone-lake.png`          | `assets-src/snow/dark/phone/lake.jpg`          | 756x1344                                           | Dark       | The dark lake and its reflections (mountain, pines, cabin, the amber window streaks, sky, floating ice).                                                                                |
| `dark-phone-glow-warm.png`     | `assets-src/snow/dark/phone/glow-warm.jpg`     | 756x1344                                           | Dark       | Warm glow of the lantern and the cabin windows.                                                                                                                                         |
| `dark-phone-aurora.png`        | `assets-src/snow/dark/phone/aurora.jpg`        | 756x1344                                           | Dark       | The northern lights: dim emerald and teal ribbons across the sky.                                                                                                                       |
| `dark-phone-moon-glow.png`     | `assets-src/snow/dark/phone/moon-glow.jpg`     | 756x1344                                           | Dark       | A small cool halo around the crescent moon.                                                                                                                                             |
| `dark-phone-branch.png`        | `assets-src/snow/dark/phone/branch.jpg`        | 756x1344                                           | Dark       | The big snow-laden branch at the top-left (frosted blossoms in the night).                                                                                                              |
| `dark-phone-pines.png`         | `assets-src/snow/dark/phone/pines.jpg`         | 756x1344                                           | Dark       | The snow-covered conifers in front: big pines at the left, tall pines at the right of the cabin.                                                                                        |
| `dark-phone-bush-front.png`    | `assets-src/snow/dark/phone/bush-front.jpg`    | 756x1344                                           | Dark       | The foreground red-berry bush at the bottom-left.                                                                                                                                       |
| `dark-tablet-base.png`         | `assets-src/snow/base-dark-tablet.jpg`         | 864x1152                                           | Dark       | recomposed base                                                                                                                                                                         |
| `dark-tablet-plate.png`        | `assets-src/snow/dark/tablet/plate.jpg`        | 864x1152                                           | Dark       | The calm base of the Snow Dark scene: midnight sky with tiny stars, crescent moon, snowy mountains, distant dark forest, cabin, lantern post, pier, rocks, snow banks, still dark lake. |
| `dark-tablet-clouds-far.png`   | `assets-src/snow/dark/tablet/clouds-far.jpg`   | 864x1152                                           | Dark       | Faint small clouds high in the night sky.                                                                                                                                               |
| `dark-tablet-clouds-near.png`  | `assets-src/snow/dark/tablet/clouds-near.jpg`  | 864x1152                                           | Dark       | The larger cloud clusters on the right edge of the sky.                                                                                                                                 |
| `dark-tablet-mist.png`         | `assets-src/snow/dark/tablet/mist.jpg`         | 864x1152                                           | Dark       | Low valley mist between the mountain and the forest, and over the lake shore.                                                                                                           |
| `dark-tablet-lake.png`         | `assets-src/snow/dark/tablet/lake.jpg`         | 864x1152                                           | Dark       | The dark lake and its reflections (mountain, pines, cabin, the amber window streaks, sky, floating ice).                                                                                |
| `dark-tablet-glow-warm.png`    | `assets-src/snow/dark/tablet/glow-warm.jpg`    | 864x1152                                           | Dark       | Warm glow of the lantern and the cabin windows.                                                                                                                                         |
| `dark-tablet-aurora.png`       | `assets-src/snow/dark/tablet/aurora.jpg`       | 864x1152                                           | Dark       | The northern lights: dim emerald and teal ribbons across the sky.                                                                                                                       |
| `dark-tablet-moon-glow.png`    | `assets-src/snow/dark/tablet/moon-glow.jpg`    | 864x1152                                           | Dark       | A small cool halo around the crescent moon.                                                                                                                                             |
| `dark-tablet-branch.png`       | `assets-src/snow/dark/tablet/branch.jpg`       | 864x1152                                           | Dark       | The big snow-laden branch at the top-left (frosted blossoms in the night).                                                                                                              |
| `dark-tablet-pines.png`        | `assets-src/snow/dark/tablet/pines.jpg`        | 864x1152                                           | Dark       | The snow-covered conifers in front: big pines at the left, tall pines at the right of the cabin.                                                                                        |
| `dark-tablet-bush-front.png`   | `assets-src/snow/dark/tablet/bush-front.jpg`   | 864x1152                                           | Dark       | The foreground red-berry bush at the bottom-left.                                                                                                                                       |
| `dark-wide-base.png`           | `assets-src/snow/base-dark-wide.jpg`           | 1344x756                                           | Dark       | recomposed base                                                                                                                                                                         |
| `dark-wide-plate.png`          | `assets-src/snow/dark/wide/plate.jpg`          | 1344x756                                           | Dark       | The calm base of the Snow Dark scene: midnight sky with tiny stars, crescent moon, snowy mountains, distant dark forest, cabin, lantern post, pier, rocks, snow banks, still dark lake. |
| `dark-wide-clouds-far.png`     | `assets-src/snow/dark/wide/clouds-far.jpg`     | 1344x756                                           | Dark       | Faint small clouds high in the night sky.                                                                                                                                               |
| `dark-wide-clouds-near.png`    | `assets-src/snow/dark/wide/clouds-near.jpg`    | 1344x756                                           | Dark       | The larger cloud clusters on the right edge of the sky.                                                                                                                                 |
| `dark-wide-mist.png`           | `assets-src/snow/dark/wide/mist.jpg`           | 1344x756                                           | Dark       | Low valley mist between the mountain and the forest, and over the lake shore.                                                                                                           |
| `dark-wide-lake.png`           | `assets-src/snow/dark/wide/lake.jpg`           | 1344x756                                           | Dark       | The dark lake and its reflections (mountain, pines, cabin, the amber window streaks, sky, floating ice).                                                                                |
| `dark-wide-glow-warm.png`      | `assets-src/snow/dark/wide/glow-warm.jpg`      | 1344x756                                           | Dark       | Warm glow of the lantern and the cabin windows.                                                                                                                                         |
| `dark-wide-aurora.png`         | `assets-src/snow/dark/wide/aurora.jpg`         | 1344x756                                           | Dark       | The northern lights: dim emerald and teal ribbons across the sky.                                                                                                                       |
| `dark-wide-moon-glow.png`      | `assets-src/snow/dark/wide/moon-glow.jpg`      | 1344x756                                           | Dark       | A small cool halo around the crescent moon.                                                                                                                                             |
| `dark-wide-branch.png`         | `assets-src/snow/dark/wide/branch.jpg`         | 1344x756                                           | Dark       | The big snow-laden branch at the top-left (frosted blossoms in the night).                                                                                                              |
| `dark-wide-pines.png`          | `assets-src/snow/dark/wide/pines.jpg`          | 1344x756                                           | Dark       | The snow-covered conifers in front: big pines at the left, tall pines at the right of the cabin.                                                                                        |
| `dark-wide-bush-front.png`     | `assets-src/snow/dark/wide/bush-front.jpg`     | 1344x756                                           | Dark       | The foreground red-berry bush at the bottom-left.                                                                                                                                       |
| `snow-flakes.png`              | `assets-src/snow/extras/snow-flakes.jpg`       | PNG, 1280x128, 10 sprites of 128x128 in one row    | Both       | The falling snow. The app draws hundreds of these at three depths: the small soft round ones far away, the crystals and clumps close up. Wind slants and spins them.                    |
| `snow-drift.png`               | `assets-src/snow/extras/snow-drift.jpg`        | PNG, 1536x256                                      | Both       | Ground-level snow blown along the snow banks by the wind: thin wisps that slide across the lower fifth of the screen.                                                                   |
| `sparkles.png`                 | `assets-src/snow/extras/sparkles.jpg`          | PNG, 768x128, 6 frames of 128x128 in one row       | Both       | Tiny ice glints on the frozen lake and the snow, and at a button corner when it is pressed. Each glint plays the 6 frames once.                                                         |
| `smoke-puffs.png`              | `assets-src/snow/extras/smoke-puffs.jpg`       | PNG, 1024x256, 4 puffs of 256x256 in one row       | Both       | The chimney smoke. A few puffs rise from the cabin chimney, grow, drift with the wind and fade.                                                                                         |
| `birds.png`                    | `assets-src/snow/extras/birds.jpg`             | PNG, 768x128, 6 frames of 128x128 in one row       | Light only | A few small birds that cross the light sky once in a while in Full motion. Adds life. Skipped in Dark.                                                                                  |
| `frost-corner.png`             | `assets-src/snow/extras/frost-corner.jpg`      | PNG, 1024x1024                                     | Both       | Frost creeping in from the screen corners (Frost effects, Full motion, after a quiet moment) and a small version as a card corner accent.                                               |
| `frost-glass.png`              | `assets-src/snow/extras/frost-glass.jpg`       | PNG, 640x640                                       | Both       | The texture of secondary buttons and chips: frosted glass. Blended softly so it works in Light and in Dark.                                                                             |
| `button-light-tile.png`        | `assets-src/snow/extras/button-light-tile.jpg` | PNG, 1024x256                                      | Light      | The surface of main buttons in Snow Light: pearl satin with faint crystal facets. Multiplied over the button's blue gradient, so the blue stays.                                        |
| `button-dark-tile.png`         | `assets-src/snow/extras/button-dark-tile.jpg`  | PNG, 1024x256                                      | Dark       | The surface of main buttons in Snow Dark: fine silver ice glints over the icy blue button. Added as light on top.                                                                       |
| `snow-burst.png`               | `assets-src/snow/extras/snow-burst.jpg`        | PNG, 1280x128, 10 sprites of 128x128 in one row    | Both       | The burst of snow thrown out of a main button when it is pressed (the app flies 8 of them with real physics).                                                                           |
| `frost-ring.png`               | `assets-src/snow/extras/frost-ring.jpg`        | PNG, 1152x192, 6 frames of 192x192 in one row      | Both       | Frost that spreads in a ring around the finger for a moment when a main button is pressed (Frost effects).                                                                              |
| `progress-ice.png`             | `assets-src/snow/extras/progress-ice.jpg`      | PNG, 960x96                                        | Both       | Inside progress bars: a cool streak of light with tiny crystals runs along the filled part.                                                                                             |
| `empty-light.png`              | `assets-src/snow/extras/empty-light.jpg`       | PNG, 512x512                                       | Light      | The picture shown on empty screens (no questions yet, nothing to review) in Snow Light.                                                                                                 |
| `empty-dark.png`               | `assets-src/snow/extras/empty-dark.jpg`        | PNG, 512x512                                       | Dark       | The picture shown on empty screens in Snow Dark.                                                                                                                                        |
| `wind-loop.ogg/.mp3`           | `assets-src/snow/audio/wind-loop.*`            | 60 s, seamless loop                                | Both       | Base ambience: gentle winter wind.                                                                                                                                                      |
| `snowfall-loop.ogg/.mp3`       | `assets-src/snow/audio/snowfall-loop.*`        | 45 s, seamless loop                                | Both       | Soft snowfall ambience: the hush of snow.                                                                                                                                               |
| `hearth-loop.ogg/.mp3`         | `assets-src/snow/audio/hearth-loop.*`          | 45 s, seamless loop                                | Both       | Distant warm hearth from the cabin. Optional extra ambience.                                                                                                                            |
| `far-gust.ogg/.mp3`            | `assets-src/snow/audio/far-gust.*`             | 6 s, one shot (2 variants: far-gust-1, far-gust-2) | Both       | A rare far gust of wind that passes now and then, played while the wind in the scene gusts.                                                                                             |
| `ice-creak.ogg/.mp3`           | `assets-src/snow/audio/ice-creak.*`            | 1.5 to 3 s each, 3 variants (ice-creak-1..3)       | Both       | An occasional soft creak from the frozen lake (rare, Full only).                                                                                                                        |
| `snow-crunch.ogg/.mp3`         | `assets-src/snow/audio/snow-crunch.*`          | 0.3 to 0.4 s each, 3 variants (snow-crunch-1..3)   | Both       | Soft interface sound when a main button is pressed (UI sounds on).                                                                                                                      |
| `chime-soft.ogg/.mp3`          | `assets-src/snow/audio/chime-soft.*`           | 0.8 s                                              | Both       | A quiet glassy chime for small confirmations (UI sounds on).                                                                                                                            |
| `chime-success.ogg/.mp3`       | `assets-src/snow/audio/chime-success.*`        | 1.2 s                                              | Both       | A slightly warmer chime for a good result (UI sounds on).                                                                                                                               |
