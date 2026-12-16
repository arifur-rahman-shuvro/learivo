/**
 * What the Forest scene is made of. Positions are in the picture's own space: x and y from 0 to 1
 * across the picture. There are two sets of pictures, both made by scripts/forest-layers.py:
 *   phone  756 x 1344 portrait   public/themes/forest/<mode>/<layer>.webp
 *   wide   1344 x 756 landscape  public/themes/forest/<mode>-wide/<layer>.webp
 *   tablet  864 x 1152 portrait  public/themes/forest/<mode>-tablet/<layer>.webp
 * Opacities at rest match the flat picture used when motion is Off.
 */
export type Mode = "light" | "dark";
export type Layout = "phone" | "wide" | "tablet";

export const SIZE: Record<Layout, { w: number; h: number }> = {
  phone: { w: 756, h: 1344 },
  wide: { w: 1344, h: 756 },
  tablet: { w: 864, h: 1152 },
};
export const IMG_W = SIZE.phone.w;
export const IMG_H = SIZE.phone.h;
export const ASPECT = IMG_W / IMG_H;

/** Where a layout's pictures live, below public/themes/forest/. */
export const folderFor = (layout: Layout, mode: Mode) =>
  layout === "phone" ? mode : `${mode}-${layout}`;

/**
 * The set whose own shape is nearest the screen: the boundaries are the geometric means of the
 * sets' shapes (0.5625, 0.75 and 1.7778), so the picture is cropped about equally either way.
 */
export function shapeFor(ratio: number): Layout {
  if (ratio <= 0.65) return "phone";
  return ratio <= 1.15 ? "tablet" : "wide";
}

/**
 * When the screen is shorter than the picture, which part is kept: 0 the top, 1 the bottom. Dark
 * keeps the river and waterfall at the bottom; light keeps the sun at the top (so the middle).
 * scene.css uses the same numbers for the flat picture.
 */
export const FOCUS_Y: Record<Mode, number> = { light: 0.5, dark: 0.8 };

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
  /**
   * Sideways speeds are written for the phone picture. A wide picture has more pixels across, so
   * they are multiplied by this to look equally fast on screen (1 phone, 0.866 tablet, 0.5625 wide).
   */
  kx: number;
  /** Birds crossing the sky: height band, speed (picture widths per second) and size (picture heights). */
  birds: { y: [number, number]; speed: [number, number]; size: number };
  /** Butterflies (light only): where each wanders (centre and half-size) and their size. */
  flies: { c: [number, number]; rx: number; ry: number }[];
  flySize: number;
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

const PHONE: Record<Mode, ModeConfig> = {
  light: {
    kx: 1,
    birds: { y: [0.1, 0.34], speed: [0.05, 0.08], size: 0.05 },
    flies: [
      { c: [0.3, 0.76], rx: 0.2, ry: 0.07 },
      { c: [0.7, 0.68], rx: 0.2, ry: 0.07 },
    ],
    flySize: 0.034,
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
    kx: 1,
    birds: { y: [0.1, 0.34], speed: [0.05, 0.08], size: 0.05 },
    flies: [],
    flySize: 0.034,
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

/** The landscape set. Anchors and reaches were measured from the layer pictures. */
const WIDE: Record<Mode, ModeConfig> = {
  light: {
    kx: 0.5625,
    birds: { y: [0.08, 0.3], speed: [0.03, 0.045], size: 0.06 },
    flies: [
      { c: [0.2, 0.8], rx: 0.08, ry: 0.06 },
      { c: [0.8, 0.7], rx: 0.09, ry: 0.08 },
    ],
    flySize: 0.04,
    benders: [
      {
        file: "branch-left",
        anchor: [0, 0],
        reach: 0.64,
        kind: "branch",
        freq: 0.55,
        damping: 0.16,
        sway: 0.017,
        delay: 0,
        depth: 0.8,
      },
      {
        file: "branch-right",
        anchor: [1, 0],
        reach: 0.62,
        kind: "branch",
        freq: 0.7,
        damping: 0.18,
        sway: 0.015,
        delay: 0.5,
        depth: 0.8,
      },
      {
        file: "plants-left",
        anchor: [0.19, 1],
        reach: 0.34,
        kind: "plant",
        freq: 0.95,
        damping: 0.2,
        sway: 0.009,
        delay: 0.3,
        depth: 1,
      },
      {
        file: "plants-right",
        anchor: [0.77, 1],
        reach: 0.55,
        kind: "plant",
        freq: 1.25,
        damping: 0.22,
        sway: 0.009,
        delay: 0.7,
        depth: 1,
      },
    ],
    clouds: { opacity: 0.9, speed: 0.002, depth: 0.05 },
    fogFar: { opacity: 0.55, sway: 0.007, depth: 0.2 },
    fogNear: { opacity: 0.5, speed: 0.0034, depth: 0.45 },
    rays: { opacity: 0.45, origin: [0.164, 0.09] },
    river: { depth: 0.15, ripple: 1, glint: 0.55, tint: [1, 0.98, 0.86] },
    sun: { at: [0.164, 0.09], radius: 0.3, color: [1.0, 0.95, 0.7], strength: 0.13 },
    specks: { count: 22, color: [1, 0.97, 0.8], size: 2.2, blink: false },
  },
  dark: {
    kx: 0.5625,
    birds: { y: [0.08, 0.3], speed: [0.03, 0.045], size: 0.06 },
    flies: [],
    flySize: 0.04,
    benders: [
      {
        file: "branch-left",
        anchor: [0, 0],
        reach: 0.72,
        kind: "branch",
        freq: 0.5,
        damping: 0.16,
        sway: 0.015,
        delay: 0,
        depth: 0.8,
      },
      {
        file: "plants-left",
        anchor: [0.2, 1],
        reach: 0.38,
        kind: "plant",
        freq: 0.9,
        damping: 0.2,
        sway: 0.009,
        delay: 0.3,
        depth: 1,
      },
    ],
    clouds: { opacity: 0.9, speed: 0.0017, depth: 0.05 },
    fogFar: { opacity: 0.75, sway: 0.007, depth: 0.2 },
    fogNear: { opacity: 0.7, speed: 0.0034, depth: 0.45 },
    river: { depth: 0.15, ripple: 1, glint: 0.7, tint: [1, 0.78, 0.5] },
    fall: [0.695, 0.83, 0.785, 0.915],
    sun: { at: [0.327, 0.513], radius: 0.24, color: [1.0, 0.55, 0.2], strength: 0.3 },
    specks: { count: 34, color: [0.85, 1, 0.45], size: 3.2, blink: true },
  },
};

/** The 3:4 portrait set (tablets held upright). Anchors and reaches were measured from the layer pictures. */
const TABLET: Record<Mode, ModeConfig> = {
  light: {
    kx: 0.866,
    birds: { y: [0.1, 0.32], speed: [0.042, 0.068], size: 0.05 },
    flies: [
      { c: [0.3, 0.78], rx: 0.16, ry: 0.06 },
      { c: [0.7, 0.7], rx: 0.16, ry: 0.07 },
    ],
    flySize: 0.036,
    benders: [
      {
        file: "branch-left",
        anchor: [0, 0],
        reach: 0.46,
        kind: "branch",
        freq: 0.55,
        damping: 0.16,
        sway: 0.026,
        delay: 0,
        depth: 0.8,
      },
      {
        file: "branch-right",
        anchor: [1, 0],
        reach: 0.46,
        kind: "branch",
        freq: 0.7,
        damping: 0.18,
        sway: 0.023,
        delay: 0.5,
        depth: 0.8,
      },
      {
        file: "plants-left",
        anchor: [0.2, 1],
        reach: 0.31,
        kind: "plant",
        freq: 0.95,
        damping: 0.2,
        sway: 0.014,
        delay: 0.3,
        depth: 1,
      },
      {
        file: "plants-right",
        anchor: [0.8, 1],
        reach: 0.4,
        kind: "plant",
        freq: 1.25,
        damping: 0.22,
        sway: 0.014,
        delay: 0.7,
        depth: 1,
      },
    ],
    clouds: { opacity: 0.9, speed: 0.003, depth: 0.05 },
    fogFar: { opacity: 0.75, sway: 0.01, depth: 0.2 },
    fogNear: { opacity: 0.7, speed: 0.0052, depth: 0.45 },
    rays: { opacity: 0.45, origin: [0.15, 0.087] },
    river: { depth: 0.15, ripple: 1, glint: 0.55, tint: [1, 0.98, 0.86] },
    sun: { at: [0.15, 0.087], radius: 0.28, color: [1.0, 0.95, 0.7], strength: 0.13 },
    specks: { count: 20, color: [1, 0.97, 0.8], size: 2.2, blink: false },
  },
  dark: {
    kx: 0.866,
    birds: { y: [0.1, 0.32], speed: [0.042, 0.068], size: 0.05 },
    flies: [],
    flySize: 0.036,
    benders: [
      {
        file: "branch-left",
        anchor: [0, 0],
        reach: 0.58,
        kind: "branch",
        freq: 0.5,
        damping: 0.16,
        sway: 0.022,
        delay: 0,
        depth: 0.8,
      },
      {
        file: "plants-left",
        anchor: [0.2, 1],
        reach: 0.33,
        kind: "plant",
        freq: 0.9,
        damping: 0.2,
        sway: 0.013,
        delay: 0.3,
        depth: 1,
      },
    ],
    clouds: { opacity: 0.9, speed: 0.0026, depth: 0.05 },
    fogFar: { opacity: 0.75, sway: 0.01, depth: 0.2 },
    fogNear: { opacity: 0.7, speed: 0.0052, depth: 0.45 },
    river: { depth: 0.15, ripple: 1, glint: 0.7, tint: [1, 0.78, 0.5] },
    fall: [0.642, 0.875, 0.84, 0.925],
    sun: { at: [0.341, 0.478], radius: 0.25, color: [1.0, 0.55, 0.2], strength: 0.3 },
    specks: { count: 30, color: [0.85, 1, 0.45], size: 3.2, blink: true },
  },
};

export const CONFIG: Record<Layout, Record<Mode, ModeConfig>> = {
  phone: PHONE,
  wide: WIDE,
  tablet: TABLET,
};
