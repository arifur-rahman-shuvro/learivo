import { describe, expect, it } from "vitest";
import {
  FLASH_CAP,
  NEXT_PHASE,
  PHASES,
  flashAt,
  makeBolt,
  makeDrops,
  makeStrike,
  mulberry32,
  nextStrikeIn,
  phaseDuration,
  rainCount,
  rainSlant,
  stepDrop,
  stormDim,
  strikeLength,
  thunderDelay,
  thunderPower,
} from "./storm.ts";

describe("Thunderstorm rules", () => {
  it("random numbers repeat for the same seed", () => {
    const a = mulberry32(5);
    const b = mulberry32(5);
    for (let i = 0; i < 10; i++) expect(a()).toBe(b());
  });

  it("goes brewing, peak, passing and round again", () => {
    expect(NEXT_PHASE.brewing).toBe("peak");
    expect(NEXT_PHASE.peak).toBe("passing");
    expect(NEXT_PHASE.passing).toBe("brewing");
    const rnd = mulberry32(2);
    for (const p of ["brewing", "peak", "passing"] as const) {
      const d = phaseDuration(p, rnd);
      expect(d).toBeGreaterThanOrEqual(PHASES[p].duration[0]);
      expect(d).toBeLessThanOrEqual(PHASES[p].duration[1]);
    }
  });

  it("strikes come more often at the peak, and reading pages wait twice as long", () => {
    expect(PHASES.peak.gap[1]).toBeLessThan(PHASES.brewing.gap[0] + 10);
    const lo = nextStrikeIn("peak", () => 0, false);
    expect(nextStrikeIn("peak", () => 0, true)).toBe(lo * 2);
    expect(lo).toBe(PHASES.peak.gap[0]);
  });

  it("a flash has at most three pulses, at least 0.2 s apart, and is never a full white-out", () => {
    const rnd = mulberry32(9);
    for (let n = 0; n < 200; n++) {
      const s = makeStrike(rnd, "peak", "full", false);
      let peak = 0;
      for (let t = 0; t < strikeLength(s); t += 0.01) peak = Math.max(peak, flashAt(s, t));
      expect(peak * FLASH_CAP.full).toBeLessThan(0.95);
      expect(s.pulses.length).toBeLessThanOrEqual(3);
      for (let i = 1; i < s.pulses.length; i++)
        expect(s.pulses[i]!.at - s.pulses[i - 1]!.at).toBeGreaterThanOrEqual(0.2);
      // Any one-second window holds at most three pulses.
      for (const p of s.pulses)
        expect(s.pulses.filter((q) => q.at >= p.at && q.at < p.at + 1).length).toBeLessThanOrEqual(
          3,
        );
    }
  });

  it("the next strike never starts before the last one has finished", () => {
    const s = makeStrike(mulberry32(5), "peak", "full", false);
    expect(strikeLength(s) + nextStrikeIn("peak", mulberry32(5), false)).toBeGreaterThan(
      strikeLength(s) + 5,
    );
  });

  it("is dark before the strike and long after it, and the strike has a length", () => {
    const s = makeStrike(mulberry32(1), "peak", "soft", false);
    expect(flashAt(s, -1)).toBe(0);
    expect(flashAt(s, strikeLength(s))).toBeLessThan(0.02);
    expect(strikeLength(s)).toBeGreaterThanOrEqual(1.2);
  });

  it("reading pages get weaker strikes and no visible bolt", () => {
    const rnd = mulberry32(4);
    for (let i = 0; i < 40; i++) {
      const s = makeStrike(rnd, "peak", "full", true);
      expect(s.bolt).toBe(false);
      expect(s.power).toBeLessThanOrEqual(0.5);
    }
  });

  it("Full shows bolts more often than Soft", () => {
    const count = (mode: "soft" | "full") => {
      const rnd = mulberry32(21);
      let n = 0;
      for (let i = 0; i < 400; i++) if (makeStrike(rnd, "brewing", mode, false).bolt) n++;
      return n;
    };
    expect(count("full")).toBeGreaterThan(count("soft"));
  });

  it("thunder is later, softer and lower the further the lightning was", () => {
    expect(thunderDelay(0)).toBeLessThan(thunderDelay(1));
    expect(thunderDelay(0)).toBeGreaterThan(0.5);
    expect(thunderPower(1, 1)).toBeLessThan(thunderPower(1, 0));
    expect(thunderPower(0, 1)).toBeGreaterThanOrEqual(0.1);
  });

  it("makes a forked bolt from top to bottom with thinner branches", () => {
    const segs = makeBolt(mulberry32(3), 0, 0, 0.1, 1);
    expect(segs.length).toBeGreaterThan(30);
    expect(segs.some((s) => s.w < 1)).toBe(true);
    const main = segs.filter((s) => s.w === 1);
    expect(Math.min(...main.map((s) => Math.min(s.y1, s.y2)))).toBeCloseTo(0, 5);
    expect(Math.max(...main.map((s) => Math.max(s.y1, s.y2)))).toBeCloseTo(1, 5);
  });

  it("rain follows the level, the phase and the page", () => {
    const a = 390 * 844;
    expect(rainCount(a, "drizzle", "peak", false)).toBeLessThan(
      rainCount(a, "rain", "peak", false),
    );
    expect(rainCount(a, "rain", "peak", false)).toBeLessThan(
      rainCount(a, "downpour", "peak", false),
    );
    expect(rainCount(a, "rain", "peak", true)).toBeLessThan(rainCount(a, "rain", "peak", false));
    expect(rainCount(1, "drizzle", "passing", true)).toBe(10);
    expect(rainCount(1e9, "downpour", "peak", false)).toBe(520);
  });

  it("makes three depths where near drops are longer, faster and brighter", () => {
    const d = makeDrops(100, mulberry32(8));
    expect(d.far.length + d.mid.length + d.near.length).toBe(100);
    const avg = (l: typeof d.far, k: "len" | "speed" | "alpha") =>
      l.reduce((n, x) => n + x[k], 0) / l.length;
    for (const k of ["len", "speed", "alpha"] as const) {
      expect(avg(d.near, k)).toBeGreaterThan(avg(d.far, k));
    }
  });

  it("drops lean with the wind and come back at the top", () => {
    expect(rainSlant(0)).toBeLessThan(0);
    expect(rainSlant(2)).toBeLessThan(rainSlant(0));
    const drop = { x: 0.5, y: 1.04, len: 0.05, speed: 1, alpha: 1 };
    stepDrop(drop, 0.1, -0.2, 2, mulberry32(1));
    expect(drop.y).toBeLessThan(0);
    const d2 = { x: 0.5, y: 0.2, len: 0.05, speed: 1, alpha: 1 };
    stepDrop(d2, 0.1, -0.2, 2, mulberry32(1));
    expect(d2.y).toBeCloseTo(0.3);
    expect(d2.x).toBeLessThan(0.5);
  });

  it("dims the storm on reading pages", () => {
    expect(stormDim(false)).toEqual({ rain: 1, flash: 1 });
    expect(stormDim(true).rain).toBeLessThan(1);
    expect(stormDim(true).flash).toBeLessThan(1);
  });
});
