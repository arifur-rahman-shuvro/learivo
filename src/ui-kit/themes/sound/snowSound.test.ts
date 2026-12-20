import { beforeEach, describe, expect, it } from "vitest";
import { CHIME_NOTES, snowGains } from "./snowSound.ts";
import {
  DEFAULT_SNOW_SOUND,
  getSnowSound,
  reloadSnowSound,
  sanitizeSnowSound,
  setSnowSound,
} from "./snowSoundSettings.ts";

beforeEach(() => {
  localStorage.clear();
  reloadSnowSound();
});

describe("Snow sound settings", () => {
  it("is off until switched on", () => {
    expect(getSnowSound()).toEqual(DEFAULT_SNOW_SOUND);
    expect(DEFAULT_SNOW_SOUND.on).toBe(false);
  });

  it("keeps volumes between 0 and 1 and ignores junk", () => {
    expect(
      sanitizeSnowSound({ on: true, volume: 9, wind: -1, snowfall: "x", hearth: 0.2, chimes: 3 }),
    ).toEqual({
      on: true,
      volume: 1,
      wind: 0,
      snowfall: DEFAULT_SNOW_SOUND.snowfall,
      hearth: 0.2,
      chimes: true,
    });
    expect(sanitizeSnowSound(null).on).toBe(false);
  });

  it("saves and reloads", () => {
    setSnowSound({ on: true, hearth: 0.1, chimes: false });
    reloadSnowSound();
    expect(getSnowSound()).toMatchObject({ on: true, hearth: 0.1, chimes: false });
    localStorage.setItem("learivo.snowSound", "nope");
    reloadSnowSound();
    expect(getSnowSound().on).toBe(false);
  });

  it("is quieter on reading pages, follows the sliders and keeps snowfall the softest", () => {
    const s = { ...DEFAULT_SNOW_SOUND, on: true, volume: 0.8, wind: 1, snowfall: 1, hearth: 1 };
    const a = snowGains(s, false);
    const q = snowGains(s, true);
    expect(q.wind).toBeLessThan(a.wind);
    expect(q.hearth).toBeLessThan(a.hearth);
    expect(a.master).toBe(0.8);
    expect(snowGains({ ...s, wind: 0 }, false).wind).toBe(0);
    expect(a.snowfall).toBeLessThan(a.wind);
  });

  it("chimes use a calm set of high notes", () => {
    expect(CHIME_NOTES.length).toBeGreaterThanOrEqual(4);
    expect(Math.min(...CHIME_NOTES)).toBeGreaterThan(500);
  });
});
