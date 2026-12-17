import { cleanup, render } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { ThemeProvider } from "../../ThemeProvider.tsx";
import { MidnightScene } from "./MidnightScene.tsx";
import { createSky } from "./skyRender.ts";
import { reloadMidnight } from "./midnightSettings.ts";

const calls: string[] = [];
let available = true;
vi.mock("./skyRender.ts", () => ({
  createSky: vi.fn(() =>
    available
      ? {
          start: () => calls.push("start"),
          stop: () => calls.push("stop"),
          resize: () => calls.push("resize"),
          destroy: () => calls.push("destroy"),
          update: (o: { animate: boolean; aurora: boolean }) =>
            calls.push(`update:${o.animate}:${o.aurora}`),
        }
      : null,
  ),
}));

beforeEach(() => {
  calls.length = 0;
  available = true;
  localStorage.clear();
  reloadMidnight();
  delete document.documentElement.dataset.effects;
  window.location.hash = "#/home";
  window.matchMedia = ((q: string) => ({
    matches: false,
    media: q,
    addEventListener: () => {},
    removeEventListener: () => {},
  })) as unknown as typeof window.matchMedia;
});
afterEach(cleanup);

const view = () =>
  render(
    <ThemeProvider>
      <MidnightScene />
    </ThemeProvider>,
  );

describe("MidnightScene", () => {
  it("draws a still sky while Animation is Off (the default)", () => {
    const { container } = view();
    expect(container.querySelector(".lv-sky")?.getAttribute("data-live")).toBe("false");
    expect(container.querySelector("canvas")).toBeTruthy();
    expect(vi.mocked(createSky).mock.calls.at(-1)![0].animate).toBe(false);
  });

  it("animates when motion is On, and Low effects keeps it still", () => {
    localStorage.setItem("learivo.motion", "subtle");
    const a = view();
    expect(a.container.querySelector(".lv-sky")?.getAttribute("data-live")).toBe("true");
    expect(vi.mocked(createSky).mock.calls.at(-1)![0].level).toBe("subtle");
    a.unmount();
    document.documentElement.dataset.effects = "low";
    const b = view();
    expect(b.container.querySelector(".lv-sky")?.getAttribute("data-live")).toBe("false");
  });

  it("starts, pauses when the page is hidden, and cleans up", () => {
    localStorage.setItem("learivo.motion", "full");
    const { unmount } = view();
    expect(calls).toContain("start");
    Object.defineProperty(document, "hidden", { value: true, configurable: true });
    document.dispatchEvent(new Event("visibilitychange"));
    expect(calls).toContain("stop");
    Object.defineProperty(document, "hidden", { value: false, configurable: true });
    unmount();
    expect(calls.at(-1)).toBe("destroy");
  });

  it("marks itself not live when the canvas cannot be drawn", () => {
    localStorage.setItem("learivo.motion", "full");
    available = false;
    const { container } = view();
    expect(container.querySelector(".lv-sky")?.getAttribute("data-live")).toBe("false");
  });
});
