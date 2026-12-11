# Asset and animation inventory

## Assets (all free, all in the repo)

| Asset                        | Source                           | Licence     | Size              |
| ---------------------------- | -------------------------------- | ----------- | ----------------- |
| 15 font files (5 families)   | cut from the website's own fonts | SIL OFL 1.1 | about 685 KB      |
| Empty-state pictures (6)     | drawn in Dart code               | own work    | 0 bytes of images |
| Page glow, rings, icon tiles | drawn in Dart code               | own work    | 0 bytes of images |
| Launcher icon                | owner's own artwork (unchanged)  | owner       | unchanged         |

Blender and Inkscape were installed and tested (Blender renders headless), but no rendered image shipped:
code-drawn pictures follow all four themes for free and add no weight. Blender stays available if real 3D art is wanted later.

## Animations

| Where                                                                                                                                                                   | What                           | Time                                                         |
| ----------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------ | ------------------------------------------------------------ |
| Home, Progress, Focus                                                                                                                                                   | progress ring fill             | 3 x 220 ms, website easing; instant with "remove animations" |
| Every screen change                                                                                                                                                     | fade-forwards page transition  | Material default                                             |
| Games                                                                                                                                                                   | their own painters (unchanged) | unchanged                                                    |
| Not built: card press scale, count-up numbers, staggered list entry, correct/wrong answer animation. Left out so far to keep tests stable; candidates for a later pass. |
