import { cleanup, render, waitFor } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { ThemeProvider } from "../../ThemeProvider.tsx";
import { StormScene } from "./StormScene.tsx";
import { createStorm } from "./stormRender.ts";
import { reloadStorm, setStorm } from "./stormSettings.ts";

const calls: string[] = [];
let available = true;
vi.mock("./stormRender.ts", () => ({
  createStorm: vi.fn(async () =>
    available
      ? {
          start: () => calls.push("start"),
          stop: () => calls.push("stop"),
          resize: () => calls.push("resize"),
          destroy: () => calls.push("destroy"),
          update: (o: { lightning: string }) => void calls.push(`update:${o.lightning}`),
        }
      : null,
  ),
}));

beforeEach(() => {
  calls.length = 0;
  available = true;
  localStorage.clear();
  reloadStorm();
  delete document.documentElement.dataset.effects;
  window.location.hash = "#/home";
  window.matchMedia = ((q: string) => ({
    matches: false,
    media: q,
    addEventListener: () => {},
    removeEventListener: () => {},
  })) as unknown as typeof window.matchMedia;
  vi.mocked(createStorm).mockClear();
});
afterEach(cleanup);

const view = () =>
  render(
    <ThemeProvider>
      <StormScene />
    </ThemeProvider>,
  );

describe("StormScene", () => {
  it("shows only the flat picture while Animation is Off (the default)", () => {
    const { container } = view();
    // jsdom's window is landscape (1024 x 768), so the wide set is chosen
    expect(container.querySelector("img")?.getAttribute("src")).toContain(
      "themes/storm/wide/flat.webp",
    );
    expect(container.querySelector("canvas")).toBeNull();
    expect(container.querySelector(".lv-storm")?.getAttribute("data-live")).toBe("false");
    expect(createStorm).not.toHaveBeenCalled();
  });

  it("swaps to the picture set of the new shape after a rotate, once it has loaded", async () => {
    vi.useFakeTimers();
    const w = window.innerWidth;
    const h = window.innerHeight;
    try {
      const { container } = view();
      const box = () => container.querySelector(".lv-storm");
      expect(box()?.getAttribute("data-set")).toBe("wide"); // jsdom starts landscape
      Object.assign(window, { innerWidth: 390, innerHeight: 844 });
      window.dispatchEvent(new Event("resize"));
      expect(box()?.getAttribute("data-set")).toBe("wide"); // waits for the picture
      await vi.advanceTimersByTimeAsync(1300);
      expect(box()?.getAttribute("data-set")).toBe("phone");
    } finally {
      Object.assign(window, { innerWidth: w, innerHeight: h });
      vi.useRealTimers();
    }
  });

  it("starts the storm when Animation is On and fades the canvas in", async () => {
    localStorage.setItem("learivo.motion", "full");
    const { container } = view();
    await waitFor(() =>
      expect(container.querySelector(".lv-storm")?.getAttribute("data-live")).toBe("true"),
    );
    expect(calls).toContain("start");
    expect(vi.mocked(createStorm).mock.calls[0]![0].level).toBe("full");
  });

  it("pushes a changed setting to the running storm without rebuilding it", async () => {
    localStorage.setItem("learivo.motion", "subtle");
    view();
    await waitFor(() => expect(calls).toContain("start"));
    setStorm({ lightning: "off" });
    await waitFor(() => expect(calls).toContain("update:off"));
    expect(createStorm).toHaveBeenCalledTimes(1);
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
    await waitFor(() => expect(createStorm).toHaveBeenCalled());
    await waitFor(() => expect(b.container.querySelector("canvas")).toBeNull());
    expect(b.container.querySelector(".lv-storm")?.getAttribute("data-live")).toBe("false");
  });
});
