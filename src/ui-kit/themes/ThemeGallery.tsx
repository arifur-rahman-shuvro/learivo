import { useId, useRef, useState } from "react";
import { CheckIcon, SettingsIcon } from "../icons/icons.tsx";
import { ForestSettings } from "./ForestSettings.tsx";
import { MidnightSettings } from "./MidnightSettings.tsx";
import { SnowSettings } from "./SnowSettings.tsx";
import { StormSettings } from "./StormSettings.tsx";
import { resolveMode, supportedModes, themeList } from "./registry.ts";
import { useTheme } from "./ThemeProvider.tsx";
import type { Mode, ThemeDefinition } from "./types.ts";

/** The screens pictured for every theme, in swipe order. Pictures: public/themes (pnpm theme-shots). */
const SHOTS = [
  ["home", "Home"],
  ["practice", "Practice"],
  ["review", "Review"],
  ["progress", "Progress"],
] as const;

/** One theme's swipeable pictures, with a caption and dots that follow the swipe. */
function Previews({ theme, mode }: { theme: ThemeDefinition; mode: Mode }) {
  const strip = useRef<HTMLDivElement>(null);
  const [index, setIndex] = useState(0);
  const onScroll = () => {
    const el = strip.current;
    const first = el?.firstElementChild as HTMLElement | undefined;
    if (!el || !first) return;
    const step = first.offsetWidth + 8; // picture plus the gap between pictures
    setIndex(Math.max(0, Math.min(SHOTS.length - 1, Math.round(el.scrollLeft / step))));
  };
  return (
    <div className="flex w-[150px] shrink-0 flex-col gap-2 sm:w-[190px]">
      <div
        ref={strip}
        onScroll={onScroll}
        role="group"
        tabIndex={0}
        aria-label={`${theme.name} previews. Swipe or use the arrow keys to see more screens.`}
        className="flex snap-x snap-mandatory gap-2 overflow-x-auto rounded-control pb-1 [scrollbar-width:none] [&::-webkit-scrollbar]:hidden"
      >
        {SHOTS.map(([id, label]) => (
          <img
            key={id}
            src={`/themes/${theme.id}-${mode}-${id}.webp`}
            alt={`${theme.name} theme, ${mode} mode: the ${label} screen`}
            width={280}
            height={560}
            loading="lazy"
            decoding="async"
            draggable={false}
            className="aspect-[1/2] w-[88%] shrink-0 snap-center rounded-control border border-line object-cover object-top"
          />
        ))}
      </div>
      <div className="flex items-center justify-between gap-2 text-xs text-muted" aria-hidden>
        <span>{SHOTS[index]?.[1]}</span>
        <span className="flex gap-1">
          {SHOTS.map(([id], i) => (
            <span
              key={id}
              className={`size-1.5 rounded-full ${i === index ? "bg-accent" : "bg-line-strong"}`}
            />
          ))}
        </span>
      </div>
    </div>
  );
}

/**
 * Every theme as a large card: name and a button on the left, swipeable pictures of the real app
 * on the right. The pictures follow the chosen mode (light or dark) where the theme has it.
 * Forest, Midnight, the Thunderstorm and Snow have a Settings button beside "Use ..." that opens their animation (and, for Forest, sound) controls.
 */
export function ThemeGallery() {
  const { themeId, setTheme, modePreference } = useTheme();
  const [openFor, setOpenFor] = useState<string | null>(null);
  const panelId = useId();
  const wanted: Mode =
    modePreference === "system"
      ? typeof window !== "undefined" &&
        window.matchMedia?.("(prefers-color-scheme: light)").matches
        ? "light"
        : "dark"
      : modePreference;
  return (
    <div role="radiogroup" aria-label="Theme" className="flex flex-col gap-3">
      {themeList.map((t) => {
        const selected = t.id === themeId;
        const modes = supportedModes(t);
        const settingsOpen = openFor === t.id;
        const settingsId = `${panelId}-${t.id}`;
        const hasSettings =
          t.id === "forest" || t.id === "midnight" || t.id === "storm" || t.id === "snow";
        return (
          <div
            key={t.id}
            className={`lv-card flex flex-col gap-3 p-3 ${selected ? "ring-2 ring-accent" : ""}`}
          >
            <div className="flex items-stretch gap-3">
              <div className="flex min-w-0 flex-1 flex-col justify-between gap-4">
                <button
                  type="button"
                  role="radio"
                  aria-checked={selected}
                  onClick={() => setTheme(t.id)}
                  className="flex flex-col gap-1.5 rounded-control p-2 text-left"
                >
                  <span className="text-xl font-bold leading-tight">{t.name}</span>
                  <span className="text-sm text-muted">{t.description}</span>
                  <span className="mt-1 text-xs text-muted">
                    {modes.length > 1 ? "Light and dark" : "Dark only"}
                  </span>
                </button>
                <div className="flex flex-wrap items-center gap-2 px-2">
                  {selected ? (
                    <span className="inline-flex min-h-10 items-center justify-center gap-1.5 rounded-pill bg-accent px-4 text-sm font-semibold text-on-accent">
                      <CheckIcon size={16} />
                      In use
                    </span>
                  ) : (
                    <button
                      type="button"
                      onClick={() => setTheme(t.id)}
                      className="inline-flex min-h-10 items-center justify-center rounded-pill border border-line-strong px-4 text-sm font-semibold"
                    >
                      Use {t.name}
                    </button>
                  )}
                  {hasSettings && (
                    <button
                      type="button"
                      aria-label={`${t.name} settings`}
                      aria-expanded={settingsOpen}
                      aria-controls={settingsId}
                      onClick={() => setOpenFor(settingsOpen ? null : t.id)}
                      className={`inline-flex min-h-10 items-center justify-center gap-1.5 rounded-pill border px-4 text-sm font-semibold ${
                        settingsOpen ? "border-accent text-accent" : "border-line-strong"
                      }`}
                    >
                      <SettingsIcon size={16} />
                      Settings
                    </button>
                  )}
                </div>
              </div>
              <Previews theme={t} mode={resolveMode(t, wanted)} />
            </div>
            {hasSettings &&
              settingsOpen &&
              (t.id === "midnight" ? (
                <MidnightSettings id={settingsId} />
              ) : t.id === "storm" ? (
                <StormSettings id={settingsId} />
              ) : t.id === "snow" ? (
                <SnowSettings id={settingsId} />
              ) : (
                <ForestSettings id={settingsId} />
              ))}
          </div>
        );
      })}
    </div>
  );
}
