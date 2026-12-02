import { afterEach, describe, expect, it, vi } from "vitest";
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { useState } from "react";
import { Dialog } from "./Dialog.tsx";

afterEach(cleanup);

/** A parent that re-renders and passes a brand-new onClose each time, as most screens do. */
function Host({ onClosed }: { onClosed: () => void }) {
  const [ticks, setTicks] = useState(0);
  return (
    <div>
      <button onClick={() => setTicks(ticks + 1)}>tick {ticks}</button>
      <Dialog open title="Make a card" onClose={() => onClosed()}>
        <textarea aria-label="Back" />
      </Dialog>
    </div>
  );
}

describe("Dialog focus", () => {
  it("keeps focus where the person is typing when the parent re-renders", () => {
    render(<Host onClosed={() => undefined} />);
    const box = screen.getByLabelText("Back");
    box.focus();
    expect(document.activeElement).toBe(box);
    fireEvent.click(screen.getByText(/^tick/));
    fireEvent.click(screen.getByText(/^tick/));
    expect(document.activeElement).toBe(box);
  });

  it("still closes on Escape using the latest onClose", () => {
    const closed = vi.fn();
    render(<Host onClosed={closed} />);
    fireEvent.click(screen.getByText(/^tick/));
    fireEvent.keyDown(document, { key: "Escape" });
    expect(closed).toHaveBeenCalledTimes(1);
  });
});
