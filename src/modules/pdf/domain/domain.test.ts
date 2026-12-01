import { describe, expect, it } from "vitest";
import {
  clampPage,
  clampZoom,
  fileSize,
  looksLikePdf,
  progressPercent,
  titleFromFile,
  DEFAULT_STATE,
} from "./model.ts";
import {
  fitScale,
  pageAt,
  pageTops,
  pagesNear,
  positionAt,
  scrollFor,
  PAGE_GAP,
} from "./layout.ts";
import { findAll, hitsOnPage, snippet } from "./search.ts";
import { tighten, toPageRects } from "../ui/marks.ts";

describe("model helpers", () => {
  it("clamps zoom and page numbers", () => {
    expect(clampZoom(9)).toBe(4);
    expect(clampZoom(0.1)).toBe(0.5);
    expect(clampZoom(NaN)).toBe(1);
    expect(clampZoom(1.234)).toBe(1.23);
    expect(clampPage(0, 10)).toBe(1);
    expect(clampPage(99, 10)).toBe(10);
    expect(clampPage(3.6, 10)).toBe(4);
    expect(clampPage(5, 0)).toBe(1);
  });
  it("makes a tidy title from a file name", () => {
    expect(titleFromFile("Anatomy_Vol-2.pdf")).toBe("Anatomy Vol-2");
    expect(titleFromFile("  .PDF")).toBe("Untitled PDF");
    expect(titleFromFile("a".repeat(300) + ".pdf")).toHaveLength(120);
  });
  it("writes sizes in plain units", () => {
    expect(fileSize(500)).toBe("500 B");
    expect(fileSize(2048)).toBe("2 KB");
    expect(fileSize(5 * 1024 * 1024)).toBe("5.0 MB");
    expect(fileSize(50 * 1024 * 1024)).toBe("50 MB");
    expect(fileSize(3 * 1024 ** 3)).toBe("3.0 GB");
  });
  it("works out progress", () => {
    expect(progressPercent(DEFAULT_STATE, 0)).toBe(0);
    expect(progressPercent({ ...DEFAULT_STATE, page: 1 }, 10)).toBe(0);
    expect(progressPercent({ ...DEFAULT_STATE, page: 6 }, 10)).toBe(50);
    expect(progressPercent({ ...DEFAULT_STATE, page: 10, offset: 0.8 }, 10)).toBe(100);
  });
  it("recognises a PDF by its header", () => {
    const enc = (s: string) => new TextEncoder().encode(s);
    expect(looksLikePdf(enc("%PDF-1.7\n..."))).toBe(true);
    expect(looksLikePdf(enc("\n\n%PDF-1.4"))).toBe(true);
    expect(looksLikePdf(enc("PK\u0003\u0004 a zip"))).toBe(false);
  });
});

describe("page layout", () => {
  const sizes = Array.from({ length: 5 }, () => ({ width: 600, height: 800 }));
  it("fits a page to the screen width", () => {
    expect(fitScale(616, { width: 600, height: 800 })).toBe(1);
    expect(fitScale(1216, { width: 600, height: 800 })).toBeCloseTo(2);
  });
  it("stacks pages with a gap and scales with zoom", () => {
    const a = pageTops(sizes, 616, 1);
    expect(a.tops[0]).toBe(PAGE_GAP);
    expect(a.heights[0]).toBe(800);
    expect(a.tops[1]).toBe(PAGE_GAP + 800 + PAGE_GAP);
    const b = pageTops(sizes, 616, 2);
    expect(b.heights[0]).toBe(1600);
  });
  it("finds the page at a scroll position, and round-trips even when the browser rounds down", () => {
    const { tops, heights } = pageTops(sizes, 616, 1);
    expect(pageAt(tops, 0)).toBe(1);
    expect(pageAt(tops, tops[3]! + 5)).toBe(4);
    for (let page = 1; page <= 5; page++) {
      const y = scrollFor(tops, heights, page, 0);
      expect(positionAt(tops, heights, Math.floor(y)).page).toBe(page);
    }
    const mid = scrollFor(tops, heights, 3, 0.5);
    const at = positionAt(tops, heights, mid);
    expect(at.page).toBe(3);
    expect(at.offset).toBeGreaterThan(0.49);
  });
  it("lists the pages near the screen", () => {
    const { tops, heights } = pageTops(sizes, 616, 1);
    expect(pagesNear(tops, heights, 0, 600, 0)).toEqual([1, 1]);
    const [a, b] = pagesNear(tops, heights, 0, 600, 900);
    expect(a).toBe(1);
    expect(b).toBe(2);
    expect(pagesNear([], [], 0, 600, 100)).toEqual([1, 0]);
  });
});

describe("search helpers", () => {
  it("finds words ignoring case and spacing", () => {
    expect(findAll("Insulin lowers  blood GLUCOSE. glucagon", "glucose")).toEqual([21]);
    expect(findAll("abc", "a")).toEqual([]);
    expect(findAll("aa aa aa", "aa")).toEqual([0, 3, 6]);
  });
  it("makes snippets and hits", () => {
    const text = "x".repeat(100) + " glucose " + "y".repeat(100);
    expect(snippet(text, 101, 7)).toMatch(/^….*glucose.*…$/);
    expect(
      hitsOnPage(4, "one glucose, two glucose", "glucose").map((h) => [h.page, h.nth]),
    ).toEqual([
      [4, 0],
      [4, 1],
    ]);
  });
  it("turns screen boxes into page fractions", () => {
    const page = new DOMRect(100, 200, 400, 800);
    const out = toPageRects(
      [new DOMRect(200, 400, 100, 20), new DOMRect(200, 400, 100, 20), new DOMRect(0, 0, 0.5, 5)],
      page,
    );
    expect(out).toHaveLength(1);
    expect(out[0]!.x).toBe(0.25);
    expect(out[0]!.h).toBeCloseTo(0.0175);
  });
  it("slims boxes to the letters and joins neighbours on one line", () => {
    const out = tighten([
      { x: 0.1, y: 0.2, w: 0.1, h: 0.02 },
      { x: 0.205, y: 0.2, w: 0.1, h: 0.02 },
      { x: 0.1, y: 0.3, w: 0.1, h: 0.02 },
    ]);
    expect(out).toHaveLength(2);
    expect(out[0]!.w).toBeCloseTo(0.205);
    expect(out[0]!.h).toBeLessThan(0.02);
    expect(out[0]!.y).toBeGreaterThan(0.2);
  });
});
