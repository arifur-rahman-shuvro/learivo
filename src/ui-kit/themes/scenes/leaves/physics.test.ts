import { describe, expect, it } from "vitest";
import { FLAT_SPEED, simulate, wind } from "./physics.ts";

describe("falling leaf physics", () => {
  const run = simulate(7, 30);

  it("falls, at a gentle speed that never runs away", () => {
    const last = run[run.length - 1]!;
    expect(last.y).toBeGreaterThan(900);
    const speeds = run.map((p) => p.vy);
    expect(Math.max(...speeds)).toBeLessThan(330);
    const mean = speeds.reduce((a, b) => a + b, 0) / speeds.length;
    expect(mean).toBeGreaterThan(20);
    expect(mean).toBeLessThan(FLAT_SPEED * 2.2);
  });

  it("flutters: it swings from side to side and tilts both ways, not straight down", () => {
    // Remove the steady drift and look at what is left: a back-and-forth.
    const xs = run.map((p) => p.x);
    const tilts = run.map((p) => p.tilt);
    expect(Math.max(...tilts)).toBeGreaterThan(0.25);
    expect(Math.min(...tilts)).toBeLessThan(-0.25);
    let reversals = 0;
    for (let i = 60; i < xs.length - 1; i += 30) {
      const a = xs[i]! - xs[i - 30]!;
      const b = xs[i + 30 > xs.length - 1 ? xs.length - 1 : i + 30]! - xs[i]!;
      if (a * b < 0) reversals++;
    }
    expect(reversals).toBeGreaterThan(1);
  });

  it("is carried along by the wind", () => {
    const drift = run[run.length - 1]!.x - run[0]!.x;
    expect(drift).toBeGreaterThan(40);
    expect(wind(0, 0, 0).wx).toBeGreaterThan(0);
  });

  it("is the same every time for the same seed, and differs between leaves", () => {
    expect(simulate(7, 5)).toEqual(simulate(7, 5));
    expect(simulate(8, 5)[299]!.x).not.toBe(simulate(7, 5)[299]!.x);
  });

  it("stays finite for a long run", () => {
    for (const p of simulate(3, 120)) {
      expect(Number.isFinite(p.x) && Number.isFinite(p.y) && Number.isFinite(p.tilt)).toBe(true);
      expect(Math.abs(p.tilt)).toBeLessThan(40);
    }
  });
});
