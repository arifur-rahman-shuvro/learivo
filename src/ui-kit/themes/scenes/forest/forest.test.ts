import { existsSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { CONFIG, IMG_H, IMG_W } from "./config.ts";

describe("Forest scene config", () => {
  for (const mode of ["light", "dark"] as const) {
    const c = CONFIG[mode];
    const dir = `public/themes/forest/${mode}`;

    it(`${mode}: every picture it needs exists`, () => {
      const files = [
        "plate",
        "flat",
        "clouds",
        "fog-far",
        "fog-near",
        "river",
        ...c.benders.map((b) => b.file),
        ...(c.rays ? ["rays"] : []),
      ];
      for (const f of files) expect(existsSync(`${dir}/${f}.webp`), f).toBe(true);
    });

    it(`${mode}: positions stay inside the picture and springs are sane`, () => {
      const inside = (n: number) => n >= 0 && n <= 1;
      for (const b of c.benders) {
        expect(inside(b.anchor[0]) && inside(b.anchor[1]), b.file).toBe(true);
        expect(b.reach).toBeGreaterThan(0.05);
        expect(b.freq).toBeGreaterThan(0.2);
        expect(b.freq).toBeLessThan(3);
        expect(b.damping).toBeGreaterThan(0);
        expect(b.damping).toBeLessThan(0.6); // springy, not stiff
        expect(b.sway).toBeGreaterThan(0);
        expect(b.sway).toBeLessThan(0.06);
        expect(b.delay).toBeGreaterThanOrEqual(0);
      }
      expect(inside(c.sun.at[0]) && inside(c.sun.at[1])).toBe(true);
      if (c.fall) {
        const [x0, y0, x1, y1] = c.fall;
        expect(x1).toBeGreaterThan(x0);
        expect(y1).toBeGreaterThan(y0);
        expect(inside(x0) && inside(x1) && inside(y0) && inside(y1)).toBe(true);
      }
      expect(IMG_W / IMG_H).toBeCloseTo(0.5625, 3);
    });
  }

  it("branches on the light scene hang from the top corners, dark has one on the left", () => {
    expect(CONFIG.light.benders.filter((b) => b.kind === "branch")).toHaveLength(2);
    expect(CONFIG.dark.benders.filter((b) => b.kind === "branch")).toHaveLength(1);
    expect(CONFIG.dark.fall).toBeDefined();
  });
});
