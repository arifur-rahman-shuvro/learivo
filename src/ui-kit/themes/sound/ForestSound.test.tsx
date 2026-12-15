import { act, cleanup, render } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { ForestSound } from "./ForestSound.tsx";
import { reloadSound, setSound } from "./soundSettings.ts";

const calls: string[] = [];
vi.mock("./soundEngine.ts", () => ({
  forestSound: {
    start: (mode: string) => calls.push(`start:${mode}`),
    stop: () => calls.push("stop"),
    setMode: (mode: string) => calls.push(`mode:${mode}`),
    setVolumes: (_s: unknown, quiet: boolean) => calls.push(`vol:${quiet}`),
  },
}));

beforeEach(() => {
  calls.length = 0;
  localStorage.clear();
  reloadSound();
  window.location.hash = "#/home";
});
afterEach(cleanup);

describe("ForestSound", () => {
  it("makes no sound while the switch is off", () => {
    render(<ForestSound mode="light" />);
    expect(calls.some((c) => c.startsWith("start"))).toBe(false);
  });

  it("starts when switched on, follows the mode and stops when switched off or unmounted", () => {
    const { rerender, unmount } = render(<ForestSound mode="light" />);
    act(() => setSound({ on: true }));
    expect(calls).toContain("start:light");
    rerender(<ForestSound mode="dark" />);
    expect(calls).toContain("mode:dark");
    act(() => setSound({ on: false }));
    expect(calls).toContain("stop");
    calls.length = 0;
    act(() => setSound({ on: true }));
    unmount();
    expect(calls.filter((c) => c === "stop")).toHaveLength(1);
  });

  it("goes quieter on reading and question pages", () => {
    window.location.hash = "#/practice";
    render(<ForestSound mode="light" />);
    expect(calls).toContain("vol:true");
  });
});
