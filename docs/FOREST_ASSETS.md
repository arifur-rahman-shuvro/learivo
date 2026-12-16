# Forest layered assets: what to generate

See `docs/FOREST_PROMPTS.md` for one prompt per file.

Goal: every part of the Forest scene as its own picture so the app can animate each part
(wind in branches, drifting clouds and fog, river flow, falling leaves, parallax, animated buttons).
Upload the files into `public/themes/forest-layers/` (GitHub: Add file → Upload files, up to 100 files per commit).

## Sets and canvas sizes

Every layer of a set uses the SAME canvas, so they line up 1:1.

| Size   | Canvas      | Ratio |
| ------ | ----------- | ----- |
| phone  | 1080 x 1920 | 9:16  |
| tablet | 1536 x 2048 | 3:4   |
| wide   | 1920 x 1080 | 16:9  |

Two modes (light, dark) x three sizes = 6 sets. Order: phone, then wide, then tablet.
File name: `{mode}-{size}-{layer}.png`.

## Layers

| Layer                                                     | Light |     Dark     | Background to ask for |
| --------------------------------------------------------- | :---: | :----------: | --------------------- |
| `plate` (scene without the layers below, fully filled in) |  yes  |     yes      | normal picture        |
| `clouds`                                                  |  yes  | yes (sunset) | pure black #000000    |
| `fog-far`, `fog-near` (seamless left-right)               |  yes  |     yes      | pure black            |
| `branch-left`, `branch-right`                             | both  |  left only   | magenta #FF00FF       |
| `river`                                                   |  yes  |     yes      | magenta               |
| `waterfall`                                               |  no   |     yes      | magenta               |
| `plants-left`, `plants-right`                             | both  |  left only   | magenta               |
| `rays` (optional)                                         |  yes  |      no      | pure black            |

About 9 files per light set and 8 per dark set.

## Master prompt (use image-edit mode with the current picture as reference)

> Using the attached image as exact reference (same canvas size, same framing, same scale, every element in exactly the same position), output ONLY <LAYER> on a flat pure magenta (#FF00FF) background [pure black #000000 for soft layers]. Do not add, move, resize or restyle anything. No shadows on the background, no text, no border.

Per-layer additions:

- plate: "Remove clouds, fog/mist, hanging branches and foreground plants. Fill the holes naturally. Keep sun, mountains, trees, river, rocks and lighting identical."
- clouds: "Only the soft clouds, nothing else, on pure black."
- fog-far / fog-near: "Only the mist, far layer / near layer, horizontally seamless, on pure black."
- branch-left / branch-right: "Only the hanging leafy branch in the top-left / top-right corner."
- river / waterfall: "Only the water surface (river) / falling water (waterfall)."
- plants-left / plants-right: "Only the foreground ferns, leaves and flowers at the left / right."
- rays: "Only the soft sunbeams (god rays) on pure black."

## Extras (single set)

- Falling-leaf sprite sheet: 8 different leaves, 512 px each, on magenta.
- Birds / butterflies / fireflies sprites, on magenta.

## Button assets

- Seamless leaf-pattern tile, white on black: 1024 x 256 (light and dark versions).
- Leaf-burst sprite sheet: 6 tiny leaves, 128 px, on magenta (press / confirm).
- Vine / sprout ornaments for button ends: 256 x 128, on magenta.
- Seamless flowing progress-bar fill tile.
- Optional card corner-vine ornament and a loading-spinner leaf.

Soft layers on black: the app turns brightness into transparency. Hard-edged layers on magenta: the app keys the magenta out.

## Motion rules in the app

Background motion is Off by default (Settings → Appearance → Background motion: Off / Subtle / Full).
There are no device restrictions; once chosen, it runs on every device. It still pauses when the tab is hidden.

## Offline copy

Everything under `public/themes/forest/` (and `themes/forest-button-texture.webp`) is listed in `/forest-offline.json` at build time and can be saved by the student for offline use (see `DESIGN_SYSTEM.md`, "Forest offline download"). A new or replaced picture is picked up with no extra step; devices that saved Forest fetch only the changed files.

## Forest sound

Sound is Off by default (Settings → Appearance → Forest card → Settings → Sound effects). It is synthesized
on the device (Web Audio, `src/ui-kit/themes/sound/`), so no files are needed. Optional real recordings
replace the matching synthesized layer. Put them in `public/themes/forest/sound/` as mp3 (loops of 20 to 60 s,
no silence at the ends, mono or stereo, about 96 to 128 kbps, free for commercial use):

| File              | Replaces                                             | Search words         |
| ----------------- | ---------------------------------------------------- | -------------------- |
| `wind.mp3`        | wind bed (volume and swell still follow the wind)    | forest wind loop     |
| `water-light.mp3` | daytime stream                                       | stream water loop    |
| `water-dark.mp3`  | night waterfall                                      | waterfall loop       |
| `birds-light.mp3` | daytime birds (random calls and crossing birds stop) | forest birds morning |
| `night-dark.mp3`  | crickets                                             | night crickets loop  |

A file that is missing, not audio or cannot be decoded is ignored and the synthesized sound plays.

## Status (2026-12-14)

Phone sets (light 10 layers, dark 7 layers) were received through chat and are processed into `public/themes/forest/`; originals are in `assets-src/forest/phone/`. The dark `waterfall` file is a different, larger picture that does not line up with the dark plate, so it is unused (the waterfall is animated inside the river layer). The wide set (light 10 layers, dark 7 layers, 1344x756) was received through chat the same way: originals in `assets-src/forest/wide/`, processed into `public/themes/forest/{light,dark}-wide/` by `python3 scripts/forest-layers.py --wide`; the dark wide `waterfall` file is unused for the same reason. The old `forest-bg-*-wide.webp` stills were removed. The tablet set (light 10 layers, dark 7 layers, 864x1152, 3:4) was received through chat the same way: originals in `assets-src/forest/tablet/`, processed into `public/themes/forest/{light,dark}-tablet/` by `python3 scripts/forest-layers.py --tablet`; its dark `waterfall` file is unused. All three sets were regenerated with a cleaner edge colour (less pink fringe on thin leaves).
