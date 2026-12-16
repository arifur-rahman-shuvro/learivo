import { cleanup, render, waitFor } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { ThemeProvider } from "../../ThemeProvider.tsx";
import { ForestScene } from "./ForestScene.tsx";
import { shapeFor } from "./config.ts";

const calls: string[] = [];
let engineAvailable = true;
vi.mock("./engine.ts", () => ({
  createEngine: vi.fn(async () =>
    engineAvailable
      ? {
          setLevel: (l: string) => calls.push(`level:${l}`),
          setQuiet: (q: boolean) => calls.push(`quiet:${q}`),
          resize: () => calls.push("resize"),
          start: () => calls.push("start"),
          stop: () => calls.push("stop"),
          destroy: () => calls.push("destroy"),
        }
      : null,
  ),
}));

function size(w: number, h: number) {
  Object.defineProperty(window, "innerWidth", { value: w, configurable: true });
  Object.defineProperty(window, "innerHeight", { value: h, configurable: true });
}

beforeEach(() => {
  calls.length = 0;
  engineAvailable = true;
  localStorage.clear();
  window.location.hash = "#/home";
  window.matchMedia = ((q: string) => ({
    matches: false,
    media: q,
    addEventListener: () => {},
    removeEventListener: () => {},
  })) as unknown as typeof window.matchMedia;
  size(390, 844);
});
afterEach(cleanup);

const view = (mode: "light" | "dark" = "light") =>
  render(
    <ThemeProvider>
      <ForestScene mode={mode} />
    </ThemeProvider>,
  );

describe("ForestScene", () => {
  it("shows only the flat picture while motion is Off (the default)", () => {
    const { container } = view();
    expect(container.querySelector("canvas")).toBeNull();
    expect(container.querySelector("img")?.getAttribute("src")).toContain(
      "themes/forest/light/flat.webp",
    );
    expect(calls).toEqual([]);
  });

  it("starts the engine on portrait screens when motion is on, and stops it when it is switched off", async () => {
    localStorage.setItem("learivo.motion", "full");
    const { container, rerender } = view("dark");
    expect(container.querySelector("canvas")).not.toBeNull();
    await waitFor(() => expect(calls).toContain("start"));
    expect(container.querySelector(".lv-stage")?.getAttribute("data-live")).toBe("true");
    rerender(
      <ThemeProvider>
        <ForestScene mode="light" />
      </ThemeProvider>,
    );
    await waitFor(() => expect(calls).toContain("destroy"));
  });

  it("pauses when the tab is hidden and resumes when it is back", async () => {
    localStorage.setItem("learivo.motion", "subtle");
    view();
    await waitFor(() => expect(calls).toContain("start"));
    Object.defineProperty(document, "hidden", { value: true, configurable: true });
    document.dispatchEvent(new Event("visibilitychange"));
    expect(calls).toContain("stop");
    Object.defineProperty(document, "hidden", { value: false, configurable: true });
    document.dispatchEvent(new Event("visibilitychange"));
    expect(calls.filter((c) => c === "start").length).toBeGreaterThan(1);
  });

  it("keeps the flat picture when WebGL is not available", async () => {
    engineAvailable = false;
    localStorage.setItem("learivo.motion", "full");
    const { container } = view();
    await waitFor(() => expect(container.querySelector("canvas")).toBeNull());
    expect(container.querySelector("img")).not.toBeNull();
  });

  it("uses the wide layered set on landscape screens, and animates it when motion is on", async () => {
    size(1366, 768);
    const { container, rerender } = view("dark");
    // Motion is Off by default: the flat wide picture only.
    expect(container.querySelector("canvas")).toBeNull();
    expect(container.querySelector("img")?.getAttribute("src")).toContain(
      "themes/forest/dark-wide/flat.webp",
    );
    expect(container.querySelector(".lv-stage")?.getAttribute("data-shape")).toBe("wide");
    cleanup();
    localStorage.setItem("learivo.motion", "full");
    const again = view("light");
    expect(again.container.querySelector("canvas")).not.toBeNull();
    await waitFor(() => expect(calls).toContain("start"));
    const { createEngine } = await import("./engine.ts");
    const last = vi.mocked(createEngine).mock.calls.at(-1)![0];
    expect(last.layout).toBe("wide");
    expect(last.mode).toBe("light");
    void rerender;
  });

  it("passes the phone layout on portrait screens", async () => {
    localStorage.setItem("learivo.motion", "subtle");
    view();
    await waitFor(() => expect(calls).toContain("start"));
    const { createEngine } = await import("./engine.ts");
    expect(vi.mocked(createEngine).mock.calls.at(-1)![0].layout).toBe("phone");
  });

  it("uses the tablet layered set on upright tablets, and rebuilds when it is turned", async () => {
    size(768, 1024);
    localStorage.setItem("learivo.motion", "full");
    const { container } = view("dark");
    expect(container.querySelector("img")?.getAttribute("src")).toContain(
      "themes/forest/dark-tablet/flat.webp",
    );
    expect(container.querySelector(".lv-stage")?.getAttribute("data-shape")).toBe("tablet");
    await waitFor(() => expect(calls).toContain("start"));
    const { createEngine } = await import("./engine.ts");
    expect(vi.mocked(createEngine).mock.calls.at(-1)![0].layout).toBe("tablet");
    calls.length = 0;
    size(1024, 768);
    window.dispatchEvent(new Event("resize"));
    await waitFor(() => expect(calls).toContain("destroy"));
    expect(container.querySelector(".lv-stage")?.getAttribute("data-shape")).toBe("wide");
  });

  it("picks the set nearest the screen shape: 10:16 stays phone, 4:5 is tablet", () => {
    size(800, 1000);
    expect(view().container.querySelector(".lv-stage")?.getAttribute("data-shape")).toBe("tablet");
    cleanup();
    size(800, 1280);
    expect(view().container.querySelector(".lv-stage")?.getAttribute("data-shape")).toBe("phone");
  });

  it("rebuilds the scene when the screen is turned sideways", async () => {
    localStorage.setItem("learivo.motion", "subtle");
    const { container } = view();
    await waitFor(() => expect(calls).toContain("start"));
    calls.length = 0;
    size(844, 390);
    window.dispatchEvent(new Event("resize"));
    await waitFor(() => expect(calls).toContain("destroy"));
    await waitFor(() => expect(calls).toContain("start"));
    expect(container.querySelector(".lv-stage")?.getAttribute("data-shape")).toBe("wide");
  });

  it("animates near-square screens too, with the nearest set", async () => {
    localStorage.setItem("learivo.motion", "full");
    size(1024, 900);
    const first = view();
    expect(first.container.querySelector("canvas")).not.toBeNull();
    expect(first.container.querySelector(".lv-stage")?.getAttribute("data-shape")).toBe("tablet");
    cleanup();
    size(1100, 900);
    const second = view();
    expect(second.container.querySelector("canvas")).not.toBeNull();
    expect(second.container.querySelector(".lv-stage")?.getAttribute("data-shape")).toBe("wide");
  });

  it("shapeFor splits at the geometric means of the sets' shapes", () => {
    expect(shapeFor(0.46)).toBe("phone");
    expect(shapeFor(0.5625)).toBe("phone");
    expect(shapeFor(0.65)).toBe("phone");
    expect(shapeFor(0.66)).toBe("tablet");
    expect(shapeFor(1)).toBe("tablet");
    expect(shapeFor(1.15)).toBe("tablet");
    expect(shapeFor(1.16)).toBe("wide");
    expect(shapeFor(2.4)).toBe("wide");
  });
});
