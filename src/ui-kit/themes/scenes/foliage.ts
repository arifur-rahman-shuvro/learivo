import { rng } from "./geometry.ts";

export interface FoliageLeaf {
  x: number;
  y: number;
  /** Degrees; the leaf points along +x before this is applied. */
  angle: number;
  size: number;
  tone: number;
}

export interface Spray {
  branch: string;
  leaves: FoliageLeaf[];
}

const r1 = (n: number) => Math.round(n * 10) / 10;

/**
 * A leafy branch growing in from the top-left corner of a 200 x 260 box: a curved twig with
 * leaves on alternate sides, larger near the base. Seeded, so it never changes between visits.
 * Mirror it in CSS for the other corner.
 */
export function spray(seed: number, count = 13): Spray {
  const rand = rng(seed);
  const p0 = { x: -10, y: 8 + rand() * 18 };
  const p1 = { x: 90 + rand() * 30, y: -6 + rand() * 20 };
  const p2 = { x: 150 + rand() * 30, y: 110 + rand() * 70 };
  const at = (t: number) => {
    const u = 1 - t;
    return {
      x: u * u * p0.x + 2 * u * t * p1.x + t * t * p2.x,
      y: u * u * p0.y + 2 * u * t * p1.y + t * t * p2.y,
    };
  };
  const tangent = (t: number) => {
    const u = 1 - t;
    const dx = 2 * u * (p1.x - p0.x) + 2 * t * (p2.x - p1.x);
    const dy = 2 * u * (p1.y - p0.y) + 2 * t * (p2.y - p1.y);
    return (Math.atan2(dy, dx) * 180) / Math.PI;
  };
  const leaves: FoliageLeaf[] = [];
  for (let i = 0; i < count; i++) {
    const t = 0.1 + (0.86 * i) / (count - 1);
    const pt = at(t);
    const side = i % 2 === 0 ? 1 : -1;
    leaves.push({
      x: r1(pt.x),
      y: r1(pt.y),
      angle: r1(tangent(t) + side * (38 + rand() * 24)),
      size: r1(46 - 24 * t + rand() * 10),
      tone: Math.floor(rand() * 3),
    });
  }
  const end = at(1);
  leaves.push({
    x: r1(end.x),
    y: r1(end.y),
    angle: r1(tangent(1)),
    size: 24,
    tone: 1,
  });
  return {
    branch: `M${r1(p0.x)} ${r1(p0.y)}Q${r1(p1.x)} ${r1(p1.y)} ${r1(p2.x)} ${r1(p2.y)}`,
    leaves,
  };
}

/** One leaf, pointing along +x with its base at the origin. */
export function leafPath(s: number): string {
  const f = (n: number) => r1(n * s);
  return `M0 0C${f(0.3)} ${f(-0.42)} ${f(0.78)} ${f(-0.38)} ${f(1)} 0C${f(0.78)} ${f(0.38)} ${f(0.3)} ${f(0.42)} 0 0Z`;
}
