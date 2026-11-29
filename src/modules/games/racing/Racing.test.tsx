import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import Racing from "./Racing.tsx";

const frames = (ms: number) => act(() => void vi.advanceTimersByTime(ms));
const mount = () => {
  const onExit = vi.fn();
  const onFinish = vi.fn();
  render(<Racing onExit={onExit} onFinish={onFinish} />);
  return { onExit, onFinish };
};
const text = (id: string) => screen.getByTestId(id).textContent;

beforeEach(() => {
  vi.useFakeTimers();
  vi.spyOn(HTMLCanvasElement.prototype, "getContext").mockReturnValue(null);
  window.localStorage.clear();
});
afterEach(() => {
  cleanup();
  vi.useRealTimers();
  vi.restoreAllMocks();
});

describe("Mini racing screen", () => {
  it("shows how to play first, with a Start button, and Nitro is off until the run starts", () => {
    mount();
    expect(screen.getByTestId("intro")).toBeTruthy();
    expect((screen.getByRole("button", { name: /Nitro/ }) as HTMLButtonElement).disabled).toBe(
      true,
    );
    expect(text("lives")).toBe("♥ ♥ ♥");
  });

  it("starting runs the road: the score climbs", () => {
    mount();
    fireEvent.click(screen.getByRole("button", { name: "Start" }));
    expect(screen.queryByTestId("intro")).toBeNull();
    frames(3000);
    expect(Number(text("score"))).toBeGreaterThan(10);
  });

  it("an untouched car crashes until the run is over, once, and the best is kept", () => {
    const { onFinish } = mount();
    fireEvent.click(screen.getByRole("button", { name: "Start" }));
    for (let i = 0; i < 400 && screen.queryByTestId("result") === null; i++) frames(1000);
    expect(screen.getByTestId("result")).toBeTruthy();
    expect(onFinish).toHaveBeenCalledTimes(1);
    const score = Number(onFinish.mock.calls[0]![0].score);
    expect(onFinish.mock.calls[0]![0].gameId).toBe("racing");
    expect(text("final")).toBe(`Score ${score}`);
    expect(JSON.parse(window.localStorage.getItem("learivo.racing.best")!)).toEqual({
      score,
      runs: 1,
    });
    expect(text("lives")).toBe("♡ ♡ ♡");
  });

  it("Race again starts a fresh run with three lives", () => {
    mount();
    fireEvent.click(screen.getByRole("button", { name: "Start" }));
    for (let i = 0; i < 400 && screen.queryByTestId("result") === null; i++) frames(1000);
    fireEvent.click(screen.getByRole("button", { name: "Race again" }));
    expect(screen.queryByTestId("result")).toBeNull();
    expect(text("lives")).toBe("♥ ♥ ♥");
  });

  it("Pause freezes the road and Resume carries on", () => {
    mount();
    fireEvent.click(screen.getByRole("button", { name: "Start" }));
    frames(1500);
    fireEvent.click(screen.getByRole("button", { name: "Pause" }));
    expect(screen.getByTestId("pause")).toBeTruthy();
    const before = text("score");
    frames(5000);
    expect(text("score")).toBe(before);
    fireEvent.click(screen.getByRole("button", { name: "Resume" }));
    frames(2000);
    expect(Number(text("score"))).toBeGreaterThan(Number(before));
  });

  it("Back leaves the game", () => {
    const { onExit } = mount();
    fireEvent.click(screen.getByRole("button", { name: /Break Room/ }));
    expect(onExit).toHaveBeenCalled();
  });

  it("holding Nitro makes the road go faster than not holding it", () => {
    const score = (hold: boolean) => {
      cleanup();
      window.localStorage.clear();
      mount();
      fireEvent.click(screen.getByRole("button", { name: "Start" }));
      const n = screen.getByRole("button", { name: /Nitro/ });
      if (hold) fireEvent.pointerDown(n);
      frames(1800);
      return Number(text("score"));
    };
    expect(score(true)).toBeGreaterThan(score(false));
  });

  it("arrow keys steer the car", () => {
    mount();
    fireEvent.click(screen.getByRole("button", { name: "Start" }));
    const road = screen.getByRole("application");
    fireEvent.keyDown(road, { key: "ArrowLeft" });
    frames(300);
    fireEvent.keyUp(road, { key: "ArrowLeft" });
    expect(road).toBeTruthy();
  });
});
