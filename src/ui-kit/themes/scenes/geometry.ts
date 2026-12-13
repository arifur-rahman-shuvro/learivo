/**
 * Shapes for the theme scenes, made from numbers only (no pictures). Everything is seeded, so a
 * scene looks the same on every device and every visit.
 */

/** A small seeded random number generator (mulberry32). */
export function rng(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const r1 = (n: number) => Math.round(n * 10) / 10;

/**
 * A natural-looking ridge line: midpoint displacement, the way real mountains roughen at every
 * scale. Returns heights from 0 to 1 at 2^levels + 1 evenly spaced points. A lower `rough` is
 * smoother and rolling; a higher one is craggy.
 */
export function fractalRidge(seed: number, levels: number, rough: number): number[] {
  const rand = rng(seed);
  const n = 2 ** levels;
  const h = new Array<number>(n + 1).fill(0);
  h[0] = rand();
  h[n] = rand();
  let scale = 0.5;
  for (let step = n; step > 1; step /= 2) {
    const half = step / 2;
    for (let i = half; i < n; i += step) {
      h[i] = (h[i - half]! + h[i + half]!) / 2 + (rand() * 2 - 1) * scale;
    }
    scale *= 2 ** -rough;
  }
  const lo = Math.min(...h);
  const hi = Math.max(...h);
  return h.map((v) => (v - lo) / (hi - lo || 1));
}

export interface Ridge {
  /** Closed shape, filled down to the bottom of the picture. */
  fill: string;
  /** The top edge alone, for a thin rim of light. */
  edge: string;
  /** Ground height at a given x, so trees can stand on the line. */
  at: (x: number) => number;
}

/** Turns ridge heights into drawable paths across `width`, standing on `baseY`. */
export function ridge(
  heights: number[],
  baseY: number,
  amp: number,
  width = 400,
  bottom = 800,
): Ridge {
  const n = heights.length - 1;
  const pts = heights.map((v, i) => [r1((i / n) * width), r1(baseY - v * amp)] as const);
  const edge = `M${pts.map(([x, y]) => `${x} ${y}`).join("L")}`;
  const at = (x: number) => {
    const f = Math.max(0, Math.min(n, (x / width) * n));
    const i = Math.min(n - 1, Math.floor(f));
    const t = f - i;
    return pts[i]![1] * (1 - t) + pts[i + 1]![1] * t;
  };
  return { edge, fill: `${edge}L${width} ${bottom}L0 ${bottom}Z`, at };
}

/**
 * One conifer as a silhouette: tiered boughs that droop at the tips, each side a little
 * different, and a slight lean, so a row of them reads as a real stand of trees and not as
 * copies of one triangle.
 */
export function pine(x: number, ground: number, h: number, rand: () => number): string {
  const tiers = h > 40 ? 8 : h > 18 ? 6 : 4;
  const lean = (rand() - 0.5) * h * 0.06;
  const spread = h * (0.17 + rand() * 0.06);
  const left: string[] = [];
  const right: string[] = [];
  for (let i = 0; i < tiers; i++) {
    const t0 = 0.1 + (0.86 * i) / tiers; // where this tier starts, as a fraction of the height
    const t1 = 0.1 + (0.86 * (i + 1)) / tiers;
    const w = spread * (1 - (i / tiers) ** 1.1) * (0.82 + rand() * 0.36);
    const yOut = ground - h * (t0 + (t1 - t0) * 0.18);
    const yIn = ground - h * t1;
    const cx = x + lean * t0;
    const notch = w * (0.32 + rand() * 0.16);
    const wr = w * (0.8 + rand() * 0.4);
    left.push(`${r1(cx - w)} ${r1(yOut + h * 0.025)}`, `${r1(cx - notch)} ${r1(yIn + h * 0.012)}`);
    right.push(
      `${r1(cx + wr)} ${r1(yOut + h * 0.025)}`,
      `${r1(cx + notch)} ${r1(yIn + h * 0.012)}`,
    );
  }
  const tip = `${r1(x + lean)} ${r1(ground - h)}`;
  const trunk = Math.max(0.5, h * 0.025);
  return (
    `M${r1(x - trunk)} ${r1(ground + 1)}L${r1(x - trunk)} ${r1(ground - h * 0.1)}` +
    `L${left.join("L")}L${tip}L${right.reverse().join("L")}` +
    `L${r1(x + trunk)} ${r1(ground - h * 0.1)}L${r1(x + trunk)} ${r1(ground + 1)}Z`
  );
}

/**
 * A stand of trees along a ridge. Far away they are many and tiny and merge into a fuzzy tree
 * line; close up they are few and large.
 */
export function forest(
  seed: number,
  ridgeAt: (x: number) => number,
  count: number,
  size: [number, number],
  width = 400,
): string {
  const rand = rng(seed);
  const parts: string[] = [];
  for (let i = 0; i < count; i++) {
    const x = (i + rand() * 0.9) * (width / count);
    parts.push(pine(x, ridgeAt(x) + 1.5, size[0] + rand() * (size[1] - size[0]), rand));
  }
  return parts.join("");
}

export interface Star {
  x: number;
  y: number;
  r: number;
  o: number;
}

/** Scattered stars; `maxY` keeps them in the sky. */
export function stars(seed: number, n: number, r: [number, number], maxY = 800): Star[] {
  const rand = rng(seed);
  return Array.from({ length: n }, () => ({
    x: r1(rand() * 400),
    y: r1(rand() * maxY),
    r: r1(r[0] + rand() * (r[1] - r[0])),
    o: r1(0.35 + rand() * 0.6),
  }));
}
