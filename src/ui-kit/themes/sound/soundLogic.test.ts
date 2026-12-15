import { describe, expect, it } from "vitest";
import {
  birdPan,
  busGains,
  fillNoise,
  loudness,
  mulberry32,
  nextBirdIn,
  pickBird,
  rustleGainFor,
  uiKindFor,
  whistleGainFor,
  windAmount,
  windClockAt,
  windGainFor,
  windHzFor,
  type BirdKind,
  type ElementInfo,
} from "./soundLogic.ts";
import { DEFAULT_SOUND } from "./soundSettings.ts";
import { gustAt, windSpeed } from "../scenes/forest/wind.ts";

const el = (o: Partial<ElementInfo> = {}): ElementInfo => ({
  tag: "button",
  role: null,
  disabled: false,
  primary: false,
  checked: null,
  isSlider: false,
  ...o,
});

describe("wind sound", () => {
  it("gets louder, higher and brighter as the wind strengthens, like the picture", () => {
    expect(windGainFor(1.9)).toBeGreaterThan(windGainFor(0.15) * 3);
    expect(windHzFor(1.9)).toBeGreaterThan(windHzFor(0.15));
    expect(windAmount(0)).toBe(0);
    expect(windAmount(5)).toBe(1);
    expect(whistleGainFor(0)).toBe(0);
    expect(whistleGainFor(1)).toBeGreaterThan(0.04);
    expect(rustleGainFor(1.8, 0)).toBeGreaterThan(rustleGainFor(0.3, 0));
  });

  it("is driven by the same wind function as the branches and leaves", () => {
    // About 56 s into the page there is a gust: the sound must be at its loudest there.
    const gustT = 56.1;
    expect(gustAt(gustT)).toBeGreaterThan(0.9);
    expect(windGainFor(windSpeed(gustT))).toBeGreaterThan(windGainFor(windSpeed(30)) * 2);
  });

  it("maps audio time to the page's wind clock", () => {
    expect(windClockAt(12, 100, 2)).toBe(110);
  });
});

describe("noise", () => {
  it("is repeatable, stays within range and loops without a jump", () => {
    for (const color of ["white", "pink", "brown"] as const) {
      const a = new Float32Array(20000);
      const b = new Float32Array(20000);
      fillNoise(a, color, 5);
      fillNoise(b, color, 5);
      expect(Array.from(a.slice(0, 50))).toEqual(Array.from(b.slice(0, 50)));
      let peak = 0;
      for (const v of a) peak = Math.max(peak, Math.abs(v));
      expect(peak).toBeLessThanOrEqual(0.9001);
      expect(peak).toBeGreaterThan(0.8);
      // The step from the last sample back to the first is no bigger than a normal step.
      let maxStep = 0;
      for (let i = 1; i < a.length; i++) maxStep = Math.max(maxStep, Math.abs(a[i]! - a[i - 1]!));
      expect(Math.abs(a[0]! - a[a.length - 1]!)).toBeLessThanOrEqual(Math.max(maxStep, 0.05) * 1.5);
    }
  });

  it("gives the same numbers for the same seed", () => {
    const r1 = mulberry32(9);
    const r2 = mulberry32(9);
    expect([r1(), r1(), r1()]).toEqual([r2(), r2(), r2()]);
  });
});

describe("volume", () => {
  it("uses a curve, so half way is a quarter of full power", () => {
    expect(loudness(0.5)).toBeCloseTo(0.25);
    expect(loudness(-1)).toBe(0);
    expect(loudness(7)).toBe(1);
  });

  it("is silent at zero and quieter on reading pages, except for button sounds", () => {
    const zero = busGains({ ...DEFAULT_SOUND, master: 0 }, false);
    expect(zero.master).toBe(0);
    const calm = busGains(DEFAULT_SOUND, false);
    const quiet = busGains(DEFAULT_SOUND, true);
    expect(quiet.nature).toBeLessThan(calm.nature);
    expect(quiet.wildlife).toBeLessThan(calm.wildlife * 0.5);
    expect(quiet.effects).toBe(calm.effects);
  });
});

describe("birds", () => {
  it("only calls an owl at night and a mix of day birds by day", () => {
    const none = new Set<BirdKind>();
    for (const r of [0, 0.3, 0.7, 0.99]) expect(pickBird("dark", r, none)).toBe("owl");
    const seen = new Set<BirdKind>();
    for (let i = 0; i < 100; i++) seen.add(pickBird("light", i / 100, none));
    expect([...seen].sort()).toEqual(["coo", "koel", "tweet", "warble", "whistle"]);
  });

  it("does not repeat a long call straight away", () => {
    expect(pickBird("light", 0.8, new Set<BirdKind>(["coo"]))).toBe("tweet");
    expect(pickBird("light", 0.95, new Set<BirdKind>(["koel"]))).toBe("tweet");
  });

  it("is busier in the morning, quieter at dusk and rare at night", () => {
    expect(nextBirdIn("light", 7, 0.5)).toBeLessThan(nextBirdIn("light", 13, 0.5));
    expect(nextBirdIn("light", 18, 0.5)).toBeGreaterThan(nextBirdIn("light", 13, 0.5));
    expect(nextBirdIn("dark", 22, 0)).toBeGreaterThan(30);
  });

  it("moves a crossing bird from one ear to the other", () => {
    expect(birdPan(1, 0)).toBeLessThan(-0.8);
    expect(birdPan(1, 1)).toBeGreaterThan(0.8);
    expect(birdPan(-1, 0)).toBeGreaterThan(0.8);
    expect(birdPan(-1, 1)).toBeLessThan(-0.8);
  });
});

describe("interface sounds", () => {
  it("picks a sound for each kind of control and stays quiet for sliders and disabled ones", () => {
    expect(uiKindFor(el({ primary: true }))).toBe("press");
    expect(uiKindFor(el())).toBe("tap");
    expect(uiKindFor(el({ role: "switch", checked: "false" }))).toBe("tickOn");
    expect(uiKindFor(el({ role: "switch", checked: "true" }))).toBe("tickOff");
    expect(uiKindFor(el({ role: "radio", checked: "false" }))).toBe("tickOn");
    expect(uiKindFor(el({ disabled: true }))).toBeNull();
    expect(uiKindFor(el({ role: "slider", isSlider: true }))).toBeNull();
  });
});
