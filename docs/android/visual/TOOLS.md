# Visual transformation: zero-cost tool report (Phase 1)

Checked on the machine that does the work (a cloud Linux container). `$0` spent. Nothing here asks for a card, an account or a trial.

## What is actually installed and working (verified by running it)

| Tool                                                                                         | Use                                                                   | Licence     | Status                                                                        |
| -------------------------------------------------------------------------------------------- | --------------------------------------------------------------------- | ----------- | ----------------------------------------------------------------------------- |
| Blender 4.0.2 (headless)                                                                     | Original 3D illustrations, rendered once to images (no 3D at runtime) | GPL, free   | Installed with `apt`; a test render succeeded (Cycles, CPU, denoiser off)     |
| Inkscape 1.2.2                                                                               | Vector art, icon cleanup, SVG to PNG                                  | GPL, free   | Installed                                                                     |
| librsvg (`rsvg-convert`), ImageMagick `convert`, Pillow, NumPy, SciPy, Matplotlib, fontTools | SVG/PNG processing, procedural textures, font conversion              | Open source | Present                                                                       |
| `cwebp`, `optipng`, `pngquant`                                                               | Small images (WebP / PNG)                                             | BSD-style   | Installed                                                                     |
| FFmpeg, Node 22, Python 3.13, Java                                                           | Helpers                                                               | Open source | Present                                                                       |
| Flutter + Dart                                                                               | Build and tests                                                       | BSD         | **Not in this machine; runs in GitHub Actions CI** (as for the whole project) |

## Not available here, and what replaces it

| Wanted                                                             | Reality                                                                                  | Free replacement                                                                                                                                                                                                                                |
| ------------------------------------------------------------------ | ---------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Android Emulator / ADB / real device                               | Not available in this cloud machine, and no phone is attached                            | CI renders real screens with Flutter's test renderer and saves PNGs into `docs/android/screenshots/`; I open and inspect them. It is not a phone, so frame rate, touch feel, notches and the system bars are only checked on the owner's phone. |
| Performance profiling (DevTools, frame times)                      | Needs a device                                                                           | Conservative effects (no live blur on scrolling lists, pre-rendered 3D, small images), plus asking the owner to try the test APK on the phone; honest "not profiled" in the report.                                                             |
| Krita, GIMP                                                        | Not installed (GUI painting apps)                                                        | Not needed: Pillow/ImageMagick/Blender cover textures and compositing from scripts. Can be installed with `apt` if wanted.                                                                                                                      |
| Figma (and its MCP), Rive editor, Lottie authoring (After Effects) | Need an account and a GUI editor; I cannot operate them here, and free tiers have limits | Design lives in code: one tokens file + the screenshots. Motion uses Flutter's own animation system (no new package). A Rive/Lottie runtime would add a dependency without a way for me to author or test the files, so it is not used.         |
| Penpot, Excalidraw                                                 | Browser tools                                                                            | Not needed.                                                                                                                                                                                                                                     |
| Poly Haven / Kenney assets                                         | Download sites; the cloud machine's network only reaches package registries and GitHub   | Original assets made in Blender/Inkscape instead (also avoids licence checking).                                                                                                                                                                |

## Free assets that need no download

The website's repository already contains fonts under open licences: Inter, Fraunces, Nunito Sans, Space Grotesk, JetBrains Mono (variable). They are converted to `.ttf` for Flutter with fontTools. Their licences (SIL OFL) will be copied next to the fonts.

## Owner actions needed

None for tools. Everything above is already set up in the cloud machine and CI. Later, after screens are redone: install the new test APK on the phone and tell me what feels slow or looks wrong (that is the only real-device check).

## Known limits

- No emulator, so no touch-feel, no 60 FPS measurement, no system-bar look. Only CI-rendered screenshots.
- Blender runs on CPU: renders are small (about 1024 px) and few. Fine for 10 to 20 illustrations.
- Free-tier cloud services are not used at all.
