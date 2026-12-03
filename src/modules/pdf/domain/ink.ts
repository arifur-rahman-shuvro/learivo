import type { PenColor, ReaderTheme, Stroke } from "./model.ts";

type Pt = [number, number];

/** How the pen colours look on paper. Black would vanish on the dark page, so it turns off-white there. */
const PEN_CSS: Record<PenColor, string> = {
  black: "#161616",
  blue: "#1f5fd6",
  red: "#d62b2b",
  green: "#1b8a3a",
  purple: "#7a3fc4",
};
export function penCss(color: PenColor, theme: ReaderTheme): string {
  return color === "black" && theme === "night" ? "#f1f1f1" : PEN_CSS[color];
}

function dist2(a: Pt, b: Pt): number {
  return (a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2;
}

function segDist2(p: Pt, a: Pt, b: Pt): number {
  const l2 = dist2(a, b);
  if (l2 === 0) return dist2(p, a);
  const t = Math.max(
    0,
    Math.min(1, ((p[0] - a[0]) * (b[0] - a[0]) + (p[1] - a[1]) * (b[1] - a[1])) / l2),
  );
  return dist2(p, [a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1])]);
}

/** Drops points that barely change the line (Ramer–Douglas–Peucker), so a long note stays small to store. */
export function simplify(points: readonly Pt[], eps = 0.0006): Pt[] {
  if (points.length <= 2) return points.map((p) => [p[0], p[1]]);
  const keep = new Array<boolean>(points.length).fill(false);
  keep[0] = keep[points.length - 1] = true;
  const stack: [number, number][] = [[0, points.length - 1]];
  while (stack.length) {
    const [a, b] = stack.pop()!;
    let far = -1;
    let max = eps * eps;
    for (let i = a + 1; i < b; i++) {
      const d = segDist2(points[i]!, points[a]!, points[b]!);
      if (d > max) {
        max = d;
        far = i;
      }
    }
    if (far >= 0) {
      keep[far] = true;
      stack.push([a, far], [far, b]);
    }
  }
  return points.filter((_, i) => keep[i]).map((p) => [p[0], p[1]]);
}

/** An SVG path through the points, smoothed, in the page's pixel size. */
export function strokePath(points: readonly Pt[], w: number, h: number): string {
  if (points.length === 0) return "";
  const px = (p: Pt) => `${(p[0] * w).toFixed(1)} ${(p[1] * h).toFixed(1)}`;
  if (points.length === 1) return `M ${px(points[0]!)} l 0.1 0`;
  if (points.length === 2) return `M ${px(points[0]!)} L ${px(points[1]!)}`;
  let d = `M ${px(points[0]!)}`;
  for (let i = 1; i < points.length - 1; i++) {
    const a = points[i]!;
    const b = points[i + 1]!;
    d += ` Q ${px(a)} ${px([(a[0] + b[0]) / 2, (a[1] + b[1]) / 2])}`;
  }
  return `${d} L ${px(points[points.length - 1]!)}`;
}

/** Ids of the strokes on `page` that pass within `radius` (a fraction of the page width) of a point. */
export function strokesNear(
  strokes: readonly Stroke[],
  page: number,
  at: Pt,
  radius: number,
  aspect: number,
): string[] {
  // x and y are fractions of different lengths; measure in page-width units.
  const scale = (p: Pt): Pt => [p[0], p[1] * aspect];
  const c = scale(at);
  const r2 = radius * radius;
  return strokes
    .filter((s) => {
      if (s.page !== page) return false;
      const pts = s.points.map(scale);
      if (pts.length === 1) return dist2(pts[0]!, c) <= r2;
      for (let i = 0; i < pts.length - 1; i++)
        if (segDist2(c, pts[i]!, pts[i + 1]!) <= r2) return true;
      return false;
    })
    .map((s) => s.id);
}
