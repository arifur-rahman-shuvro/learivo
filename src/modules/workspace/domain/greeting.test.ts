import { describe, expect, it } from "vitest";
import { dayPart, firstName, greetingFor, homeLine } from "./greeting.ts";

const at = (h: number, m = 0) => new Date(2026, 11, 12, h, m);

describe("greeting", () => {
  it("picks the part of the day by the hour", () => {
    expect(dayPart(at(4, 59))).toBe("late");
    expect(dayPart(at(5))).toBe("morning");
    expect(dayPart(at(11, 59))).toBe("morning");
    expect(dayPart(at(12))).toBe("afternoon");
    expect(dayPart(at(16, 59))).toBe("afternoon");
    expect(dayPart(at(17))).toBe("evening");
    expect(dayPart(at(21, 59))).toBe("evening");
    expect(dayPart(at(22))).toBe("late");
    expect(dayPart(at(0))).toBe("late");
  });

  it("adds the first name only when there is one", () => {
    expect(greetingFor(at(9), "Sara Khan")).toBe("Good morning, Sara");
    expect(greetingFor(at(19), "  Rafi ")).toBe("Good evening, Rafi");
    expect(greetingFor(at(14), "")).toBe("Good afternoon");
    expect(greetingFor(at(2), "Mim")).toBe("Up late, Mim");
    expect(firstName("   ")).toBe("");
  });

  it("says only true things about the streak and the goal", () => {
    expect(homeLine({ done: 10, goal: 10, streak: 5 })).toBe(
      "Today's goal is done. Your streak is 5 days.",
    );
    expect(homeLine({ done: 12, goal: 10, streak: 1 })).toBe("Today's goal is done. Nice work.");
    expect(homeLine({ done: 3, goal: 10, streak: 1 })).toBe(
      "Your streak is 1 day. Keep it going today.",
    );
    expect(homeLine({ done: 0, goal: 10, streak: 4 })).toBe(
      "Your streak is 4 days. Keep it going today.",
    );
    expect(homeLine({ done: 0, goal: 10, streak: 0 })).toBe(
      "Start a streak with your first questions today.",
    );
  });
});
