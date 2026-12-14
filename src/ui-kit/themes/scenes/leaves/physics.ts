import { rng } from "../geometry.ts";
import { gustAt } from "../forest/wind.ts";

/**
 * How a leaf falls. A leaf is a light flat plate. Air pushes on it mostly at right angles to its
 * surface, so a tilted leaf slides sideways as it drops; that sideways slide swings it back past
 * level, and it tips the other way. The result is the familiar flutter: side to side, never
 * straight down. Gusts of wind carry it along, and small random turbulence keeps it from ever
 * settling into one rhythm. The numbers are in pixels and seconds, tuned to look natural at phone
 * size rather than to match a real leaf.
 */
export const GRAVITY = 420; // px/s^2
export const FLAT_SPEED = 56; // px/s: how fast a level leaf settles
const KN = GRAVITY / FLAT_SPEED ** 2; // drag across the surface
const KT = KN * 0.3; // drag along the surface: edge-on it slips through the air
const SWING = 6.5; // how strongly the tilt is pulled back to level (1/s^2 per radian)
const AMPLITUDE = 0.8; // the tilt the flutter settles at, in radians
const GROW = 1.4; // how quickly small tilts grow into a flutter (1/s)
const MAX_SPEED = 320;

export interface Leaf {
  x: number;
  y: number;
  vx: number;
  vy: number;
  /** Tilt of the leaf in the fall plane, in radians. 0 is level. */
  tilt: number;
  spin: number;
  /** Turn of the leaf as seen on screen. */
  turn: number;
  /** Rolling over about its own length (drawn as the leaf narrowing and widening). */
  flip: number;
  flipRate: number;
  /** Size in pixels and which picture of a leaf it wears. */
  size: number;
  kind: number;
  color: number;
}

/** Wind speed at a place and time: a steady drift, slow swells, and now and then a gust. */
export function wind(x: number, y: number, t: number): { wx: number; wy: number } {
  const gust = gustAt(t) * 46;
  const wx =
    16 + 9 * Math.sin(t * 0.17 + y * 0.004) + 6 * Math.sin(t * 0.53 + 1.3 + x * 0.01) + gust;
  const wy = -5 * Math.sin(t * 0.29 + x * 0.006) - gust * 0.12;
  return { wx, wy };
}

/** A new leaf above the top edge of a screen `w` wide. */
export function spawn(
  rand: () => number,
  w: number,
  h: number,
  kinds: number,
  colors: number,
): Leaf {
  const size = 13 + rand() * 13;
  return {
    x: -30 + rand() * (w + 60),
    y: -size - rand() * h * 0.6,
    vx: 0,
    vy: 20,
    tilt: (rand() - 0.5) * 1.2,
    spin: 0,
    turn: rand() * Math.PI * 2,
    flip: rand() * Math.PI * 2,
    flipRate: (0.6 + rand() * 1.6) * (rand() < 0.5 ? -1 : 1),
    size,
    kind: Math.floor(rand() * kinds),
    color: Math.floor(rand() * colors),
  };
}

/** Moves a leaf forward by `dt` seconds (small steps, 1/30 s or less). `rand` is the turbulence. */
export function step(l: Leaf, t: number, dt: number, rand: () => number): void {
  const { wx, wy } = wind(l.x, l.y, t);
  const ux = l.vx - wx;
  const uy = l.vy - wy;
  const sin = Math.sin(l.tilt);
  const cos = Math.cos(l.tilt);
  // The leaf's surface direction (tx, ty) and the direction at right angles to it (nx, ny).
  const tx = cos;
  const ty = sin;
  const nx = -sin;
  const ny = cos;
  const un = ux * nx + uy * ny;
  const ut = ux * tx + uy * ty;
  // A light leaf: the air's push counts for more than for a heavy one (size makes it a little heavier).
  const lightness = 1.25 - l.size / 60;
  const fx = -(KN * Math.abs(un) * un * nx + KT * Math.abs(ut) * ut * tx) * lightness;
  const fy = -(KN * Math.abs(un) * un * ny + KT * Math.abs(ut) * ut * ty) * lightness;
  l.vx += fx * dt;
  l.vy += (GRAVITY + fy) * dt;
  const speed = Math.hypot(l.vx, l.vy);
  if (speed > MAX_SPEED) {
    l.vx *= MAX_SPEED / speed;
    l.vy *= MAX_SPEED / speed;
  }
  // The tilt: pulled back to level, with a push that makes small swings grow until they settle
  // at a steady flutter (the Van der Pol idea), plus a little turbulence.
  const growth = GROW * (1 - (l.tilt / AMPLITUDE) ** 2);
  const turbulence = (rand() - 0.5) * 6;
  l.spin += (-SWING * l.tilt + growth * l.spin + turbulence) * dt;
  l.tilt += l.spin * dt;
  l.x += l.vx * dt;
  l.y += l.vy * dt;
  l.flip += l.flipRate * (1 + 0.5 * Math.sin(t * 0.9 + l.size)) * dt;
  l.turn += (0.35 * l.spin + 0.05 * l.flipRate) * dt;
}

/** Runs one leaf for `seconds` and returns where it was each frame. For tests and tuning. */
export function simulate(
  seed: number,
  seconds: number,
  opts: { start?: number } = {},
): { t: number; x: number; y: number; vy: number; tilt: number }[] {
  const rand = rng(seed);
  const leaf = spawn(rand, 400, 800, 3, 4);
  leaf.y = 0;
  const out: { t: number; x: number; y: number; vy: number; tilt: number }[] = [];
  const dt = 1 / 60;
  let t = opts.start ?? 0;
  for (let i = 0; i < seconds * 60; i++) {
    step(leaf, t, dt, rand);
    t += dt;
    out.push({ t, x: leaf.x, y: leaf.y, vy: leaf.vy, tilt: leaf.tilt });
  }
  return out;
}
