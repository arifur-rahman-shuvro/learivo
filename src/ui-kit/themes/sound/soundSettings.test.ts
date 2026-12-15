import { beforeEach, describe, expect, it } from "vitest";
import {
  DEFAULT_SOUND,
  SOUND_KEY,
  getSound,
  reloadSound,
  sanitizeSound,
  setSound,
} from "./soundSettings.ts";

beforeEach(() => {
  localStorage.clear();
  reloadSound();
});

describe("sound settings", () => {
  it("start switched off with comfortable volumes", () => {
    expect(getSound()).toEqual(DEFAULT_SOUND);
    expect(DEFAULT_SOUND.on).toBe(false);
  });

  it("are remembered and clamped to 0..1", () => {
    setSound({ on: true, nature: 5, wildlife: -2 });
    const saved = JSON.parse(localStorage.getItem(SOUND_KEY)!);
    expect(saved).toMatchObject({ on: true, nature: 1, wildlife: 0 });
    reloadSound();
    expect(getSound().on).toBe(true);
  });

  it("recover from damaged saved data", () => {
    localStorage.setItem(SOUND_KEY, "{not json");
    reloadSound();
    expect(getSound()).toEqual(DEFAULT_SOUND);
    expect(sanitizeSound({ on: "yes", master: "loud", effects: NaN })).toEqual(DEFAULT_SOUND);
    expect(sanitizeSound(null)).toEqual(DEFAULT_SOUND);
  });
});
