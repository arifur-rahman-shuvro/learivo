/**
 * What the Snow scene is made of. Pictures are made by scripts/snow-layers.py:
 *   public/themes/snow/<light|dark>/<size>/<layer>.webp (and flat.webp for motion Off).
 * Only the phone set (756 x 1344) exists so far; tablet and wide screens show it cropped.
 */
import { shapeFor, type Layout, type Mode } from "../forest/config.ts";

export type { Layout, Mode };

export const SIZE: Record<Layout, { w: number; h: number }> = {
  phone: { w: 756, h: 1344 },
  wide: { w: 1344, h: 756 },
  tablet: { w: 864, h: 1152 },
};

/** Sets that have pictures. Add "tablet" / "wide" here when their pictures are in public/themes/snow. */
export const AVAILABLE: Layout[] = ["phone"];

export function setFor(ratio: number): Layout {
  const want = shapeFor(ratio);
  return AVAILABLE.includes(want) ? want : "phone";
}

/** A set that is showing is kept a little way past a boundary (0.65, 1.15), so dragging a window does not reload pictures. */
export function setForStable(ratio: number, prev: Layout): Layout {
  const near = [0.65, 1.15].some((t) => Math.abs(ratio - t) < 0.05);
  return near && AVAILABLE.includes(prev) ? prev : setFor(ratio);
}

/** Which part of the picture is kept when it is cropped: 0 left/top, 1 right/bottom. The cabin and lake sit low and right. */
export const FOCUS = { x: 0.55, y: 0.55 };

/**
 * A landscape screen shows the tall phone picture through a short window, so it keeps the cabin
 * and the lake (low) rather than the sky. A very narrow screen keeps the middle.
 */
export function focusFor(_layout: Layout, ratio: number): { x: number; y: number } {
  if (ratio > 2) return { x: FOCUS.x, y: 0.7 };
  if (ratio > 1) return { x: FOCUS.x, y: 0.62 };
  if (ratio > 0.8) return { x: FOCUS.x, y: 0.58 };
  return FOCUS;
}

/** The pictures drawn by the canvas, back to front, for each mode. */
export const LAYERS: Record<Mode, readonly string[]> = {
  light: [
    "plate",
    "clouds-far",
    "clouds-near",
    "mist",
    "lake",
    "glow-warm",
    "sun-glow",
    "pines",
    "branch",
    "bush-front",
  ],
  dark: [
    "plate",
    "clouds-far",
    "clouds-near",
    "mist",
    "lake",
    "glow-warm",
    "aurora",
    "moon-glow",
    "pines",
    "branch",
    "bush-front",
  ],
};

/** Opacity of each layer at rest (the same numbers as REST in scripts/snow-layers.py). */
export const REST: Record<string, number> = {
  "clouds-far": 0.85,
  "clouds-near": 0.75,
  mist: 0.55,
  "glow-warm": 0.55,
  "sun-glow": 0.6,
  aurora: 0.45,
  "moon-glow": 0.8,
};

/** Parallax depth of each layer: 0 does not move, 1 moves the most. */
export const DEPTH: Record<string, number> = {
  "clouds-far": 0.12,
  "clouds-near": 0.3,
  mist: 0.25,
  lake: 0.3,
  "glow-warm": 0.35,
  "sun-glow": 0.1,
  aurora: 0.1,
  "moon-glow": 0.1,
  pines: 0.7,
  branch: 0.9,
  "bush-front": 1,
};

/** Fraction of the picture where the lake starts (from the top); only that part is rippled. */
export const LAKE_TOP: Record<Mode, number> = { light: 0.7, dark: 0.77 };

/** Chimney smoke starts here (fraction of the picture, x then y). */
export const CHIMNEY: Record<Mode, { x: number; y: number }> = {
  light: { x: 0.846, y: 0.572 },
  dark: { x: 0.794, y: 0.645 },
};

/** The trees of the "pines" layer stand at about this height (fraction of the picture), and are split into a left and a right group at PINES_SPLIT. */
export const PINES_BASE: Record<Mode, number> = { light: 0.66, dark: 0.74 };
export const PINES_SPLIT: Record<Mode, number> = { light: 0.5, dark: 0.6 };

/** Where the flat-picture strip begins for each mode: the part of the picture that is sky (for stars and shooting stars). */
export const SKY_BOTTOM: Record<Mode, number> = { light: 0.5, dark: 0.55 };
