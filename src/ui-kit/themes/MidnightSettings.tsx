import { MotionControls, Row, Switch } from "./settingsParts.tsx";
import { setMidnight, useMidnight } from "./scenes/midnight/midnightSettings.ts";

/** What the student can change about the Midnight theme: the sky's movement, aurora and shooting stars. */
export function MidnightSettings({ id }: { id: string }) {
  const s = useMidnight();
  return (
    <section
      id={id}
      aria-label="Midnight settings"
      className="flex flex-col gap-4 border-t border-line pt-3"
    >
      <div className="flex flex-col gap-3">
        <MotionControls
          hint="Stars that twinkle and an aurora that drifts."
          fullHint="Full adds sway with your phone and a smoother sky."
        />
        <Row title="Aurora" hint="Soft green and violet light high in the sky.">
          <Switch label="Aurora" on={s.aurora} onChange={(v) => setMidnight({ aurora: v })} />
        </Row>
        <Row title="Shooting stars" hint="One crosses the sky every now and then (Animation on).">
          <Switch
            label="Shooting stars"
            on={s.shooting}
            onChange={(v) => setMidnight({ shooting: v })}
          />
        </Row>
      </div>
      <p className="m-0 text-xs text-muted">
        The sky is drawn on your device, so it works offline. It gets quieter on reading and
        question pages and stops when you leave the app. Black pixels are off on OLED screens.
      </p>
    </section>
  );
}
