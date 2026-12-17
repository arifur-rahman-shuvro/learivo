/**
 * The pure parts of the Midnight sky: where the stars are, how they twinkle, the shape of the
 * aurora and when a shooting star crosses. No drawing here (see skyRender.ts), so it is all tested.
 */

/** Small seedable random numbers, so the same screen always gets the same stars. */
export function mulberry32(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

export interface Star {
  /** Position as a fraction of the screen. */
  x: number;
  y: number;
  /** Depth: 0 far, 1 middle, 2 near. Nearer stars are bigger, brighter and move more with tilt. */
  z: 0 | 1 | 2;
  /** Size in CSS pixels. */
  r: number;
  phase: number;
  /** Twinkle speed in radians per second. */
  rate: number;
  /** 0 white, 1 cool blue, 2 warm. */
  tint: 0 | 1 | 2;
}

/** How many stars a screen gets: about one per 9,000 square pixels, fewer on quiet pages. */
export function starCount(w: number, h: number, quiet: boolean): number {
  const n = Math.round((w * h) / 9000);
  return Math.max(50, Math.min(260, quiet ? Math.round(n * 0.6) : n));
}

export function makeStars(count: number, seed = 7): Star[] {
  const rnd = mulberry32(seed);
  return Array.from({ length: count }, () => {
    const roll = rnd();
    const z: 0 | 1 | 2 = roll < 0.62 ? 0 : roll < 0.92 ? 1 : 2;
    const tr = rnd();
    return {
      x: rnd(),
      y: rnd(),
      z,
      r: [0.55, 0.85, 1.3][z]! + rnd() * 0.35,
      phase: rnd() * Math.PI * 2,
      rate: 0.6 + rnd() * 1.6,
      tint: tr < 0.7 ? 0 : tr < 0.88 ? 1 : 2,
    };
  });
}

/** Brightness 0 to 1 of a star at time t (seconds). A still sky uses t = 0 with `still`. */
export function starAlpha(s: Star, t: number, still = false): number {
  const base = [0.4, 0.62, 0.9][s.z]!;
  if (still) return base;
  const wave = 0.5 + 0.5 * Math.sin(t * s.rate + s.phase);
  return base * (0.55 + 0.45 * wave);
}

export interface Ribbon {
  /** Height of the middle of the ribbon as a fraction of the screen. */
  y: number;
  /** How tall the glow is, as a fraction of the screen. */
  h: number;
  /** Colour as hue in degrees. */
  hue: number;
  amp: number;
  freq: number;
  speed: number;
  /** Peak opacity. */
  alpha: number;
}

/** Three ribbons in the upper part of the sky, teal to violet. Together they light only a small part of the screen. */
export const RIBBONS: Ribbon[] = [
  { y: 0.2, h: 0.13, hue: 168, amp: 0.05, freq: 1.7, speed: 0.07, alpha: 0.2 },
  { y: 0.3, h: 0.11, hue: 196, amp: 0.04, freq: 2.3, speed: -0.05, alpha: 0.14 },
  { y: 0.14, h: 0.09, hue: 268, amp: 0.035, freq: 2.9, speed: 0.09, alpha: 0.12 },
];

/** Centre height (fraction of the screen) of a ribbon at horizontal position u (0 to 1). */
export function ribbonY(r: Ribbon, u: number, t: number): number {
  const w1 = Math.sin(u * Math.PI * r.freq + t * r.speed * 6.28);
  const w2 = Math.sin(u * Math.PI * r.freq * 2.3 - t * r.speed * 4.1 + 1.7);
  return r.y + r.amp * (0.7 * w1 + 0.3 * w2);
}

/** How strong the ribbon is at u: it fades in and out along its length and slowly shimmers. */
export function ribbonStrength(r: Ribbon, u: number, t: number): number {
  const edge = Math.sin(Math.PI * Math.min(1, Math.max(0, u)));
  const shimmer = 0.65 + 0.35 * Math.sin(u * 9 + t * 0.35 + r.hue);
  return Math.max(0, edge * shimmer);
}

/** Seconds until the next shooting star: 14 to 30. */
export function nextShootingIn(rnd: () => number): number {
  return 14 + rnd() * 16;
}

export interface Streak {
  x: number;
  y: number;
  /** Direction as a unit vector, always heading down. */
  dx: number;
  dy: number;
  /** Fraction of the screen width per second. */
  speed: number;
  life: number;
}

export function makeStreak(rnd: () => number): Streak {
  const left = rnd() < 0.5;
  const angle = (20 + rnd() * 25) * (Math.PI / 180);
  return {
    x: left ? 0.15 + rnd() * 0.3 : 0.55 + rnd() * 0.3,
    y: 0.05 + rnd() * 0.25,
    dx: (left ? 1 : -1) * Math.cos(angle),
    dy: Math.sin(angle),
    speed: 0.9 + rnd() * 0.5,
    life: 0.7,
  };
}

/** Light on the whole sky for the page: reading pages get a quieter one. */
export function skyDim(quiet: boolean): { aurora: number; stars: number } {
  return quiet ? { aurora: 0.25, stars: 0.6 } : { aurora: 1, stars: 1 };
}
