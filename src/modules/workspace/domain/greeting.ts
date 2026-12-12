/** The hello at the top of Home: the right greeting for the hour, and one honest line about today. */

export type DayPart = "morning" | "afternoon" | "evening" | "late";

/** 5 to 11 morning, 12 to 16 afternoon, 17 to 21 evening, 22 to 4 late. */
export function dayPart(now: Date): DayPart {
  const h = now.getHours();
  if (h >= 5 && h < 12) return "morning";
  if (h >= 12 && h < 17) return "afternoon";
  if (h >= 17 && h < 22) return "evening";
  return "late";
}

const WORDS: Record<DayPart, string> = {
  morning: "Good morning",
  afternoon: "Good afternoon",
  evening: "Good evening",
  late: "Up late",
};

/** The first word of the student's name, or "" when none is set. */
export function firstName(name: string): string {
  return name.trim().split(/\s+/)[0] ?? "";
}

/** "Good morning, Sara", or just "Good morning" when there is no name. */
export function greetingFor(now: Date, name: string): string {
  const who = firstName(name);
  return who ? `${WORDS[dayPart(now)]}, ${who}` : WORDS[dayPart(now)];
}

const plural = (n: number, one: string) => `${n} ${one}${n === 1 ? "" : "s"}`;

/**
 * One line from the student's real streak. The cards below already say what is due and how far the
 * goal is, so this line adds the streak instead of repeating them.
 */
export function homeLine(s: { done: number; goal: number; streak: number }): string {
  if (s.done >= s.goal) {
    return s.streak > 1
      ? `Today's goal is done. Your streak is ${plural(s.streak, "day")}.`
      : "Today's goal is done. Nice work.";
  }
  if (s.streak > 0) return `Your streak is ${plural(s.streak, "day")}. Keep it going today.`;
  return "Start a streak with your first questions today.";
}
