import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { BURST_COUNT, installSnowButtonFx, resetProbe } from "./buttonFx.ts";

describe("installSnowButtonFx", () => {
  let stop: () => void;
  const animate = vi.fn(() => ({}) as Animation);
  beforeEach(() => {
    vi.useFakeTimers();
    resetProbe();
    document.documentElement.setAttribute("data-theme", "snow");
    document.documentElement.setAttribute("data-motion", "full");
    (HTMLElement.prototype as unknown as { animate: unknown }).animate = animate;
    animate.mockClear();
    document.body.innerHTML =
      '<button class="lv-btn lv-btn-primary" id="p">Go</button><button class="lv-btn lv-btn-secondary" id="s">No</button><button class="lv-btn" id="o">Other</button><button class="lv-btn lv-btn-primary" id="d" disabled>X</button>';
    stop = installSnowButtonFx("/");
  });
  afterEach(() => {
    stop();
    vi.useRealTimers();
    for (const a of ["data-motion", "data-theme", "data-snow-frost"])
      document.documentElement.removeAttribute(a);
  });
  const press = (id: string) =>
    document
      .getElementById(id)!
      .dispatchEvent(new MouseEvent("pointerdown", { bubbles: true, clientX: 30, clientY: 40 }));

  it("a main button gets a frost ring, a burst of crystals and a glint for under a second", () => {
    press("p");
    expect(animate).toHaveBeenCalledTimes(1 + BURST_COUNT);
    expect(document.getElementById("p")!.hasAttribute("data-frost")).toBe(true);
    vi.advanceTimersByTime(1000);
    expect(document.getElementById("p")!.hasAttribute("data-frost")).toBe(false);
  });

  it("a secondary button only gets the ring", () => {
    press("s");
    expect(animate).toHaveBeenCalledTimes(1);
    expect(document.getElementById("s")!.hasAttribute("data-frost")).toBe(false);
  });

  it("does nothing for other or disabled buttons, when motion is Off, Frost effects are off or in another theme", () => {
    press("o");
    press("d");
    document.documentElement.setAttribute("data-snow-frost", "off");
    press("p");
    document.documentElement.setAttribute("data-snow-frost", "on");
    document.documentElement.setAttribute("data-motion", "off");
    press("p");
    document.documentElement.setAttribute("data-motion", "full");
    document.documentElement.setAttribute("data-theme", "forest");
    press("p");
    expect(animate).not.toHaveBeenCalled();
  });

  it("stops listening once removed", () => {
    stop();
    press("p");
    expect(animate).not.toHaveBeenCalled();
  });
});
