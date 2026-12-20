/**
 * The Snow scene's rules, kept free of drawing so they can be tested: how many flakes fall for a
 * density, how the wind leans them, how they drift, how the aurora and the glows breathe, when
 * a shooting star crosses and when frost grows in the corners.
 */
export { mulberry32 } from "../storm/storm.ts";

export type Density = "light" | "normal" | "heavy";
export type Wind = "calm" | "breezy" | "gusty";
export type Aurora = "off" | "soft" | "full";

/** Flakes per million screen pixels (before the quality tier), for each of the three depths. */
const PER_MEGAPIXEL: Record<Density, { far: number; mid: number; near: number }> = {
  light: { far: 40, mid: 22, near: 7 },
  normal: { far: 80, mid: 44, near: 14 },
  heavy: { far: 140, mid: 80, near: 26 },
};

/** Counts of flakes at each depth. Reading pages get a third of them. Never fewer than a few, never more than a cap. */
export function flakeCounts(
  pixels: number,
  density: Density,
  quiet: boolean,
  scale = 1,
): { far: number; mid: number; near: number } {
  const mp = Math.max(0.15, pixels / 1_000_000);
  const q = (quiet ? 0.35 : 1) * scale;
  const per = PER_MEGAPIXEL[density];
  const n = (v: number, cap: number) => Math.min(cap, Math.max(3, Math.round(v * mp * q)));
  return { far: n(per.far, 200), mid: n(per.mid, 110), near: n(per.near, 34) };
}

/** How hard the wind pushes, as a multiple of the shared wind (calm to gusty). */
export const WIND_GAIN: Record<Wind, number> = { calm: 0.35, breezy: 1, gusty: 1.7 };

export interface Flake {
  x: number; // 0..1 across the screen
  y: number; // 0..1 down the screen
  /** Fall speed in screens per second. */
  fall: number;
  size: number; // px at unit 1
  cell: number; // which of the 10 flake pictures
  sway: number; // phase of the side-to-side drift
  spin: number;
  rot: number;
  alpha: number;
}

export const FLAKE_CELLS = 10;

const DEPTHS = {
  far: { fall: [0.035, 0.06], size: [4, 7], alpha: [0.35, 0.55] },
  mid: { fall: [0.06, 0.1], size: [7, 12], alpha: [0.55, 0.8] },
  near: { fall: [0.11, 0.18], size: [13, 24], alpha: [0.7, 0.95] },
} as const;

export type Depth = keyof typeof DEPTHS;

export function makeFlake(depth: Depth, rnd: () => number, atTop = false): Flake {
  const d = DEPTHS[depth];
  const b = (r: readonly [number, number]) => r[0] + rnd() * (r[1] - r[0]);
  return {
    x: rnd() * 1.2 - 0.1,
    y: atTop ? -0.04 - rnd() * 0.1 : rnd(),
    fall: b(d.fall),
    size: b(d.size),
    // far flakes are soft round ones; near ones show the crystals
    cell: depth === "far" ? Math.floor(rnd() * 4) : Math.floor(rnd() * FLAKE_CELLS),
    sway: rnd() * 6.28,
    spin: (rnd() - 0.5) * 1.6,
    rot: rnd() * 6.28,
    alpha: b(d.alpha),
  };
}

/** Moves a flake. `wind` is the sideways push (screens per second, left to right positive). Returns true when it left the screen and was reset. */
export function stepFlake(
  f: Flake,
  dt: number,
  wind: number,
  t: number,
  rnd: () => number,
  depth: Depth,
): boolean {
  const parallax = depth === "far" ? 0.5 : depth === "mid" ? 0.8 : 1.15;
  f.y += f.fall * dt;
  f.x += (wind * parallax + Math.sin(t * 0.9 + f.sway) * 0.012) * dt;
  f.rot += f.spin * dt;
  if (f.y > 1.04 || f.x > 1.12 || f.x < -0.12) {
    Object.assign(f, makeFlake(depth, rnd, true));
    if (wind > 0.02 && rnd() < 0.5) f.x = -0.1 + rnd() * 0.4;
    return true;
  }
  return false;
}

/** Sideways wind for flakes from the shared wind speed (about 0.15 to 1.9) and the Wind setting. Snow blows left to right. */
export function flakeWind(speed: number, wind: Wind): number {
  return 0.012 + speed * 0.03 * WIND_GAIN[wind];
}

/** Aurora brightness: 0 off, then a soft or fuller level; it breathes slowly and is never above its cap. */
export const AURORA_CAP: Record<Aurora, number> = { off: 0, soft: 0.4, full: 0.7 };
export function auroraLevel(setting: Aurora, t: number, quiet: boolean): number {
  const cap = AURORA_CAP[setting] * (quiet ? 0.6 : 1);
  const breathe = 0.7 + 0.3 * Math.sin(t * 0.11) * Math.sin(t * 0.047 + 1);
  return Math.min(cap, cap * breathe);
}

/** Window and lantern light: a calm candle flicker of 4 to 8 percent, never more. */
export function glowFlicker(t: number, quiet: boolean): number {
  const amp = quiet ? 0.04 : 0.07;
  return (
    1 +
    amp * (0.55 * Math.sin(t * 1.7) + 0.3 * Math.sin(t * 4.3 + 1.2) + 0.15 * Math.sin(t * 9.1 + 2))
  );
}

/** The low sun (Light) or the moon (Dark) breathes very slowly. */
export function celestialBreath(t: number): number {
  return 1 + 0.06 * Math.sin(t * 0.23);
}

export interface Shooting {
  x: number;
  y: number;
  /** Direction in screens per second. */
  vx: number;
  vy: number;
  /** Seconds it lasts. */
  life: number;
  /** Time it began, in seconds. */
  t0: number;
}

/** Seconds until the next shooting star: rare, and rarer on reading pages. */
export function nextShootingIn(rnd: () => number, quiet: boolean): number {
  return (40 + rnd() * 70) * (quiet ? 2.5 : 1);
}

export function makeShooting(rnd: () => number, skyBottom: number, t0: number): Shooting {
  const dir = rnd() < 0.7 ? 1 : -1;
  return {
    x: dir > 0 ? 0.05 + rnd() * 0.45 : 0.95 - rnd() * 0.45,
    y: 0.04 + rnd() * skyBottom * 0.45,
    vx: dir * (0.45 + rnd() * 0.25),
    vy: 0.16 + rnd() * 0.12,
    life: 0.9 + rnd() * 0.5,
    t0,
  };
}

/** Seconds without a touch before frost starts to grow in the corners, and how long it takes to grow. */
export const FROST_IDLE = 60;
export const FROST_GROW = 12;

/** Frost level 0..1 from the idle time. Any touch resets the idle time, and the frost melts quickly. */
export function frostLevel(idleSeconds: number): number {
  if (idleSeconds <= FROST_IDLE) return 0;
  return Math.min(1, (idleSeconds - FROST_IDLE) / FROST_GROW);
}

/** Opacity of the frost corners at their fullest: faint, so the page stays readable. */
export const FROST_MAX = 0.5;

/** The corner glints: how many twinkle at once. */
export function glintCount(pixels: number, quiet: boolean, scale = 1): number {
  if (quiet) return 0;
  return Math.round(Math.min(14, Math.max(4, pixels / 90_000)) * scale);
}
