import { describe, expect, it } from "vitest";
import {
  AURORA_CAP,
  FLAKE_CELLS,
  FROST_GROW,
  FROST_IDLE,
  FROST_MAX,
  WIND_GAIN,
  auroraLevel,
  celestialBreath,
  flakeCounts,
  flakeWind,
  frostLevel,
  glintCount,
  glowFlicker,
  makeFlake,
  makeShooting,
  mulberry32,
  nextShootingIn,
  stepFlake,
} from "./snow.ts";
import { AVAILABLE, FOCUS, focusFor, setFor, setForStable, LAYERS, REST } from "./config.ts";
import { TIERS } from "../storm/stormQuality.ts";

describe("flake counts", () => {
  it("grow with the screen and the density, and have a floor and a cap", () => {
    const small = flakeCounts(390 * 844, "normal", false);
    const big = flakeCounts(1920 * 1080, "normal", false);
    expect(big.far).toBeGreaterThan(small.far);
    expect(flakeCounts(390 * 844, "heavy", false).mid).toBeGreaterThan(small.mid);
    expect(flakeCounts(390 * 844, "light", false).mid).toBeLessThan(small.mid);
    expect(flakeCounts(1, "light", false).near).toBeGreaterThanOrEqual(3);
    expect(flakeCounts(1e9, "heavy", false)).toEqual({ far: 200, mid: 110, near: 34 });
  });

  it("thin out on reading pages and on weak phones", () => {
    const n = flakeCounts(1_000_000, "normal", false);
    expect(flakeCounts(1_000_000, "normal", true).far).toBeLessThan(n.far);
    expect(flakeCounts(1_000_000, "normal", false, TIERS[2]!.rain).far).toBeLessThan(n.far);
  });
});

describe("flakes", () => {
  it("fall, lean with the wind and come back at the top", () => {
    const rnd = mulberry32(5);
    const f = makeFlake("mid", rnd);
    const y0 = f.y;
    stepFlake(f, 0.5, 0.05, 0, rnd, "mid");
    expect(f.y).toBeGreaterThan(y0);
    f.y = 1.03;
    expect(stepFlake(f, 0.5, 0, 0, rnd, "mid")).toBe(true);
    expect(f.y).toBeLessThan(0);
  });

  it("near flakes fall faster than far ones, and every picture cell is used", () => {
    const rnd = mulberry32(1);
    const speed = (d: "far" | "near") =>
      Array.from({ length: 40 }, () => makeFlake(d, rnd).fall).reduce((a, b) => a + b, 0) / 40;
    expect(speed("near")).toBeGreaterThan(speed("far") * 2);
    const cells = new Set(Array.from({ length: 300 }, () => makeFlake("near", rnd).cell));
    expect(cells.size).toBe(FLAKE_CELLS);
    expect(Array.from({ length: 100 }, () => makeFlake("far", rnd).cell).every((c) => c < 4)).toBe(
      true,
    );
  });

  it("the wind setting scales the push", () => {
    expect(flakeWind(1, "gusty")).toBeGreaterThan(flakeWind(1, "breezy"));
    expect(flakeWind(1, "calm")).toBeLessThan(flakeWind(1, "breezy"));
    expect(WIND_GAIN.calm).toBeLessThan(WIND_GAIN.gusty);
  });
});

describe("light and glow", () => {
  it("the aurora is capped, quieter on reading pages, and off when switched off", () => {
    for (let t = 0; t < 400; t += 7) {
      expect(auroraLevel("full", t, false)).toBeLessThanOrEqual(AURORA_CAP.full);
      expect(auroraLevel("soft", t, false)).toBeLessThanOrEqual(AURORA_CAP.soft);
      expect(auroraLevel("off", t, false)).toBe(0);
    }
    expect(auroraLevel("soft", 0, true)).toBeLessThan(auroraLevel("soft", 0, false));
  });

  it("window light flickers only a few percent", () => {
    for (let t = 0; t < 60; t += 0.37) {
      expect(Math.abs(glowFlicker(t, false) - 1)).toBeLessThanOrEqual(0.08);
      expect(Math.abs(glowFlicker(t, true) - 1)).toBeLessThanOrEqual(0.05);
    }
    expect(Math.abs(celestialBreath(3) - 1)).toBeLessThanOrEqual(0.06);
  });

  it("glints are fewer on small screens, and none on reading pages", () => {
    expect(glintCount(390 * 844, false)).toBeGreaterThanOrEqual(4);
    expect(glintCount(390 * 844, true)).toBe(0);
    expect(glintCount(4e6, false)).toBeLessThanOrEqual(14);
  });
});

describe("shooting stars and frost", () => {
  it("shooting stars are rare, rarer on reading pages, and start inside the sky", () => {
    const rnd = mulberry32(9);
    expect(nextShootingIn(rnd, false)).toBeGreaterThanOrEqual(40);
    expect(nextShootingIn(mulberry32(9), true)).toBeGreaterThan(
      nextShootingIn(mulberry32(9), false),
    );
    const s = makeShooting(rnd, 0.5, 12);
    expect(s.t0).toBe(12);
    expect(s.y).toBeLessThan(0.5);
    expect(s.life).toBeLessThan(1.6);
  });

  it("frost starts after a minute untouched, grows slowly and stays faint", () => {
    expect(frostLevel(0)).toBe(0);
    expect(frostLevel(FROST_IDLE)).toBe(0);
    expect(frostLevel(FROST_IDLE + FROST_GROW / 2)).toBeCloseTo(0.5);
    expect(frostLevel(1e6)).toBe(1);
    expect(FROST_MAX).toBeLessThanOrEqual(0.5);
  });
});

describe("scene config", () => {
  it("only the phone set exists, so every screen shape uses it", () => {
    expect(AVAILABLE).toEqual(["phone"]);
    for (const r of [0.4, 0.7, 1.4, 2.4]) expect(setFor(r)).toBe("phone");
    expect(setForStable(1.2, "phone")).toBe("phone");
  });

  it("keeps the cabin and lake in view on landscape and wide screens", () => {
    expect(focusFor("phone", 0.46)).toEqual(FOCUS);
    expect(focusFor("phone", 1.4).y).toBeGreaterThan(FOCUS.y);
    expect(focusFor("phone", 2.4).y).toBeGreaterThan(focusFor("phone", 1.4).y);
  });

  it("lists the layers in each mode and gives each soft layer a rest opacity", () => {
    expect(LAYERS.light).toHaveLength(10);
    expect(LAYERS.dark).toHaveLength(11);
    expect(LAYERS.dark).toContain("aurora");
    expect(LAYERS.light).not.toContain("aurora");
    for (const m of ["light", "dark"] as const)
      for (const l of LAYERS[m]) if (l.includes("clouds")) expect(REST[l]).toBeGreaterThan(0);
  });
});
