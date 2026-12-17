import { describe, expect, it } from "vitest";
import {
  RIBBONS,
  makeStars,
  makeStreak,
  mulberry32,
  nextShootingIn,
  ribbonStrength,
  ribbonY,
  skyDim,
  starAlpha,
  starCount,
} from "./sky.ts";

describe("Midnight sky maths", () => {
  it("random numbers repeat for the same seed and stay in 0..1", () => {
    const a = mulberry32(3);
    const b = mulberry32(3);
    for (let i = 0; i < 20; i++) {
      const v = a();
      expect(v).toBe(b());
      expect(v).toBeGreaterThanOrEqual(0);
      expect(v).toBeLessThan(1);
    }
  });

  it("star count follows screen size, stays in range and is lower on quiet pages", () => {
    expect(starCount(100, 100, false)).toBe(50);
    expect(starCount(4000, 4000, false)).toBe(260);
    expect(starCount(1000, 1000, true)).toBeLessThan(starCount(1000, 1000, false));
    expect(starCount(390, 844, true)).toBeGreaterThanOrEqual(50);
  });

  it("makes the same stars every time, spread over three depths", () => {
    const stars = makeStars(200);
    expect(stars).toEqual(makeStars(200));
    expect(new Set(stars.map((s) => s.z))).toEqual(new Set([0, 1, 2]));
    for (const s of stars) {
      expect(s.x).toBeGreaterThanOrEqual(0);
      expect(s.x).toBeLessThan(1);
      expect(s.r).toBeGreaterThan(0.5);
    }
  });

  it("twinkles within bounds, and a still sky does not change", () => {
    const [s] = makeStars(1);
    const base = starAlpha(s!, 0, true);
    expect(starAlpha(s!, 99, true)).toBe(base);
    for (let t = 0; t < 10; t += 0.7) {
      const a = starAlpha(s!, t);
      expect(a).toBeGreaterThan(0);
      expect(a).toBeLessThanOrEqual(base + 1e-9);
    }
  });

  it("aurora ribbons stay in the upper sky and fade at both ends", () => {
    for (const r of RIBBONS) {
      for (let u = 0; u <= 1; u += 0.1) {
        const y = ribbonY(r, u, 5);
        expect(y).toBeGreaterThan(0);
        expect(y).toBeLessThan(0.5);
      }
      expect(ribbonStrength(r, 0, 1)).toBeCloseTo(0, 5);
      expect(ribbonStrength(r, 1, 1)).toBeCloseTo(0, 5);
      expect(ribbonStrength(r, 0.5, 1)).toBeGreaterThan(0);
      expect(ribbonStrength(r, 2, 1)).toBeGreaterThanOrEqual(0);
    }
  });

  it("shooting stars come 14 to 30 seconds apart and head downward", () => {
    expect(nextShootingIn(() => 0)).toBe(14);
    expect(nextShootingIn(() => 0.999)).toBeLessThanOrEqual(30);
    const rnd = mulberry32(11);
    for (let i = 0; i < 30; i++) {
      const s = makeStreak(rnd);
      expect(s.dy).toBeGreaterThan(0);
      expect(Math.hypot(s.dx, s.dy)).toBeCloseTo(1, 5);
      expect(s.life).toBeGreaterThan(0);
    }
  });

  it("dims the sky on quiet (reading) pages", () => {
    expect(skyDim(false)).toEqual({ aurora: 1, stars: 1 });
    const q = skyDim(true);
    expect(q.aurora).toBeLessThan(1);
    expect(q.stars).toBeLessThan(1);
  });
});
