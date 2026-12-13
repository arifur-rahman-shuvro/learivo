import { useMemo } from "react";
import { avatarColor, initials } from "../../profile/domain/profile.ts";
import { useSharedProfile } from "../../profile/ui/ProfileContext.tsx";
import { greetingFor, homeLine } from "../domain/greeting.ts";

/** The top of Home: a greeting for the hour with the student's name, today's date and one true line. */
export default function HomeGreeting({
  numbers,
  actions,
  asHeading = true,
}: {
  /** Today's real numbers. Left out where there are none yet (a brand new account). */
  numbers?: { done: number; goal: number; streak: number };
  actions?: React.ReactNode;
  /** False where another heading is the page title (the starter page). */
  asHeading?: boolean;
}) {
  const shared = useSharedProfile();
  const now = useMemo(() => new Date(), []);
  const name = shared?.profile.displayName ?? "";
  const date = now.toLocaleDateString(undefined, {
    weekday: "long",
    day: "numeric",
    month: "long",
  });
  const mark = initials(name);
  return (
    <header className="lv-card lv-card-bare flex items-start justify-between gap-3 p-4 sm:items-center sm:p-6">
      <div className="flex min-w-0 items-center gap-4">
        {mark && (
          <span
            aria-hidden="true"
            className="hidden size-12 shrink-0 place-items-center sm:grid rounded-full text-lg font-bold text-white shadow-[inset_0_1px_0_rgb(255_255_255/0.35)]"
            style={{ backgroundColor: avatarColor(shared?.profile.avatar ?? "sky") }}
          >
            {mark}
          </span>
        )}
        <div className="min-w-0">
          <p className="m-0 text-sm text-muted">{date}</p>
          {asHeading ? (
            <h1 id="module-title" className="m-0 text-2xl font-bold leading-tight sm:text-3xl">
              {greetingFor(now, name)}
            </h1>
          ) : (
            <p className="m-0 text-2xl font-bold leading-tight sm:text-3xl">
              {greetingFor(now, name)}
            </p>
          )}
          {numbers && <p className="m-0 mt-1 text-sm text-muted">{homeLine(numbers)}</p>}
        </div>
      </div>
      {actions && <div className="shrink-0">{actions}</div>}
    </header>
  );
}
