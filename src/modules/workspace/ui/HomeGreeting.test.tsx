import { afterEach, describe, expect, it, vi } from "vitest";
import { cleanup, render, screen, waitFor } from "@testing-library/react";
import HomeGreeting from "./HomeGreeting.tsx";
import { ProfileProvider } from "../../profile/ui/ProfileContext.tsx";
import { MemoryProfile } from "../../profile/data/memoryProfile.ts";

afterEach(() => {
  cleanup();
  vi.useRealTimers();
});

describe("Home greeting", () => {
  it("greets by the hour and the student's first name, with one true line", async () => {
    vi.useFakeTimers({ toFake: ["Date"] });
    vi.setSystemTime(new Date(2026, 11, 12, 19, 30));
    render(
      <ProfileProvider repo={new MemoryProfile({ displayName: "Sara Rahman", avatar: "teal" })}>
        <HomeGreeting numbers={{ done: 4, goal: 10, streak: 2 }} />
      </ProfileProvider>,
    );
    await waitFor(() =>
      expect(screen.getByRole("heading", { level: 1, name: "Good evening, Sara" })).toBeTruthy(),
    );
    expect(screen.getByText("Your streak is 2 days. Keep it going today.")).toBeTruthy();
    expect(screen.getByText("SR")).toBeTruthy();
  });

  it("greets without a name or a number line when there is neither", () => {
    vi.useFakeTimers({ toFake: ["Date"] });
    vi.setSystemTime(new Date(2026, 11, 12, 8, 0));
    render(<HomeGreeting />);
    expect(screen.getByRole("heading", { level: 1, name: "Good morning" })).toBeTruthy();
    expect(screen.queryByText("SR")).toBeNull();
  });

  it("is a plain line, not a heading, where another heading is the page title", () => {
    render(<HomeGreeting asHeading={false} />);
    expect(screen.queryByRole("heading")).toBeNull();
  });
});
