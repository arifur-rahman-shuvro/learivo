/** Page layout maths for the continuous scroll. Pure, so it can be tested without a browser. */

export interface Size {
  width: number;
  height: number;
}

export const PAGE_GAP = 12;
export const SIDE_PAD = 8;

/** Scale at which a page fills the viewport width (before the student's zoom). */
export function fitScale(viewportWidth: number, page: Size): number {
  const w = Math.max(120, viewportWidth - SIDE_PAD * 2);
  return page.width > 0 ? w / page.width : 1;
}

/** Height of each page on screen, and the top of each, for one zoom level. */
export function pageTops(
  sizes: readonly Size[],
  viewportWidth: number,
  zoom: number,
): { tops: number[]; heights: number[]; total: number } {
  const tops: number[] = [];
  const heights: number[] = [];
  let y = PAGE_GAP;
  for (const s of sizes) {
    const h = s.height * fitScale(viewportWidth, s) * zoom;
    tops.push(y);
    heights.push(h);
    y += h + PAGE_GAP;
  }
  return { tops, heights, total: y };
}

/** The page whose area holds the line at `y` (or the nearest one), 1-based. */
export function pageAt(tops: readonly number[], y: number): number {
  if (tops.length === 0) return 1;
  let lo = 0;
  let hi = tops.length - 1;
  while (lo < hi) {
    const mid = (lo + hi + 1) >> 1;
    if (tops[mid]! <= y) lo = mid;
    else hi = mid - 1;
  }
  return lo + 1;
}

/** Scroll position for "page n, this far down it". */
export function scrollFor(
  tops: readonly number[],
  heights: readonly number[],
  page: number,
  offset: number,
): number {
  const i = Math.max(0, Math.min(tops.length - 1, page - 1));
  if (tops[i] === undefined) return 0;
  return Math.max(0, tops[i]! + heights[i]! * Math.max(0, Math.min(1, offset)) - PAGE_GAP);
}

/** Page and offset for a scroll position (the inverse of scrollFor). */
export function positionAt(
  tops: readonly number[],
  heights: readonly number[],
  scrollTop: number,
): { page: number; offset: number } {
  // A browser rounds scrollTop down, so look 2px further to land on the page that was asked for.
  const y = scrollTop + PAGE_GAP + 2;
  const page = pageAt(tops, y);
  const h = heights[page - 1] ?? 1;
  const offset = h > 0 ? Math.max(0, Math.min(1, (y - (tops[page - 1] ?? 0)) / h)) : 0;
  return { page, offset };
}

/** Pages worth drawing: those within `margin` px of the visible band. 1-based, inclusive. */
export function pagesNear(
  tops: readonly number[],
  heights: readonly number[],
  scrollTop: number,
  viewHeight: number,
  margin: number,
): [number, number] {
  if (tops.length === 0) return [1, 0];
  const from = scrollTop - margin;
  const to = scrollTop + viewHeight + margin;
  let first = pageAt(tops, from);
  if (tops[first - 1]! + heights[first - 1]! < from) first = Math.min(tops.length, first + 1);
  const last = pageAt(tops, to);
  return [first, last];
}
