/**
 * What the Forest scene is made of. Positions are in the picture's own space: x and y from 0 to 1
 * across the 756 x 1344 phone pictures (public/themes/forest/<mode>/<layer>.webp, made by
 * scripts/forest-layers.py). Opacities at rest match the flat picture used when motion is Off.
 */
export type Mode = "light" | "dark";

export const IMG_W = 756;
export const IMG_H = 1344;
export const ASPECT = IMG_W / IMG_H;

export interface Bender {
  /** Picture file (without .webp). */
  file: string;
  /** Where it is fixed: a corner of a branch, or the ground for plants. */
  anchor: [number, number];
  /** How far along it bends, in picture heights from the anchor. */
  reach: number;
  /** Plants stand on the ground (bend grows with height); branches hang from a corner. */
  kind: "branch" | "plant";
  /** Swings per second on its own, and how quickly it settles. */
  freq: number;
  damping: number;
  /** How far the free end moves in a steady wind, in picture widths. */
  sway: number;
  /** Seconds a gust takes to arrive here; the wind blows left to right. */
  delay: number;
  /** Depth for parallax: 0 far away, 1 close. */
  depth: number;
}

export interface ModeConfig {
  benders: Bender[];
  /** Soft layers drawn in this order (they exist for both modes unless noted). */
  clouds: { opacity: number; speed: number; depth: number };
  fogFar: { opacity: number; sway: number; depth: number };
  fogNear: { opacity: number; speed: number; depth: number };
  rays?: { opacity: number; origin: [number, number] };
  river: { depth: number; ripple: number; glint: number; tint: [number, number, number] };
  /** A waterfall inside the river layer: x0, y0, x1, y1. */
  fall?: [number, number, number, number];
  /** The sun: centre and size in picture heights, and glow colour. */
  sun: { at: [number, number]; radius: number; color: [number, number, number]; strength: number };
  /** Drifting lights: fireflies at dusk, pollen in the day. */
  specks: { count: number; color: [number, number, number]; size: number; blink: boolean };
}

export const CONFIG: Record<Mode, ModeConfig> = {
  light: {
    benders: [
      {
        file: "branch-left",
        anchor: [0.0, 0.0],
        reach: 0.52,
        kind: "branch",
        freq: 0.55,
        damping: 0.16,
        sway: 0.03,
        delay: 0,
        depth: 0.8,
      },
      {
        file: "branch-right",
        anchor: [1.0, 0.0],
        reach: 0.42,
        kind: "branch",
        freq: 0.7,
        damping: 0.18,
        sway: 0.026,
        delay: 0.5,
        depth: 0.8,
      },
      {
        file: "plants-left",
        anchor: [0.25, 1.0],
        reach: 0.3,
        kind: "plant",
        freq: 0.95,
        damping: 0.2,
        sway: 0.016,
        delay: 0.3,
        depth: 1,
      },
      {
        file: "plants-right",
        anchor: [0.85, 1.0],
        reach: 0.18,
        kind: "plant",
        freq: 1.25,
        damping: 0.22,
        sway: 0.016,
        delay: 0.7,
        depth: 1,
      },
    ],
    clouds: { opacity: 0.9, speed: 0.0035, depth: 0.05 },
    fogFar: { opacity: 0.75, sway: 0.012, depth: 0.2 },
    fogNear: { opacity: 0.7, speed: 0.006, depth: 0.45 },
    rays: { opacity: 0.45, origin: [0.04, 0.01] },
    river: { depth: 0.15, ripple: 1, glint: 0.55, tint: [1, 0.98, 0.86] },
    sun: { at: [0.17, 0.1], radius: 0.3, color: [1.0, 0.95, 0.7], strength: 0.13 },
    specks: { count: 16, color: [1, 0.97, 0.8], size: 2.2, blink: false },
  },
  dark: {
    benders: [
      {
        file: "branch-left",
        anchor: [0.0, 0.0],
        reach: 0.52,
        kind: "branch",
        freq: 0.5,
        damping: 0.16,
        sway: 0.026,
        delay: 0,
        depth: 0.8,
      },
      {
        file: "plants-left",
        anchor: [0.08, 1.0],
        reach: 0.34,
        kind: "plant",
        freq: 0.9,
        damping: 0.2,
        sway: 0.015,
        delay: 0.3,
        depth: 1,
      },
    ],
    clouds: { opacity: 0.9, speed: 0.003, depth: 0.05 },
    fogFar: { opacity: 0.75, sway: 0.012, depth: 0.2 },
    fogNear: { opacity: 0.7, speed: 0.006, depth: 0.45 },
    river: { depth: 0.15, ripple: 1, glint: 0.7, tint: [1, 0.78, 0.5] },
    fall: [0.655, 0.855, 0.875, 0.905],
    sun: { at: [0.311, 0.465], radius: 0.26, color: [1.0, 0.55, 0.2], strength: 0.3 },
    specks: { count: 26, color: [0.85, 1, 0.45], size: 3.2, blink: true },
  },
};
