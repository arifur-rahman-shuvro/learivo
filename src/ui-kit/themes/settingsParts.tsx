import { useTheme, type MotionLevel } from "./ThemeProvider.tsx";

/** Pieces shared by the theme settings panels (Forest, Midnight). */

export function Row({
  title,
  hint,
  children,
}: {
  title: string;
  hint: string;
  children: React.ReactNode;
}) {
  return (
    <div className="flex items-center justify-between gap-3">
      <div className="min-w-0">
        <div className="text-sm font-semibold">{title}</div>
        <div className="text-sm text-muted">{hint}</div>
      </div>
      {children}
    </div>
  );
}

export function Switch({
  label,
  on,
  onChange,
}: {
  label: string;
  on: boolean;
  onChange: (v: boolean) => void;
}) {
  return (
    <button
      type="button"
      role="switch"
      aria-checked={on}
      aria-label={label}
      onClick={() => onChange(!on)}
      className={`lv-btn lv-btn-sm min-w-16 shrink-0 ${on ? "lv-btn-primary" : "lv-btn-secondary"}`}
    >
      {on ? "On" : "Off"}
    </button>
  );
}

/** The Animation switch and, when it is on, the Calm / Full choice. Both themes share this one setting. */
export function MotionControls({ hint, fullHint }: { hint: string; fullHint: string }) {
  const { motion, setMotion } = useTheme();
  const animated = motion !== "off";
  return (
    <>
      <Row title="Animation" hint={hint}>
        <Switch label="Animation" on={animated} onChange={(v) => setMotion(v ? "full" : "off")} />
      </Row>
      {animated && (
        <div
          role="radiogroup"
          aria-label="Background motion"
          className="flex flex-wrap items-center gap-2"
        >
          {(
            [
              ["subtle", "Calm"],
              ["full", "Full"],
            ] as [MotionLevel, string][]
          ).map(([m, label]) => (
            <button
              key={m}
              type="button"
              role="radio"
              aria-checked={m === motion}
              onClick={() => setMotion(m)}
              className={`lv-btn lv-btn-sm ${m === motion ? "lv-btn-primary" : "lv-btn-secondary"}`}
            >
              {label}
            </button>
          ))}
          <span className="text-sm text-muted">{fullHint}</span>
        </div>
      )}
    </>
  );
}
