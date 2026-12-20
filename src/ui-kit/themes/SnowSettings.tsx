import { useState } from "react";
import { useTheme } from "./ThemeProvider.tsx";
import { OfflineDownload } from "./offline/OfflineDownload.tsx";
import { snowOffline } from "./offline/snowOffline.ts";
import { setSnow, useSnow } from "./scenes/snow/snowSettings.ts";
import { Choice, MotionControls, Row, Slider, Switch } from "./settingsParts.tsx";
import { snowSound } from "./sound/snowSound.ts";
import { setSnowSound, useSnowSound } from "./sound/snowSoundSettings.ts";

/** What the student can change about Snow: motion, snowfall, wind, frost, aurora, sound and offline use. */
export function SnowSettings({ id }: { id: string }) {
  const s = useSnow();
  const sound = useSnowSound();
  const { mode } = useTheme();
  const [tested, setTested] = useState<"idle" | "ok" | "silent">("idle");
  return (
    <section
      id={id}
      aria-label="Snow settings"
      className="flex flex-col gap-4 border-t border-line pt-3"
    >
      <div className="flex flex-col gap-3">
        <MotionControls
          hint="Falling snow, drifting clouds and mist, a shimmering lake, swaying pines and a glint on the snow."
          fullHint="Full adds a shooting star, birds by day, frost in the corners and sway with your phone."
        />
        <Row title="Snowfall" hint="Flakes falling in front of the scene.">
          <Switch label="Snowfall" on={s.snowfall} onChange={(snowfall) => setSnow({ snowfall })} />
        </Row>
        {s.snowfall && (
          <div className="flex flex-col gap-1">
            <div className="text-sm font-semibold">Density</div>
            <Choice
              label="Density"
              value={s.density}
              options={[
                ["light", "Light"],
                ["normal", "Normal"],
                ["heavy", "Heavy"],
              ]}
              onChange={(density) => setSnow({ density })}
            />
          </div>
        )}
        <div className="flex flex-col gap-1">
          <div className="text-sm font-semibold">Wind</div>
          <Choice
            label="Wind"
            value={s.wind}
            options={[
              ["calm", "Calm"],
              ["breezy", "Breezy"],
              ["gusty", "Gusty"],
            ]}
            onChange={(wind) => setSnow({ wind })}
          />
          <div className="text-xs text-muted">
            Leans the snow and the pines, moves the smoke, and the sound follows.
          </div>
        </div>
        <Row
          title="Frost effects"
          hint="A ring of frost and snow crystals when you press a main button, and frost that grows in the corners when you leave the screen alone."
        >
          <Switch label="Frost effects" on={s.frost} onChange={(frost) => setSnow({ frost })} />
        </Row>
        {mode === "dark" && (
          <div className="flex flex-col gap-1">
            <div className="text-sm font-semibold">Aurora</div>
            <Choice
              label="Aurora"
              value={s.aurora}
              options={[
                ["off", "Off"],
                ["soft", "Soft"],
                ["full", "Full"],
              ]}
              onChange={(aurora) => setSnow({ aurora })}
            />
            <div className="text-xs text-muted">
              A dim green glow in the night sky. It never gets bright. Dark mode only.
            </div>
          </div>
        )}
      </div>

      <div className="flex flex-col gap-3 border-t border-line pt-3">
        <Row
          title="Sound effects"
          hint="Wind, soft snowfall and a crackling fire, made on your device."
        >
          <Switch label="Sound effects" on={sound.on} onChange={(on) => setSnowSound({ on })} />
        </Row>
        {sound.on && (
          <div className="flex flex-col gap-3">
            <Slider
              label="Volume"
              hint="Everything together."
              value={sound.volume}
              onChange={(volume) => setSnowSound({ volume })}
            />
            <Slider
              label="Wind"
              hint="The wind over the lake."
              value={sound.wind}
              onChange={(wind) => setSnowSound({ wind })}
            />
            <Slider
              label="Snowfall"
              hint="A very soft hush."
              value={sound.snowfall}
              onChange={(snowfall) => setSnowSound({ snowfall })}
            />
            <Slider
              label="Hearth"
              hint="The fire in the cabin."
              value={sound.hearth}
              onChange={(hearth) => setSnowSound({ hearth })}
            />
            <Row title="Soft chime on buttons" hint="A quiet bell when you press a main button.">
              <Switch
                label="Soft chime on buttons"
                on={sound.chimes}
                onChange={(chimes) => setSnowSound({ chimes })}
              />
            </Row>
            <div className="flex flex-col gap-1">
              <button
                type="button"
                className="lv-btn lv-btn-secondary lv-btn-sm self-start"
                onClick={() => setTested(snowSound.preview() ? "ok" : "silent")}
              >
                Test sound
              </button>
              <div role="status" className="text-sm text-muted">
                {tested === "ok" &&
                  "You should hear a soft bell. If not, raise your phone's media volume (not the ringer) and check that it is not on silent or Bluetooth."}
                {tested === "silent" &&
                  "The browser is holding the sound back. Tap anywhere on the screen, then tap Test sound again."}
              </div>
            </div>
            <p className="m-0 text-xs text-muted">
              Sound plays only while the Snow theme is in use, gets quieter on reading and question
              pages, and pauses when you leave the app.
            </p>
          </div>
        )}
      </div>
      <OfflineDownload
        api={snowOffline}
        name="Snow"
        extra="Both Light and Dark are saved. Sound is made on your device, so it already works offline."
      />
    </section>
  );
}
