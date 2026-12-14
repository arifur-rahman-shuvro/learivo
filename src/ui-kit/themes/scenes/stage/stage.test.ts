import { existsSync } from "node:fs";
import { describe, expect, it, afterEach, vi } from "vitest";
import { effectiveMotion } from "./ForestStage.tsx";
import { STAGE_LAYERS } from "./layers.generated.ts";
import { REGIONS } from "./regions.ts";

const inRange = (n: number) => n >= 0 && n <= 100;

describe("Forest stage layers", () => {
  const keys = ["light", "dark"].flatMap((m) =>
    ["phone", "tablet", "wide"].map((s) => `${m}-${s}`),
  );

  it("has layers and regions for every picture", () => {
    for (const k of keys) {
      expect(STAGE_LAYERS[k], k).toBeDefined();
      expect(REGIONS[k], k).toBeDefined();
    }
  });

  it("points only at files that exist, with the right branches per mode", () => {
    for (const k of keys) {
      const l = STAGE_LAYERS[k]!;
      expect(existsSync(`public/themes/stage/${l.base}`), `${k} base`).toBe(true);
      const sprites = Object.entries(l.sprites);
      expect(sprites.length, k).toBe(k.startsWith("light") ? 2 : 1);
      for (const [, s] of sprites) {
        expect(existsSync(`public/themes/stage/${s.src}`), s.src).toBe(true);
        expect(inRange(s.x) && inRange(s.y) && inRange(s.x + s.w) && inRange(s.y + s.h)).toBe(true);
      }
    }
    for (const t of ["fog", "cloud", "shimmer", "fall"]) {
      expect(existsSync(`public/themes/stage/${t}.webp`), t).toBe(true);
    }
  });

  it("keeps every region inside its picture, and only the dark one has a waterfall", () => {
    for (const k of keys) {
      const r = REGIONS[k]!;
      const boxes = [r.river, r.clouds, r.fall, r.reflection, ...r.fog].filter(Boolean);
      for (const b of boxes) {
        expect(
          inRange(b!.x) && inRange(b!.y) && inRange(b!.x + b!.w) && inRange(b!.y + b!.h),
          k,
        ).toBe(true);
      }
      expect(Boolean(r.fall), k).toBe(k.startsWith("dark"));
      expect(Boolean(r.clouds), k).toBe(k.startsWith("light"));
    }
  });
});

describe("effectiveMotion", () => {
  afterEach(() => {
    vi.unstubAllGlobals();
    document.documentElement.removeAttribute("data-effects");
  });

  it("follows the student's choice on an ordinary device", () => {
    expect(effectiveMotion("subtle")).toBe("subtle");
    expect(effectiveMotion("off")).toBe("off");
  });

  it("is always off for reduced motion and Low effects", () => {
    vi.stubGlobal("matchMedia", () => ({
      matches: true,
      addEventListener() {},
      removeEventListener() {},
    }));
    expect(effectiveMotion("full")).toBe("off");
    vi.unstubAllGlobals();
    document.documentElement.setAttribute("data-effects", "low");
    expect(effectiveMotion("full")).toBe("off");
  });

  it("trims Full to Subtle on modest hardware and turns off for Data Saver", () => {
    vi.stubGlobal("navigator", { deviceMemory: 2, hardwareConcurrency: 8 });
    expect(effectiveMotion("full")).toBe("subtle");
    vi.stubGlobal("navigator", { connection: { saveData: true } });
    expect(effectiveMotion("subtle")).toBe("off");
  });
});
