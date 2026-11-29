import { describe, expect, it } from "vitest";
import { TABLE } from "./config.ts";
import { H, W, project, spinName, unproject } from "./render.ts";

describe("the camera", () => {
  it("looks down the table: the far end is narrower than the near end and the whole table is on the picture", () => {
    const farW = project(TABLE.w, 0).x - project(0, 0).x;
    const nearW = project(TABLE.w, TABLE.l).x - project(0, TABLE.l).x;
    expect(farW).toBeLessThan(nearW * 0.9);
    expect(farW).toBeGreaterThan(nearW * 0.6);
    for (const [x, y] of [
      [0, 0],
      [TABLE.w, 0],
      [0, TABLE.l],
      [TABLE.w, TABLE.l],
    ] as const) {
      const p = project(x, y);
      expect(p.x).toBeGreaterThanOrEqual(0);
      expect(p.x).toBeLessThanOrEqual(W);
      expect(p.y).toBeGreaterThan(0);
      expect(p.y).toBeLessThan(H);
    }
  });
  it("puts the far end up the screen, and a ball's height lifts it up the screen", () => {
    expect(project(0.7, 0.2).y).toBeLessThan(project(0.7, 2.5).y);
    expect(project(0.7, 1.5, 0.3).y).toBeLessThan(project(0.7, 1.5, 0).y);
    expect(project(0.7, 1.5, 0.3).x).toBeCloseTo(project(0.7, 1.5, 0).x, 9);
  });
  it("the net stands up from the table: its top is clearly above its foot", () => {
    const foot = project(0.7, TABLE.netY, 0);
    const top = project(0.7, TABLE.netY, TABLE.netH);
    expect(foot.y - top.y).toBeGreaterThan(10);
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
