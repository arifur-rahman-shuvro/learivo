import { existsSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { CONFIG, SIZE, folderFor, type Layout } from "./config.ts";
import { tune } from "./shaders.ts";

describe("Forest scene config", () => {
  for (const layout of ["phone", "tablet", "wide"] as const satisfies Layout[]) {
    for (const mode of ["light", "dark"] as const) {
      const c = CONFIG[layout][mode];
      const dir = `public/themes/forest/${folderFor(layout, mode)}`;
      const label = `${layout} ${mode}`;

      it(`${label}: every picture it needs exists`, () => {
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

      it(`${label}: positions stay inside the picture and springs are sane`, () => {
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
        for (const f of c.flies) {
          expect(inside(f.c[0] - f.rx) && inside(f.c[0] + f.rx), "butterfly x").toBe(true);
          expect(inside(f.c[1] - f.ry) && inside(f.c[1] + f.ry), "butterfly y").toBe(true);
        }
        expect(c.birds.y[1]).toBeGreaterThan(c.birds.y[0]);
        expect(c.birds.speed[1]).toBeGreaterThan(c.birds.speed[0]);
      });
    }
  }

  it("sizes: phone is portrait, wide is landscape, and sideways speeds are scaled for the wide one", () => {
    expect(SIZE.phone.w / SIZE.phone.h).toBeCloseTo(0.5625, 3);
    expect(SIZE.wide.w / SIZE.wide.h).toBeCloseTo(1.7778, 3);
    expect(CONFIG.phone.light.kx).toBe(1);
    expect(CONFIG.wide.light.kx).toBeCloseTo(0.5625, 4);
    expect(SIZE.tablet.w / SIZE.tablet.h).toBeCloseTo(0.75, 3);
    expect(CONFIG.tablet.light.kx).toBeGreaterThan(CONFIG.wide.light.kx);
    expect(CONFIG.tablet.light.kx).toBeLessThan(1);
    expect(folderFor("tablet", "light")).toBe("light-tablet");
    expect(folderFor("wide", "dark")).toBe("dark-wide");
    expect(folderFor("phone", "dark")).toBe("dark");
  });

  it("branches on the light scene hang from the top corners, dark has one on the left", () => {
    for (const layout of ["phone", "tablet", "wide"] as const) {
      expect(CONFIG[layout].light.benders.filter((b) => b.kind === "branch")).toHaveLength(2);
      expect(CONFIG[layout].dark.benders.filter((b) => b.kind === "branch")).toHaveLength(1);
      expect(CONFIG[layout].dark.fall).toBeDefined();
    }
  });

  it("shaders are filled in for the picture shape and leave no placeholder behind", () => {
    const out = tune("a=__A__ x=__KX__ y=__KY__ __A__", 1.7778);
    expect(out).toBe("a=1.7778 x=3.1605 y=0.3164 1.7778");
    expect(tune("__A__ __KX__ __KY__", 0.5625)).toBe("0.5625 1.0000 1.0000");
  });
});
