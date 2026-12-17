import { useId } from "react";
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

/** A row of choices where exactly one is picked (a radio group made of buttons). */
export function Choice<T extends string>({
  label,
  value,
  options,
  onChange,
}: {
  label: string;
  value: T;
  options: [T, string][];
  onChange: (v: T) => void;
}) {
  return (
    <div role="radiogroup" aria-label={label} className="flex flex-wrap items-center gap-2">
      {options.map(([v, text]) => (
        <button
          key={v}
          type="button"
          role="radio"
          aria-checked={v === value}
          onClick={() => onChange(v)}
          className={`lv-btn lv-btn-sm ${v === value ? "lv-btn-primary" : "lv-btn-secondary"}`}
        >
          {text}
        </button>
      ))}
    </div>
  );
}

/** A volume slider, 0 to 100 in steps of 5. */
export function Slider({
  label,
  hint,
  value,
  onChange,
}: {
  label: string;
  hint: string;
  value: number;
  onChange: (v: number) => void;
}) {
  const id = useId();
  const pct = Math.round(value * 100);
  return (
    <div className="flex flex-col gap-1">
      <div className="flex items-baseline justify-between gap-2">
        <label htmlFor={id} className="text-sm font-semibold">
          {label}
        </label>
        <span className="text-sm tabular-nums text-muted" aria-hidden>
          {pct}%
        </span>
      </div>
      <input
        id={id}
        type="range"
        min={0}
        max={100}
        step={5}
        value={pct}
        aria-valuetext={`${pct} percent`}
        onChange={(e) => onChange(Number(e.target.value) / 100)}
        className="h-11 w-full cursor-pointer accent-[var(--lv-accent)]"
      />
      <div className="text-xs text-muted">{hint}</div>
    </div>
  );
}
