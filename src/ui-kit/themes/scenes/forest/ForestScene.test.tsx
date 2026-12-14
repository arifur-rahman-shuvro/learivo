import { cleanup, render, waitFor } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { ThemeProvider } from "../../ThemeProvider.tsx";
import { ForestScene } from "./ForestScene.tsx";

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

  it("uses the still landscape pictures on wide screens, with no canvas", () => {
    size(1366, 768);
    localStorage.setItem("learivo.motion", "full");
    const { container } = view("dark");
    expect(container.querySelector("canvas")).toBeNull();
    expect(container.querySelector("img")?.getAttribute("src")).toContain("forest-bg-dark-wide");
    expect(container.querySelector(".lv-stage")?.getAttribute("data-portrait")).toBe("false");
  });

  it("uses the tablet picture on near-square screens", () => {
    size(1024, 900);
    const { container } = view();
    expect(container.querySelector("img")?.getAttribute("src")).toContain("forest-bg-light-tablet");
  });
});
