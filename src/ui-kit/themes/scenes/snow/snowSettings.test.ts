import { beforeEach, describe, expect, it } from "vitest";
import { getSnow, reloadSnow, sanitizeSnow, setSnow } from "./snowSettings.ts";

beforeEach(() => {
  localStorage.clear();
  reloadSnow();
});

describe("Snow settings", () => {
  it("start with snowfall, normal density, a breeze, frost and a soft aurora", () => {
    expect(getSnow()).toEqual({
      snowfall: true,
      density: "normal",
      wind: "breezy",
      frost: true,
      aurora: "soft",
    });
  });

  it("ignore junk and keep only known values", () => {
    expect(sanitizeSnow({ density: "blizzard", wind: 3, frost: "yes", aurora: "x" })).toEqual(
      getSnow(),
    );
    expect(sanitizeSnow(null)).toEqual(getSnow());
    expect(sanitizeSnow({ density: "heavy", wind: "gusty", aurora: "full" })).toMatchObject({
      density: "heavy",
      wind: "gusty",
      aurora: "full",
    });
  });

  it("save and reload, and survive broken storage", () => {
    setSnow({ density: "light", frost: false });
    reloadSnow();
    expect(getSnow()).toMatchObject({ density: "light", frost: false });
    localStorage.setItem("learivo.snow", "nope");
    reloadSnow();
    expect(getSnow().density).toBe("normal");
  });
});
