import type { ThemeId, Mode } from "../types.ts";

/** One ridge of hills or mountains, with optional trees standing on it. Far layers come first. */
export interface Layer {
  seed: number;
  baseY: number;
  amp: number;
  /** Craggier when higher, rolling when lower. */
  rough: number;
  color: string;
  /** A thin line of light along the top edge, on the side facing the light. */
  rim?: { color: string; opacity: number };
  trees?: { count: number; size: [number, number]; color: string };
  /** A layer in the bottom strip behind the navigation bar, where no text sits. */
  foreground?: boolean;
}

export interface Fog {
  /** Drawn just before this layer, so it sits in front of the ones behind it. */
  before: number;
  y: number;
  color: string;
  opacity: number;
  /** Seconds for one slow drift across. */
  seconds: number;
}

/** Leafy branches in the corners of a landscape. Every colour must keep text readable. */
export interface FoliageSpec {
  tones: [string, string, string];
  branch: string;
  vein: string;
  /** A soft patch of light that filters in from the top corner. */
  light: string;
}

export interface LandscapeSpec {
  kind: "landscape";
  /** Sky from the top of the screen down: [position 0 to 1, colour]. */
  sky: [number, string][];
  /** The sun or moon, with a soft glow around it. */
  light?: { cx: number; cy: number; r: number; color: string; glow: string; glowOpacity: number };
  rays?: { color: string; opacity: number };
  layers: Layer[];
  fog: Fog[];
  stars?: { count: number; color: string };
  fireflies?: { count: number; color: string };
  foliage?: FoliageSpec;
}

export interface SpaceSpec {
  kind: "space";
  sky: [number, string][];
  nebula: { cx: number; cy: number; r: number; color: string; opacity: number }[];
  planet: {
    cx: number;
    cy: number;
    r: number;
    lit: string;
    mid: string;
    dark: string;
    rim: string;
  };
  ring: { color: string; opacity: number };
  starColor: string;
}

export type SceneSpec = LandscapeSpec | SpaceSpec;

/*
 * The scenes. Depth comes the way it does in a photograph: far things are paler and bluer
 * (atmospheric haze), near things are darker and sharper; mist lies in the valleys; light comes
 * from one place and touches the edges that face it. The shapes stay flat and quiet.
 *
 * Every colour here must keep normal text readable on top of it (themes.test.ts checks that), so
 * the pictures are soft by design: they sit behind the app, they never compete with it.
 */
export const scenes: Partial<Record<ThemeId, Partial<Record<Mode, SceneSpec>>>> = {
  forest: {
    light: {
      kind: "landscape",
      sky: [
        [0, "#F1F5EC"],
        [0.4, "#EDF3E4"],
        [0.62, "#E4EDDF"],
        [1, "#DCE8D5"],
      ],
      light: { cx: 64, cy: 96, r: 24, color: "#FFFCE8", glow: "#FFF0A8", glowOpacity: 0.5 },
      rays: { color: "#FFF4C2", opacity: 0.2 },
      foliage: {
        tones: ["#BCD7B0", "#B7D3AB", "#C9DFBE"],
        branch: "#A3BF98",
        vein: "#8FB084",
        light: "rgb(255 246 200 / 0.55)",
      },
      layers: [
        { seed: 11, baseY: 470, amp: 90, rough: 0.9, color: "#DDE9D5" },
        {
          seed: 12,
          baseY: 530,
          amp: 70,
          rough: 0.85,
          color: "#D0E1C7",
          trees: { count: 90, size: [6, 11], color: "#C4D9BA" },
          rim: { color: "#F8FFE6", opacity: 0.7 },
        },
        {
          seed: 13,
          baseY: 595,
          amp: 55,
          rough: 0.8,
          color: "#C4D8BA",
          trees: { count: 56, size: [10, 18], color: "#BBD1B0" },
        },
        {
          seed: 14,
          baseY: 665,
          amp: 40,
          rough: 0.75,
          color: "#BCD2B1",
          trees: { count: 30, size: [18, 30], color: "#BCD3B0" },
        },
        {
          seed: 15,
          baseY: 748,
          amp: 28,
          rough: 0.7,
          color: "#9FBA94",
          foreground: true,
          trees: { count: 14, size: [42, 78], color: "#8EAE84" },
        },
      ],
      fog: [
        { before: 1, y: 520, color: "#F7FBEF", opacity: 0.7, seconds: 140 },
        { before: 2, y: 585, color: "#F7FBEF", opacity: 0.6, seconds: 110 },
        { before: 3, y: 655, color: "#F7FBEF", opacity: 0.55, seconds: 90 },
      ],
    },
    dark: {
      kind: "landscape",
      sky: [
        [0, "#101F17"],
        [0.45, "#132A1E"],
        [0.7, "#1A3325"],
        [1, "#16301F"],
      ],
      light: { cx: 205, cy: 26, r: 11, color: "#E8F0DC", glow: "#9FD8C0", glowOpacity: 0.32 },
      rays: { color: "#A8E0C8", opacity: 0.07 },
      stars: { count: 26, color: "#DDEBD3" },
      foliage: {
        tones: ["#1E4A32", "#235337", "#194029"],
        branch: "#2B5F41",
        vein: "#3F7F58",
        light: "rgb(128 184 138 / 0.22)",
      },
      layers: [
        { seed: 21, baseY: 480, amp: 90, rough: 0.9, color: "#1B3C2F" },
        {
          seed: 22,
          baseY: 540,
          amp: 70,
          rough: 0.85,
          color: "#173427",
          trees: { count: 90, size: [6, 11], color: "#143024" },
          rim: { color: "#9FD8C0", opacity: 0.16 },
        },
        {
          seed: 23,
          baseY: 605,
          amp: 55,
          rough: 0.8,
          color: "#122C20",
          trees: { count: 56, size: [10, 18], color: "#102619" },
        },
        {
          seed: 24,
          baseY: 672,
          amp: 40,
          rough: 0.75,
          color: "#0F2419",
          trees: { count: 30, size: [18, 30], color: "#0C1E15" },
        },
        {
          seed: 25,
          baseY: 750,
          amp: 28,
          rough: 0.7,
          color: "#09140E",
          foreground: true,
          trees: { count: 14, size: [42, 78], color: "#060E09" },
        },
      ],
      fog: [
        { before: 1, y: 530, color: "#8FD0B4", opacity: 0.1, seconds: 140 },
        { before: 2, y: 596, color: "#8FD0B4", opacity: 0.09, seconds: 110 },
        { before: 3, y: 664, color: "#8FD0B4", opacity: 0.08, seconds: 90 },
      ],
      fireflies: { count: 9, color: "#F2D58A" },
    },
  },
  default: {
    light: {
      kind: "landscape",
      sky: [
        [0, "#F8F9FC"],
        [0.5, "#EEF0FB"],
        [0.75, "#FBEEE8"],
        [1, "#F6E9E4"],
      ],
      light: { cx: 300, cy: 500, r: 24, color: "#FFF1E4", glow: "#FFC9A6", glowOpacity: 0.4 },
      layers: [
        {
          seed: 31,
          baseY: 520,
          amp: 190,
          rough: 1.15,
          color: "#E3E7F7",
          rim: { color: "#FFFFFF", opacity: 0.9 },
        },
        {
          seed: 32,
          baseY: 600,
          amp: 150,
          rough: 1.1,
          color: "#D6DCF3",
          rim: { color: "#FFFFFF", opacity: 0.8 },
        },
        {
          seed: 33,
          baseY: 690,
          amp: 110,
          rough: 1.05,
          color: "#CBD3F0",
          rim: { color: "#FFFFFF", opacity: 0.7 },
        },
        { seed: 34, baseY: 760, amp: 60, rough: 0.95, color: "#A9B3E0", foreground: true },
      ],
      fog: [
        { before: 1, y: 560, color: "#FFFFFF", opacity: 0.7, seconds: 150 },
        { before: 2, y: 650, color: "#FFFFFF", opacity: 0.6, seconds: 120 },
        { before: 3, y: 730, color: "#FFFFFF", opacity: 0.55, seconds: 100 },
      ],
    },
    dark: {
      kind: "landscape",
      sky: [
        [0, "#0D0F1E"],
        [0.55, "#14173A"],
        [0.8, "#1D2050"],
        [1, "#191C47"],
      ],
      light: { cx: 205, cy: 26, r: 11, color: "#EEF0FF", glow: "#8B8DFB", glowOpacity: 0.3 },
      stars: { count: 34, color: "#DDE0FF" },
      layers: [
        {
          seed: 41,
          baseY: 520,
          amp: 190,
          rough: 1.15,
          color: "#1E2250",
          rim: { color: "#B7B9FF", opacity: 0.4 },
        },
        {
          seed: 42,
          baseY: 600,
          amp: 150,
          rough: 1.1,
          color: "#181B44",
          rim: { color: "#B7B9FF", opacity: 0.3 },
        },
        {
          seed: 43,
          baseY: 690,
          amp: 110,
          rough: 1.05,
          color: "#12153A",
          rim: { color: "#B7B9FF", opacity: 0.22 },
        },
        { seed: 44, baseY: 760, amp: 60, rough: 0.95, color: "#0A0C24", foreground: true },
      ],
      fog: [
        { before: 1, y: 560, color: "#8B8DFB", opacity: 0.09, seconds: 150 },
        { before: 2, y: 650, color: "#8B8DFB", opacity: 0.08, seconds: 120 },
        { before: 3, y: 730, color: "#8B8DFB", opacity: 0.07, seconds: 100 },
      ],
    },
  },
  space: {
    dark: {
      kind: "space",
      sky: [
        [0, "#070A1A"],
        [0.6, "#0A0E26"],
        [1, "#0D1233"],
      ],
      nebula: [
        { cx: 70, cy: 170, r: 230, color: "#A78BFA", opacity: 0.16 },
        { cx: 340, cy: 430, r: 200, color: "#22D3EE", opacity: 0.1 },
      ],
      planet: {
        cx: 292,
        cy: 690,
        r: 170,
        lit: "#33417A",
        mid: "#192250",
        dark: "#070A1A",
        rim: "#22D3EE",
      },
      ring: { color: "#8FA0E8", opacity: 0.34 },
      starColor: "#F1F4FF",
    },
  },
};
