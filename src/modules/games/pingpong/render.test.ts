import { describe, expect, it } from "vitest";
import { TABLE } from "./config.ts";
import { H, W, project, spinName, unproject } from "./render.ts";

describe("the camera", () => {
  it("looks straight down: both ends are the same width and the table is the same size everywhere", () => {
    const farW = project(TABLE.w, 0).x - project(0, 0).x;
    const nearW = project(TABLE.w, TABLE.l).x - project(0, TABLE.l).x;
    expect(farW).toBeCloseTo(nearW, 9);
    const across = project(TABLE.w, 1).x - project(0, 1).x;
    const along = project(0, TABLE.l).y - project(0, 0).y;
    expect(across / TABLE.w).toBeCloseTo(along / TABLE.l, 9);
  });
  it("is mirror-symmetrical: the two halves and both bats' room are equal, and the table sits in the middle", () => {
    const top = project(0.7, 0).y;
    const bottom = H - project(0.7, TABLE.l).y;
    expect(top).toBeCloseTo(bottom, 6);
    const left = project(0, 1).x;
    const right = W - project(TABLE.w, 1).x;
    expect(left).toBeCloseTo(right, 6);
    const net = project(0.7, TABLE.netY).y;
    expect(net - project(0.7, 0).y).toBeCloseTo(project(0.7, TABLE.l).y - net, 6);
  });
  it("keeps the whole table, and a bat swung back behind either end, on the picture", () => {
    for (const y of [-0.32, 0, TABLE.l, TABLE.l + 0.32]) {
      const p = project(0, y);
      expect(p.y).toBeGreaterThan(40);
      expect(p.y).toBeLessThan(H - 40);
    }
    expect(project(0, 0).x).toBeGreaterThan(0);
    expect(project(TABLE.w, 0).x).toBeLessThan(W);
  });
  it("a ball's height lifts it up the screen without moving it sideways", () => {
    expect(project(0.7, 1.5, 0.3).y).toBeLessThan(project(0.7, 1.5, 0).y);
    expect(project(0.7, 1.5, 0.3).x).toBeCloseTo(project(0.7, 1.5, 0).x, 9);
  });
  it("a spot on the picture maps back to the spot on the table under it", () => {
    for (const [x, y] of [
      [0.2, 0.3],
      [0.76, 1.37],
      [1.4, 2.6],
      [0.05, 2.95],
    ] as const) {
      const p = project(x, y);
      const back = unproject(p.x, p.y);
      expect(back.x).toBeCloseTo(x, 6);
      expect(back.y).toBeCloseTo(y, 6);
    }
  });
});

describe("naming the spin", () => {
  it("names topspin, backspin and sidespin, and nothing for a light shot", () => {
    expect(spinName(0.8, 0)).toBe("Topspin");
    expect(spinName(-0.8, 0)).toBe("Backspin");
    expect(spinName(0.1, 0.9)).toContain("Sidespin");
    expect(spinName(0.1, 0.9)).toContain("→");
    expect(spinName(0.1, -0.9)).toContain("←");
    expect(spinName(0.2, 0.1)).toBeNull();
  });
});
