import { beforeEach, describe, expect, it } from "vitest";
import { getMidnight, reloadMidnight, sanitizeMidnight, setMidnight } from "./midnightSettings.ts";

beforeEach(() => {
  localStorage.clear();
  reloadMidnight();
});

describe("Midnight settings", () => {
  it("defaults to aurora and shooting stars on", () => {
    expect(getMidnight()).toEqual({ aurora: true, shooting: true });
  });

  it("ignores junk", () => {
    expect(sanitizeMidnight(null)).toEqual({ aurora: true, shooting: true });
    expect(sanitizeMidnight({ aurora: "no", shooting: 1 })).toEqual({
      aurora: true,
      shooting: true,
    });
    expect(sanitizeMidnight({ aurora: false })).toEqual({ aurora: false, shooting: true });
  });

  it("saves a change and reads it back", () => {
    setMidnight({ shooting: false });
    expect(JSON.parse(localStorage.getItem("learivo.midnight")!)).toEqual({
      aurora: true,
      shooting: false,
    });
    setMidnight({ aurora: false });
    reloadMidnight();
    expect(getMidnight()).toEqual({ aurora: false, shooting: false });
  });

  it("survives broken saved text", () => {
    localStorage.setItem("learivo.midnight", "{nope");
    reloadMidnight();
    expect(getMidnight()).toEqual({ aurora: true, shooting: true });
  });
});
