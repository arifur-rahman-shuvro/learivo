import { describe, expect, it } from "vitest";
import { penCss, simplify, strokePath, strokesNear } from "./ink.ts";
import type { Stroke } from "./model.ts";

const line = (id: string, page: number, points: [number, number][]): Stroke => ({
  id,
  page,
  color: "black",
  width: "medium",
  points,
  createdAt: "2026-01-01T00:00:00Z",
});

describe("simplify", () => {
  it("keeps the ends and drops points on a straight line", () => {
    const pts: [number, number][] = Array.from({ length: 50 }, (_, i) => [i / 100, 0.5]);
    expect(simplify(pts)).toEqual([
      [0, 0.5],
      [0.49, 0.5],
    ]);
  });
  it("keeps a corner", () => {
    const out = simplify([
      [0, 0],
      [0.2, 0],
      [0.4, 0],
      [0.4, 0.2],
      [0.4, 0.4],
    ]);
    expect(out).toContainEqual([0.4, 0]);
    expect(out).toHaveLength(3);
  });
  it("leaves one or two points alone", () => {
    expect(simplify([[0.1, 0.1]])).toEqual([[0.1, 0.1]]);
  });
});

describe("strokePath", () => {
  it("scales to the page size and draws a dot for a single point", () => {
    expect(strokePath([[0.5, 0.5]], 200, 400)).toBe("M 100.0 200.0 l 0.1 0");
    expect(
      strokePath(
        [
          [0, 0],
          [1, 1],
        ],
        200,
        400,
      ),
    ).toBe("M 0.0 0.0 L 200.0 400.0");
    expect(strokePath([], 1, 1)).toBe("");
  });
  it("smooths three or more points", () => {
    expect(
      strokePath(
        [
          [0, 0],
          [0.5, 0],
          [1, 1],
        ],
        100,
        100,
      ),
    ).toContain(" Q ");
  });
});

describe("strokesNear", () => {
  const s = [
    line("a", 1, [
      [0.1, 0.1],
      [0.9, 0.1],
    ]),
    line("b", 2, [
      [0.1, 0.1],
      [0.9, 0.1],
    ]),
  ];
  it("finds a stroke on the same page within the radius only", () => {
    expect(strokesNear(s, 1, [0.5, 0.105], 0.02, 1.4)).toEqual(["a"]);
    expect(strokesNear(s, 1, [0.5, 0.5], 0.02, 1.4)).toEqual([]);
  });
  it("measures vertical distance in page-width units", () => {
    // 0.02 of the height is 0.028 of the width on a 1.4 aspect page: outside a 0.02 radius.
    expect(strokesNear(s, 1, [0.5, 0.12], 0.02, 1.4)).toEqual([]);
  });
});

describe("penCss", () => {
  it("shows black as off-white on the night page, other colours unchanged", () => {
    expect(penCss("black", "night")).toBe("#f1f1f1");
    expect(penCss("black", "light")).not.toBe("#f1f1f1");
    expect(penCss("red", "night")).toBe(penCss("red", "light"));
  });
});
