import { beforeEach, describe, expect, it } from "vitest";
import { stormGains } from "./stormSound.ts";
import {
  DEFAULT_STORM_SOUND,
  getStormSound,
  reloadStormSound,
  sanitizeStormSound,
  setStormSound,
} from "./stormSoundSettings.ts";

beforeEach(() => {
  localStorage.clear();
  reloadStormSound();
});

describe("Thunderstorm sound settings", () => {
  it("is off until switched on", () => {
    expect(getStormSound()).toEqual(DEFAULT_STORM_SOUND);
    expect(DEFAULT_STORM_SOUND.on).toBe(false);
  });

  it("keeps volumes between 0 and 1 and ignores junk", () => {
    expect(sanitizeStormSound({ on: true, volume: 9, ambience: -1, thunder: "x" })).toEqual({
      on: true,
      volume: 1,
      ambience: 0,
      thunder: DEFAULT_STORM_SOUND.thunder,
    });
    expect(sanitizeStormSound(null).on).toBe(false);
  });

  it("saves and reloads", () => {
    setStormSound({ on: true, thunder: 0.2 });
    reloadStormSound();
    expect(getStormSound()).toMatchObject({ on: true, thunder: 0.2 });
    localStorage.setItem("learivo.stormSound", "nope");
    reloadStormSound();
    expect(getStormSound().on).toBe(false);
  });

  it("is quieter on reading pages and follows the sliders", () => {
    const s = { on: true, volume: 0.8, ambience: 1, thunder: 1 };
    const a = stormGains(s, false);
    const q = stormGains(s, true);
    expect(q.ambience).toBeLessThan(a.ambience);
    expect(q.thunder).toBeLessThan(a.thunder);
    expect(a.master).toBe(0.8);
    expect(stormGains({ ...s, thunder: 0 }, false).thunder).toBe(0);
  });
});
