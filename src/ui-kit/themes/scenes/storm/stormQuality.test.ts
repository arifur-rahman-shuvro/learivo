import { describe, expect, it } from "vitest";
import { createGovernor, startTier, TIERS } from "./stormQuality.ts";
import { focusFor, FOCUS, setForStable } from "./config.ts";

describe("startTier", () => {
  it("starts full on normal hardware and lower on weak or Save-Data devices", () => {
    expect(startTier({})).toBe(0);
    expect(startTier({ memory: 8, cores: 8 })).toBe(0);
    expect(startTier({ memory: 2, cores: 8 })).toBe(1);
    expect(startTier({ memory: 4, cores: 2 })).toBe(1);
    expect(startTier({ memory: 1 })).toBe(2);
    expect(startTier({ saveData: true, memory: 8 })).toBe(2);
  });
  it("each tier asks for less than the one above", () => {
    for (let i = 1; i < TIERS.length; i++) {
      expect(TIERS[i]!.dpr).toBeLessThan(TIERS[i - 1]!.dpr);
      expect(TIERS[i]!.rain).toBeLessThan(TIERS[i - 1]!.rain);
      expect(TIERS[i]!.strips).toBeLessThan(TIERS[i - 1]!.strips);
    }
  });
});

describe("createGovernor", () => {
  const run = (fps: number, seconds: number, g = createGovernor(() => 30), from = 0) => {
    let t = from;
    let drops = 0;
    while (t < from + seconds * 1000) {
      t += 1000 / fps;
      if (g.frame(t)) drops++;
    }
    return drops;
  };
  it("stays quiet when frames keep up", () => {
    expect(run(30, 20)).toBe(0);
    expect(
      run(
        60,
        20,
        createGovernor(() => 30),
      ),
    ).toBe(0);
  });
  it("asks to step down after two slow windows, once warm-up is over", () => {
    expect(run(15, 3)).toBe(0); // still warming up
    expect(run(15, 20)).toBeGreaterThanOrEqual(1);
  });
  it("one slow window is forgiven, and reset starts over", () => {
    const g = createGovernor(() => 30, 0);
    let t = 0;
    let hit = false;
    for (let i = 0; i < 60; i++) hit = g.frame((t += 1000 / 12)) || hit; // 5 s at 12 fps: slow
    expect(hit).toBe(true);
    g.reset(t);
    expect(g.frame(t + 10)).toBe(false);
  });
});

describe("setForStable", () => {
  it("keeps the showing set just past a boundary, switches once clearly past", () => {
    expect(setForStable(0.68, "phone")).toBe("phone");
    expect(setForStable(0.62, "tablet")).toBe("tablet");
    expect(setForStable(0.8, "phone")).toBe("tablet");
    expect(setForStable(1.18, "tablet")).toBe("tablet");
    expect(setForStable(1.12, "wide")).toBe("wide");
    expect(setForStable(1.5, "tablet")).toBe("wide");
    expect(setForStable(0.4, "tablet")).toBe("phone");
  });
});

describe("focusFor", () => {
  it("keeps more of the sea on a very wide screen and the storm on a folded phone", () => {
    expect(focusFor("wide", 1.78)).toEqual(FOCUS);
    expect(focusFor("wide", 2.4).y).toBeGreaterThan(FOCUS.y);
    expect(focusFor("wide", 5).y).toBeLessThanOrEqual(0.72);
    expect(focusFor("phone", 0.4).x).toBeGreaterThan(FOCUS.x);
    expect(focusFor("phone", 0.56)).toEqual(FOCUS);
    expect(focusFor("tablet", 0.75)).toEqual(FOCUS);
  });
});
