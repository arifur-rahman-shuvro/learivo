import { useId, useState } from "react";
import { useTheme, type MotionLevel } from "./ThemeProvider.tsx";
import { playForestUi, previewForestSound } from "./sound/soundEngine.ts";
import { setSound, useSoundSettings, type SoundSettings } from "./sound/soundSettings.ts";

function Row({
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

function Switch({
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

function Volume({
  label,
  hint,
  field,
  settings,
}: {
  label: string;
  hint: string;
  field: "master" | "nature" | "wildlife" | "effects";
  settings: SoundSettings;
}) {
  const id = useId();
  const value = Math.round(settings[field] * 100);
  return (
    <div className="flex flex-col gap-1">
      <div className="flex items-baseline justify-between gap-2">
        <label htmlFor={id} className="text-sm font-semibold">
          {label}
        </label>
        <span className="text-sm tabular-nums text-muted" aria-hidden>
          {value}%
        </span>
      </div>
      <input
        id={id}
        type="range"
        min={0}
        max={100}
        step={5}
        value={value}
        aria-valuetext={`${value} percent`}
        onChange={(e) => setSound({ [field]: Number(e.target.value) / 100 })}
        // Let go of the effects slider and hear what it controls.
        onPointerUp={field === "effects" ? () => playForestUi("tap") : undefined}
        className="h-11 w-full cursor-pointer accent-[var(--lv-accent)]"
      />
      <div className="text-xs text-muted">{hint}</div>
    </div>
  );
}

/** Everything the student can change about the Forest theme itself: movement and sound. */
export function ForestSettings({ id }: { id: string }) {
  const { motion, setMotion, leavesOn, setLeavesOn } = useTheme();
  const sound = useSoundSettings();
  const animated = motion !== "off";
  const [tested, setTested] = useState<"idle" | "ok" | "silent">("idle");
  return (
    <section
      id={id}
      aria-label="Forest settings"
      className="flex flex-col gap-4 border-t border-line pt-3"
    >
      <div className="flex flex-col gap-3">
        <Row title="Animation" hint="Wind in the branches, drifting fog, flowing water, birds.">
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
            <span className="text-sm text-muted">
              Full adds birds, butterflies, fireflies and sway with your phone.
            </span>
          </div>
        )}
        <Row title="Falling leaves" hint="Leaves drift down over the screen.">
          <Switch label="Falling leaves" on={leavesOn} onChange={setLeavesOn} />
        </Row>
      </div>

      <div className="flex flex-col gap-3 border-t border-line pt-3">
        <Row
          title="Sound effects"
          hint="Wind that follows the trees, water, birds, crickets at night, and soft button sounds."
        >
          <Switch label="Sound effects" on={sound.on} onChange={(v) => setSound({ on: v })} />
        </Row>
        {sound.on && (
          <div className="flex flex-col gap-3">
            <Volume label="Volume" hint="Everything together." field="master" settings={sound} />
            <Volume
              label="Nature"
              hint="Wind, water and rustling leaves."
              field="nature"
              settings={sound}
            />
            <Volume
              label="Wildlife"
              hint="Birds by day; crickets and an owl at night."
              field="wildlife"
              settings={sound}
            />
            <Volume
              label="Buttons"
              hint="Taps, toggles and the chime on a message."
              field="effects"
              settings={sound}
            />
            <div className="flex flex-col gap-1">
              <button
                type="button"
                className="lv-btn lv-btn-secondary lv-btn-sm self-start"
                onClick={() => setTested(previewForestSound() ? "ok" : "silent")}
              >
                Test sound
              </button>
              <div role="status" className="text-sm text-muted">
                {tested === "ok" &&
                  "You should hear a chime and a bird. If not, raise your phone's media volume (not the ringer) and check that it is not on silent or Bluetooth."}
                {tested === "silent" &&
                  "The browser is holding the sound back. Tap anywhere on the screen, then tap Test sound again."}
              </div>
            </div>
            <p className="m-0 text-xs text-muted">
              Sound plays only while the Forest theme is in use, gets quieter on reading and
              question pages, and pauses when you leave the app.
            </p>
          </div>
        )}
      </div>
    </section>
  );
}
