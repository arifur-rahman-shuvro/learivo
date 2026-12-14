import { supportedModes, themeList } from "./registry.ts";
import { useTheme } from "./ThemeProvider.tsx";
import { ThemeGallery } from "./ThemeGallery.tsx";
import type { ModePreference } from "./types.ts";

const modeLabels: Record<ModePreference, string> = {
  system: "System",
  light: "Light",
  dark: "Dark",
};

/**
 * Theme and mode choice. `gallery` shows each theme as a large card with swipeable pictures of
 * the app (used in Settings); the default is the compact row of buttons for small spaces.
 */
export function ThemeSwitcher({ variant = "compact" }: { variant?: "compact" | "gallery" }) {
  const {
    theme,
    themeId,
    setTheme,
    modePreference,
    setModePreference,
    leavesOn,
    setLeavesOn,
    motion,
    setMotion,
  } = useTheme();
  const available = supportedModes(theme);
  const modeOptions: ModePreference[] =
    available.length > 1 ? ["system", "light", "dark"] : [available[0] ?? "dark"];

  return (
    <div className="flex flex-col gap-4">
      {variant === "gallery" ? (
        <>
          <fieldset className="m-0 border-0 p-0">
            <legend className="mb-2 text-sm font-semibold">Mode</legend>
            <div role="radiogroup" aria-label="Mode" className="flex flex-wrap gap-2">
              {modeOptions.map((m) => (
                <button
                  key={m}
                  type="button"
                  role="radio"
                  aria-checked={available.length > 1 ? m === modePreference : true}
                  disabled={available.length === 1}
                  onClick={() => setModePreference(m)}
                  className={`lv-btn lv-btn-sm ${(available.length > 1 ? m === modePreference : true) ? "lv-btn-primary" : "lv-btn-secondary"}`}
                >
                  {modeLabels[m]}
                </button>
              ))}
            </div>
            {available.length === 1 && (
              <p className="mt-2 text-sm text-muted">{theme.name} has one mode only.</p>
            )}
          </fieldset>
          {themeId === "forest" && (
            <div className="lv-card flex flex-col gap-2 p-3.5">
              <div>
                <div className="text-sm font-semibold">Background motion</div>
                <div className="text-sm text-muted">
                  Wind in the branches, drifting fog and moving water. Off also stops falling
                  leaves.
                </div>
              </div>
              <div
                role="radiogroup"
                aria-label="Background motion"
                className="flex flex-wrap gap-2"
              >
                {(["off", "subtle", "full"] as const).map((m) => (
                  <button
                    key={m}
                    type="button"
                    role="radio"
                    aria-checked={m === motion}
                    onClick={() => setMotion(m)}
                    className={`lv-btn lv-btn-sm ${m === motion ? "lv-btn-primary" : "lv-btn-secondary"}`}
                  >
                    {m === "off" ? "Off" : m === "subtle" ? "Subtle" : "Full"}
                  </button>
                ))}
              </div>
            </div>
          )}
          {themeId === "forest" && (
            <div className="lv-card flex items-center justify-between gap-3 p-3.5">
              <div className="min-w-0">
                <div className="text-sm font-semibold">Falling leaves</div>
                <div className="text-sm text-muted">Leaves drift down over the Forest theme.</div>
              </div>
              <button
                type="button"
                role="switch"
                aria-checked={leavesOn}
                aria-label="Falling leaves"
                onClick={() => setLeavesOn(!leavesOn)}
                className={`lv-btn lv-btn-sm ${leavesOn ? "lv-btn-primary" : "lv-btn-secondary"}`}
              >
                {leavesOn ? "On" : "Off"}
              </button>
            </div>
          )}
          <section aria-labelledby="theme-gallery-title" className="flex flex-col gap-2">
            <h2 id="theme-gallery-title" className="m-0 text-sm font-semibold">
              Theme
            </h2>
            <ThemeGallery />
          </section>
        </>
      ) : (
        <>
          <fieldset className="m-0 border-0 p-0">
            <legend className="mb-2 text-sm font-semibold">Theme</legend>
            <div role="radiogroup" aria-label="Theme" className="flex flex-wrap gap-2">
              {themeList.map((t) => (
                <button
                  key={t.id}
                  type="button"
                  role="radio"
                  aria-checked={t.id === themeId}
                  onClick={() => setTheme(t.id)}
                  className={`lv-btn ${t.id === themeId ? "lv-btn-primary" : "lv-btn-secondary"}`}
                >
                  {t.name}
                </button>
              ))}
            </div>
            <p className="mt-2 text-sm text-muted">{theme.description}</p>
          </fieldset>

          <fieldset className="m-0 border-0 p-0">
            <legend className="mb-2 text-sm font-semibold">Mode</legend>
            <div role="radiogroup" aria-label="Mode" className="flex flex-wrap gap-2">
              {modeOptions.map((m) => (
                <button
                  key={m}
                  type="button"
                  role="radio"
                  aria-checked={available.length > 1 ? m === modePreference : true}
                  disabled={available.length === 1}
                  onClick={() => setModePreference(m)}
                  className={`lv-btn lv-btn-sm ${(available.length > 1 ? m === modePreference : true) ? "lv-btn-primary" : "lv-btn-secondary"}`}
                >
                  {modeLabels[m]}
                </button>
              ))}
            </div>
            {available.length === 1 && (
              <p className="mt-2 text-sm text-muted">{theme.name} has one mode only.</p>
            )}
          </fieldset>
        </>
      )}
    </div>
  );
}
