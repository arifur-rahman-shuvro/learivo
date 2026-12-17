import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { installStormButtonFx, resetProbe, SPARK_COUNT } from "./buttonFx.ts";

describe("installStormButtonFx", () => {
  let stop: () => void;
  const animate = vi.fn(() => ({}) as Animation);
  beforeEach(() => {
    vi.useFakeTimers();
    resetProbe();
    document.documentElement.setAttribute("data-theme", "storm");
    document.documentElement.setAttribute("data-motion", "full");
    (HTMLElement.prototype as unknown as { animate: unknown }).animate = animate;
    animate.mockClear();
    document.body.innerHTML =
      '<button class="lv-btn lv-btn-primary" id="p">Go</button><button class="lv-btn lv-btn-secondary" id="s">No</button><button class="lv-btn" id="o">Other</button><button class="lv-btn lv-btn-primary" id="d" disabled>X</button>';
    stop = installStormButtonFx("/");
  });
  afterEach(() => {
    stop();
    vi.useRealTimers();
    document.documentElement.removeAttribute("data-motion");
    document.documentElement.removeAttribute("data-theme");
  });
  const press = (id: string) =>
    document
      .getElementById(id)!
      .dispatchEvent(new MouseEvent("pointerdown", { bubbles: true, clientX: 30, clientY: 40 }));

  it("a main button rings, sparks and shows the arc for a second", () => {
    press("p");
    expect(animate).toHaveBeenCalledTimes(2 + SPARK_COUNT); // no crown picture in jsdom
    expect(document.getElementById("p")!.hasAttribute("data-arc")).toBe(true);
    vi.advanceTimersByTime(1100);
    expect(document.getElementById("p")!.hasAttribute("data-arc")).toBe(false);
  });

  it("a secondary button only sends rings", () => {
    press("s");
    expect(animate).toHaveBeenCalledTimes(2);
    expect(document.getElementById("s")!.hasAttribute("data-arc")).toBe(false);
  });

  it("does nothing for other or disabled buttons, when motion is Off, or in another theme", () => {
    press("o");
    press("d");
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
