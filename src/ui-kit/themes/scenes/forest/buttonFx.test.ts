import { existsSync } from "node:fs";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { flightPath, installButtonFx } from "./buttonFx.ts";

describe("flightPath", () => {
  const path = flightPath({ vx: 120, vy: -300, spin: 4 }, () => 0.5);

  it("is thrown up, then gravity brings it down", () => {
    const top = Math.min(...path.map((p) => p.y));
    expect(top).toBeLessThan(-20);
    expect(path.at(-1)!.y).toBeGreaterThan(top);
    expect(path.every((p) => Number.isFinite(p.x + p.y + p.r))).toBe(true);
  });

  it("air drag slows it: each step moves less than a free throw would", () => {
    const dx = path[1]!.x - path[0]!.x;
    const late = path.at(-1)!.x - path.at(-2)!.x;
    expect(late).toBeLessThan(dx);
  });

  it("wind carries it further downwind", () => {
    const calm = flightPath({ vx: 0, vy: -200, spin: 0 }, () => 0);
    const windy = flightPath({ vx: 0, vy: -200, spin: 0 }, () => 2);
    expect(windy.at(-1)!.x).toBeGreaterThan(calm.at(-1)!.x + 5);
  });

  it("spins steadily", () => {
    expect(path[10]!.r).toBeCloseTo(4 * 10 * 0.05, 5);
  });
});

describe("installButtonFx", () => {
  let stop: () => void;
  const animate = vi.fn(() => ({}) as Animation);
  beforeEach(() => {
    document.documentElement.setAttribute("data-theme", "forest");
    document.documentElement.setAttribute("data-motion", "full");
    (HTMLElement.prototype as unknown as { animate: unknown }).animate = animate;
    animate.mockClear();
    document.body.innerHTML =
      '<button class="lv-btn lv-btn-primary" id="b">Go</button><button class="lv-btn" id="s">No</button>';
    stop = installButtonFx("/");
  });
  afterEach(() => {
    stop();
    document.documentElement.removeAttribute("data-motion");
    document.documentElement.removeAttribute("data-theme");
  });
  const press = (id: string) =>
    document
      .getElementById(id)!
      .dispatchEvent(new MouseEvent("pointerdown", { bubbles: true, clientX: 30, clientY: 40 }));

  it("makes a main button bloom and throws leaves when motion is on", () => {
    press("b");
    expect(document.getElementById("b")!.hasAttribute("data-bloom")).toBe(true);
    expect(animate).toHaveBeenCalledTimes(7);
  });

  it("does nothing for other buttons, when motion is Off, or in another theme", () => {
    press("s");
    document.documentElement.setAttribute("data-motion", "off");
    press("b");
    document.documentElement.setAttribute("data-motion", "full");
    document.documentElement.setAttribute("data-theme", "default");
    press("b");
    expect(animate).not.toHaveBeenCalled();
    expect(document.getElementById("b")!.hasAttribute("data-bloom")).toBe(false);
  });
});

describe("extras pictures", () => {
  it("all exist", () => {
    for (const f of [
      "tile-light",
      "tile-dark",
      "progress-light",
      "progress-dark",
      "burst",
      "leaves",
      "vine-left",
      "vine-right",
      "corner",
      "spinner",
      "birds",
      "butterflies",
    ]) {
      expect(existsSync(`public/themes/forest/extras/${f}.webp`), f).toBe(true);
    }
  });
});
