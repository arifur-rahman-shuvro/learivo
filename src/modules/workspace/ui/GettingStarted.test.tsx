import { afterEach, describe, expect, it, vi } from "vitest";
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { GettingStarted } from "./HomeParts.tsx";

afterEach(() => {
  cleanup();
  window.localStorage.clear();
});

describe("Getting started list", () => {
  it("counts the steps that are done and gives each open step its button", () => {
    const run = vi.fn();
    render(
      <GettingStarted
        steps={[
          { title: "Add your questions", done: true },
          { title: "Finish your first practice", done: false, action: { label: "Practise", run } },
          { title: "Save a backup file", done: false, action: { label: "Back up", run: vi.fn() } },
        ]}
      />,
    );
    expect(screen.getByTestId("start-count").textContent).toBe("1 of 3 done");
    expect(screen.getAllByRole("button", { name: /Practise|Back up/ })).toHaveLength(2);
    fireEvent.click(screen.getByRole("button", { name: "Practise" }));
    expect(run).toHaveBeenCalledTimes(1);
    expect(screen.getByText("(done)")).toBeTruthy();
  });

  it("goes away when every step is done", () => {
    const { container } = render(<GettingStarted steps={[{ title: "a", done: true }]} />);
    expect(container.textContent).toBe("");
  });

  it("Hide this removes it and stays hidden next time", () => {
    const steps = [{ title: "a", done: false, action: { label: "Go", run: vi.fn() } }];
    const { unmount } = render(<GettingStarted steps={steps} />);
    fireEvent.click(screen.getByRole("button", { name: "Hide this" }));
    expect(screen.queryByText("Getting started")).toBeNull();
    unmount();
    render(<GettingStarted steps={steps} />);
    expect(screen.queryByText("Getting started")).toBeNull();
  });
});
