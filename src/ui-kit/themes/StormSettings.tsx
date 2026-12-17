import { useState } from "react";
import { OfflineDownload } from "./offline/OfflineDownload.tsx";
import { stormOffline } from "./offline/stormOffline.ts";
import { setStorm, useStorm } from "./scenes/storm/stormSettings.ts";
import { Choice, MotionControls, Row, Slider, Switch } from "./settingsParts.tsx";
import { stormSound } from "./sound/stormSound.ts";
import { setStormSound, useStormSound } from "./sound/stormSoundSettings.ts";

/** What the student can change about the Thunderstorm: motion, rain, lightning, sound and offline use. */
export function StormSettings({ id }: { id: string }) {
  const s = useStorm();
  const sound = useStormSound();
  const [tested, setTested] = useState<"idle" | "ok" | "silent">("idle");
  const canVibrate = typeof navigator !== "undefined" && typeof navigator.vibrate === "function";
  return (
    <section
      id={id}
      aria-label="Thunderstorm settings"
      className="flex flex-col gap-4 border-t border-line pt-3"
    >
      <div className="flex flex-col gap-3">
        <MotionControls
          hint="Drifting clouds, rain, mist, rough sea and lightning."
          fullHint="Full adds blown leaves, a smoother storm and sway with your phone."
        />
        <div className="flex flex-col gap-1">
          <div className="text-sm font-semibold">Rain</div>
          <Choice
            label="Rain"
            value={s.rain}
            options={[
              ["drizzle", "Drizzle"],
              ["rain", "Rain"],
              ["downpour", "Downpour"],
            ]}
            onChange={(rain) => setStorm({ rain })}
          />
        </div>
        <div className="flex flex-col gap-1">
          <div className="text-sm font-semibold">Lightning</div>
          <Choice
            label="Lightning"
            value={s.lightning}
            options={[
              ["off", "Off"],
              ["soft", "Soft"],
              ["full", "Full"],
            ]}
            onChange={(lightning) => setStorm({ lightning })}
          />
          <div className="text-xs text-muted">
            Soft is gentle and distant. Full is stronger with visible bolts. Flashes are slow and
            never rapid. Off removes flashes completely.
          </div>
        </div>
        <Row title="Rain on the glass" hint="Drops that run down the screen.">
          <Switch
            label="Rain on the glass"
            on={s.glass}
            onChange={(glass) => setStorm({ glass })}
          />
        </Row>
      </div>

      <div className="flex flex-col gap-3 border-t border-line pt-3">
        <Row
          title="Sound effects"
          hint="Rain, wind, the sea and thunder that follows each flash, made on your device."
        >
          <Switch label="Sound effects" on={sound.on} onChange={(on) => setStormSound({ on })} />
        </Row>
        {sound.on && (
          <div className="flex flex-col gap-3">
            <Slider
              label="Volume"
              hint="Everything together."
              value={sound.volume}
              onChange={(volume) => setStormSound({ volume })}
            />
            <Slider
              label="Rain, wind and sea"
              hint="The steady sound of the storm."
              value={sound.ambience}
              onChange={(ambience) => setStormSound({ ambience })}
            />
            <Slider
              label="Thunder"
              hint="Arrives a few seconds after the flash, later when it is far."
              value={sound.thunder}
              onChange={(thunder) => setStormSound({ thunder })}
            />
            {canVibrate && (
              <Row title="Vibrate with thunder" hint="A short buzz as the thunder arrives.">
                <Switch
                  label="Vibrate with thunder"
                  on={s.vibrate}
                  onChange={(vibrate) => setStorm({ vibrate })}
                />
              </Row>
            )}
            <div className="flex flex-col gap-1">
              <button
                type="button"
                className="lv-btn lv-btn-secondary lv-btn-sm self-start"
                onClick={() => setTested(stormSound.preview() ? "ok" : "silent")}
              >
                Test sound
              </button>
              <div role="status" className="text-sm text-muted">
                {tested === "ok" &&
                  "You should hear a roll of thunder. If not, raise your phone's media volume (not the ringer) and check that it is not on silent or Bluetooth."}
                {tested === "silent" &&
                  "The browser is holding the sound back. Tap anywhere on the screen, then tap Test sound again."}
              </div>
            </div>
            <p className="m-0 text-xs text-muted">
              Sound plays only while the Thunderstorm theme is in use, gets quieter on reading and
              question pages, and pauses when you leave the app.
            </p>
          </div>
        )}
      </div>
      <OfflineDownload
        api={stormOffline}
        name="Thunderstorm"
        extra="Sound is made on your device, so it already works offline."
      />
    </section>
  );
}
