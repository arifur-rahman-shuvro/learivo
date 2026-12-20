import { cleanup, render, waitFor } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { ThemeProvider } from "../../ThemeProvider.tsx";
import { SnowScene } from "./SnowScene.tsx";
import { createSnow } from "./snowRender.ts";
import { reloadSnow, setSnow } from "./snowSettings.ts";
import type { Mode } from "./config.ts";

const calls: string[] = [];
let available = true;
vi.mock("./snowRender.ts", () => ({
  createSnow: vi.fn(async () =>
    available
      ? {
          start: () => calls.push("start"),
          stop: () => calls.push("stop"),
          resize: () => calls.push("resize"),
          destroy: () => calls.push("destroy"),
          update: (o: { density: string }) => void calls.push(`update:${o.density}`),
        }
      : null,
  ),
}));

beforeEach(() => {
  calls.length = 0;
  available = true;
  localStorage.clear();
  reloadSnow();
  delete document.documentElement.dataset.effects;
  window.location.hash = "#/home";
  window.matchMedia = ((q: string) => ({
    matches: false,
    media: q,
    addEventListener: () => {},
    removeEventListener: () => {},
  })) as unknown as typeof window.matchMedia;
  vi.mocked(createSnow).mockClear();
});
afterEach(cleanup);

const view = (mode: Mode = "light") =>
  render(
    <ThemeProvider>
      <SnowScene mode={mode} />
    </ThemeProvider>,
  );

describe("SnowScene", () => {
  it("shows only the flat picture of the mode while Animation is Off (the default)", () => {
    const { container } = view("dark");
    expect(container.querySelector("img")?.getAttribute("src")).toContain(
      "themes/snow/dark/phone/flat.webp",
    );
    expect(container.querySelector("canvas")).toBeNull();
    expect(container.querySelector(".lv-snow")?.getAttribute("data-live")).toBe("false");
    expect(container.querySelector(".lv-snow")?.getAttribute("data-mode")).toBe("dark");
    expect(createSnow).not.toHaveBeenCalled();
  });

  it("starts the scene when Animation is On, with the mode, and fades the canvas in", async () => {
    localStorage.setItem("learivo.motion", "full");
    const { container } = view("dark");
    await waitFor(() =>
      expect(container.querySelector(".lv-snow")?.getAttribute("data-live")).toBe("true"),
    );
    expect(calls).toContain("start");
    const o = vi.mocked(createSnow).mock.calls[0]![0];
    expect(o.level).toBe("full");
    expect(o.mode).toBe("dark");
  });

  it("pushes a changed setting to the running scene without rebuilding it", async () => {
    localStorage.setItem("learivo.motion", "subtle");
    view();
    await waitFor(() => expect(calls).toContain("start"));
    setSnow({ density: "heavy" });
    await waitFor(() => expect(calls).toContain("update:heavy"));
    expect(createSnow).toHaveBeenCalledTimes(1);
  });

  it("publishes the Frost effects switch on the page for the buttons", () => {
    const { unmount } = view();
    expect(document.documentElement.getAttribute("data-snow-frost")).toBe("on");
    setSnow({ frost: false });
    return waitFor(() =>
      expect(document.documentElement.getAttribute("data-snow-frost")).toBe("off"),
    ).then(() => {
      unmount();
      expect(document.documentElement.hasAttribute("data-snow-frost")).toBe(false);
    });
  });

  it("grows frost corners only in Full motion with Frost effects on", async () => {
    localStorage.setItem("learivo.motion", "subtle");
    const a = view();
    await waitFor(() => expect(calls).toContain("start"));
    expect(a.container.querySelector(".lv-snow-frost")).toBeNull();
    a.unmount();
    localStorage.setItem("learivo.motion", "full");
    const b = view();
    expect(b.container.querySelectorAll(".lv-snow-corner")).toHaveLength(4);
  });

  it("sweeps a cold veil when the mode changes, but not the first time", async () => {
    localStorage.setItem("learivo.motion", "full");
    const { container, rerender } = view("light");
    expect(container.querySelector(".lv-snow-wipe")).toBeNull();
    rerender(
      <ThemeProvider>
        <SnowScene mode="dark" />
      </ThemeProvider>,
    );
    await waitFor(() => expect(container.querySelector(".lv-snow-wipe")).not.toBeNull());
  });

  it("pauses when the page is hidden and cleans up", async () => {
    localStorage.setItem("learivo.motion", "full");
    const { unmount } = view();
    await waitFor(() => expect(calls).toContain("start"));
    Object.defineProperty(document, "hidden", { value: true, configurable: true });
    document.dispatchEvent(new Event("visibilitychange"));
    expect(calls).toContain("stop");
    Object.defineProperty(document, "hidden", { value: false, configurable: true });
    unmount();
    expect(calls.at(-1)).toBe("destroy");
  });

  it("stays a still picture with Low effects, and when the canvas cannot be made", async () => {
    localStorage.setItem("learivo.motion", "full");
    document.documentElement.dataset.effects = "low";
    const a = view();
    expect(a.container.querySelector("canvas")).toBeNull();
    a.unmount();
    delete document.documentElement.dataset.effects;
    available = false;
    const b = view();
    await waitFor(() => expect(createSnow).toHaveBeenCalled());
    await waitFor(() => expect(b.container.querySelector("canvas")).toBeNull());
    expect(b.container.querySelector(".lv-snow")?.getAttribute("data-live")).toBe("false");
  });
});
