/**
 * What the Thunderstorm scene is made of. Pictures are made by scripts/storm-layers.py:
 *   public/themes/storm/<size>/<layer>.webp (and flat.webp for motion Off).
 * The phone (756 x 1344), tablet (864 x 1152) and wide (1344 x 756) sets all exist.
 */
import { shapeFor, type Layout } from "../forest/config.ts";

export type { Layout };

export const SIZE: Record<Layout, { w: number; h: number }> = {
  phone: { w: 756, h: 1344 },
  wide: { w: 1344, h: 756 },
  tablet: { w: 864, h: 1152 },
};

/** Sets that have pictures. */
export const AVAILABLE: Layout[] = ["phone", "tablet", "wide"];

/** The set to use for a screen of this width over height. */
export function setFor(ratio: number): Layout {
  const want = shapeFor(ratio);
  return AVAILABLE.includes(want) ? want : "phone";
}

/**
 * Switching between sets near a boundary (0.65 and 1.15) would reload the pictures again and again
 * while a window is dragged or a foldable opens, so a set that is already showing is kept for a
 * little way past the boundary.
 */
export function setForStable(ratio: number, prev: Layout): Layout {
  const near = [0.65, 1.15].some((t) => Math.abs(ratio - t) < 0.05);
  return near && AVAILABLE.includes(prev) ? prev : setFor(ratio);
}

/** Which part of the picture is kept when it is cropped: 0 left/top, 1 right/bottom. The storm sits right of centre. */
export const FOCUS = { x: 0.58, y: 0.5 };

/**
 * The focus for a screen. A very wide screen (21:9, a window dragged flat) crops a lot of the wide
 * picture top and bottom, so it keeps more of the sea and less of the empty sky; a very narrow one
 * (a folded phone) keeps the storm on the right.
 */
export function focusFor(layout: Layout, ratio: number): { x: number; y: number } {
  if (layout === "wide" && ratio > 2)
    return { x: FOCUS.x, y: Math.min(0.72, 0.5 + (ratio - 2) * 0.3) };
  if (layout === "phone" && ratio < 0.5) return { x: 0.66, y: FOCUS.y };
  return FOCUS;
}

/** The pictures drawn by the canvas, back to front. */
export const LAYERS = [
  "plate",
  "plate-lit",
  "clouds-far",
  "clouds-far-lit",
  "clouds-near",
  "clouds-near-lit",
  "fog-far",
  "fog-near",
  "sea",
  "spray",
  "tree-left",
  "grass-left",
] as const;
export type LayerName = (typeof LAYERS)[number];

/** Opacity of each layer at rest (the same numbers as REST in scripts/storm-layers.py). */
export const REST: Partial<Record<LayerName, number>> = {
  "clouds-far": 0.85,
  "clouds-near": 0.7,
  "fog-far": 0.55,
  "fog-near": 0.42,
  spray: 0.6,
};

/** Parallax depth of each layer: 0 does not move, 1 moves the most. */
export const DEPTH: Partial<Record<LayerName, number>> = {
  "clouds-far": 0.12,
  "clouds-near": 0.3,
  "fog-far": 0.2,
  "fog-near": 0.5,
  sea: 0.35,
  spray: 0.4,
  "tree-left": 0.8,
  "grass-left": 1,
};

/** Fraction of the picture where the sea starts (from the top); only that part is rippled. */
export const SEA_TOP = 0.68;
