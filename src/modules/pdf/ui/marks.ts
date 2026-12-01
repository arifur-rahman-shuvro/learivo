import type { Rect } from "../domain/model.ts";

/**
 * A text box is as tall as the whole font, which looks fat as a highlight. Shrink each box to
 * roughly the letters and join boxes on the same line, so a marked line looks like a marker stroke.
 */
export function tighten(boxes: readonly Rect[]): Rect[] {
  const slim = boxes
    .map((r) => ({ x: r.x, y: r.y + r.h * 0.17, w: r.w, h: r.h * 0.7 }))
    .sort((a, b) => a.y - b.y || a.x - b.x);
  const out: Rect[] = [];
  for (const r of slim) {
    const last = out[out.length - 1];
    if (last && Math.abs(last.y - r.y) < r.h * 0.4 && r.x <= last.x + last.w + r.h * 0.8) {
      const right = Math.max(last.x + last.w, r.x + r.w);
      last.w = right - last.x;
      last.h = Math.max(last.h, r.h);
    } else out.push({ ...r });
  }
  return out;
}

/** Converts screen boxes into fractions of the page box, dropping slivers and duplicates. */
export function toPageRects(boxes: readonly DOMRect[], page: DOMRect): Rect[] {
  if (page.width <= 0 || page.height <= 0) return [];
  const out: Rect[] = [];
  for (const b of boxes) {
    if (b.width < 1 || b.height < 1) continue;
    const r = {
      x: (b.left - page.left) / page.width,
      y: (b.top - page.top) / page.height,
      w: b.width / page.width,
      h: b.height / page.height,
    };
    if (
      out.some(
        (o) =>
          Math.abs(o.x - r.x) < 0.002 && Math.abs(o.y - r.y) < 0.002 && Math.abs(o.w - r.w) < 0.002,
      )
    )
      continue;
    out.push(r);
  }
  return tighten(out);
}

/** Where the search words sit inside one page's text layer (words split across lines are skipped). */
export function searchRects(layer: HTMLElement, page: DOMRect, query: string): Rect[][] {
  const q = query.replace(/\s+/g, " ").trim().toLowerCase();
  if (q.length < 2) return [];
  const found: Rect[][] = [];
  const walker = document.createTreeWalker(layer, NodeFilter.SHOW_TEXT);
  for (let node = walker.nextNode(); node; node = walker.nextNode()) {
    const text = (node.textContent ?? "").toLowerCase();
    let at = text.indexOf(q);
    while (at !== -1 && found.length < 500) {
      const range = document.createRange();
      range.setStart(node, at);
      range.setEnd(node, at + q.length);
      found.push(
        toPageRects(
          typeof range.getClientRects === "function" ? [...range.getClientRects()] : [],
          page,
        ),
      );
      at = text.indexOf(q, at + q.length);
    }
  }
  return found;
}
