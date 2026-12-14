import { describe, expect, it } from "vitest";
import { Spring, breezeAt, gustAt, turbulence, windForce, windSpeed } from "./wind.ts";

describe("wind", () => {
  it("is a pure function of time, always blowing the same way", () => {
    expect(windSpeed(12.3)).toBe(windSpeed(12.3));
    for (let t = 0; t < 400; t += 0.5) {
      expect(windSpeed(t)).toBeGreaterThan(0.1);
      expect(windSpeed(t)).toBeLessThan(2.2);
      expect(gustAt(t)).toBeGreaterThanOrEqual(0);
      expect(gustAt(t)).toBeLessThanOrEqual(1);
      expect(Math.abs(turbulence(t, 3))).toBeLessThanOrEqual(1);
    }
    expect(breezeAt(0)).toBeGreaterThan(0.2);
  });

  it("has real gusts: the strongest wind is well above the calm", () => {
    let hi = 0;
    let lo = 9;
    for (let t = 0; t < 200; t += 0.25) {
      hi = Math.max(hi, windSpeed(t));
      lo = Math.min(lo, windSpeed(t));
    }
    expect(hi).toBeGreaterThan(lo * 2);
  });
});

describe("Spring", () => {
  it("settles at force / w^2 when pushed steadily", () => {
    const s = new Spring(1, 0.5);
    const w = 2 * Math.PI;
    for (let i = 0; i < 60 * 20; i++) s.step(1 / 60, 3);
    expect(s.x).toBeCloseTo(3 / (w * w), 4);
    expect(Math.abs(s.v)).toBeLessThan(1e-4);
  });

  it("overshoots when under-damped and does not when over-damped", () => {
    const peak = (z: number) => {
      const s = new Spring(1, z);
      let m = 0;
      for (let i = 0; i < 60 * 6; i++) {
        s.step(1 / 60, 40);
        m = Math.max(m, s.x);
      }
      return m / (40 / (2 * Math.PI) ** 2);
    };
    expect(peak(0.2)).toBeGreaterThan(1.3);
    expect(peak(1.5)).toBeLessThan(1.001);
  });

  it("stays stable with big time steps", () => {
    const s = new Spring(2, 0.3);
    for (let i = 0; i < 200; i++) s.step(0.2, 5);
    expect(Number.isFinite(s.x)).toBe(true);
    expect(Math.abs(s.x)).toBeLessThan(1);
  });

  it("a gust pushes harder than a lull", () => {
    // t = 0 is in a gust; t = 30 is between gusts.
    expect(gustAt(0)).toBeGreaterThan(0.9);
    expect(gustAt(30)).toBe(0);
    expect(windForce(0, 1, 0, 0, 1)).toBeGreaterThan(windForce(30, 1, 0, 0, 1) * 2);
  });
});
