import type { Rect } from "../domain/model.ts";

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
  return out;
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
