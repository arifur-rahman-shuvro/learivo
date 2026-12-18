import { beforeEach, describe, expect, it } from "vitest";
import { getStorm, reloadStorm, sanitizeStorm, setStorm } from "./stormSettings.ts";
import { stormBus } from "./stormBus.ts";
import { AVAILABLE, setFor } from "./config.ts";

beforeEach(() => {
  localStorage.clear();
  reloadStorm();
});

describe("Thunderstorm settings", () => {
  it("starts gentle: rain, soft lightning, drops on the glass, no vibration", () => {
    expect(getStorm()).toEqual({ rain: "rain", lightning: "soft", glass: true, vibrate: false });
  });

  it("ignores junk", () => {
    expect(sanitizeStorm(null)).toEqual(getStorm());
    expect(sanitizeStorm({ rain: "flood", lightning: 3, glass: "yes", vibrate: 1 })).toEqual(
      getStorm(),
    );
    expect(sanitizeStorm({ lightning: "full", rain: "downpour" }).lightning).toBe("full");
  });

  it("saves a change and reads it back after a reload", () => {
    setStorm({ lightning: "off", glass: false });
    expect(JSON.parse(localStorage.getItem("learivo.storm")!)).toMatchObject({
      lightning: "off",
      glass: false,
    });
    reloadStorm();
    expect(getStorm().lightning).toBe("off");
    localStorage.setItem("learivo.storm", "{broken");
    reloadStorm();
    expect(getStorm().lightning).toBe("soft");
  });
});

describe("Thunderstorm bus and pictures", () => {
  it("tells listeners about a strike and lets them go", () => {
    const seen: number[] = [];
    const off = stormBus.on((e) => seen.push(e.distance));
    stormBus.emit({ distance: 0.4, power: 1 });
    off();
    stormBus.emit({ distance: 0.9, power: 1 });
    expect(seen).toEqual([0.4]);
    stormBus.setLive(true);
    expect(stormBus.live).toBe(true);
    stormBus.setLive(false);
  });

  it("picks the phone, tablet or wide set by screen shape", () => {
    expect(AVAILABLE).toEqual(["phone", "tablet", "wide"]);
    for (const ratio of [0.45, 0.6]) expect(setFor(ratio)).toBe("phone");
    for (const ratio of [0.75, 1.0]) expect(setFor(ratio)).toBe("tablet");
    for (const ratio of [1.3, 1.78, 2.4]) expect(setFor(ratio)).toBe("wide");
  });
});
