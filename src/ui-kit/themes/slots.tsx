import type { ReactNode } from "react";
import type { Mode, ThemeId } from "./types.ts";
import { Scene } from "./scenes/Scene.tsx";
import { ForestOfflineSync } from "./offline/ForestOfflineSync.tsx";
import { MidnightScene } from "./scenes/midnight/MidnightScene.tsx";
import { SnowScene } from "./scenes/snow/SnowScene.tsx";
import { SnowOfflineSync } from "./offline/SnowOfflineSync.tsx";
import { SnowSound } from "./sound/SnowSound.tsx";
import { useTheme } from "./ThemeProvider.tsx";
import { StormScene } from "./scenes/storm/StormScene.tsx";
import { StormOfflineSync } from "./offline/StormOfflineSync.tsx";
import { StormSound } from "./sound/StormSound.tsx";
import { ForestSound } from "./sound/ForestSound.tsx";
import { ForestScene } from "./scenes/forest/ForestScene.tsx";
import { FallingLeaves } from "./scenes/leaves/FallingLeaves.tsx";
import { scenes } from "./scenes/specs.ts";

/**
 * Theme slots: the few visual parts that must differ structurally between themes,
 * not only in colour. Components render the slot; the theme decides what it looks like.
 */
export interface ThemeSlots {
  /** Decorative layer behind the app. Must never receive pointer events. */
  Background: (props: { mode: Mode }) => ReactNode;
  /** Loading indicator. */
  Loader: (props: { size?: number }) => ReactNode;
  /** Illustration for empty states. */
  EmptyArt: () => ReactNode;
}

const stroke = {
  fill: "none",
  stroke: "currentColor",
  strokeWidth: 1.75,
  strokeLinecap: "round",
  strokeLinejoin: "round",
} as const;

/** The picture behind the app for a theme and mode, or nothing if the theme has none. */
function SceneFor({ theme, mode }: { theme: ThemeId; mode: Mode }) {
  const spec = scenes[theme]?.[mode];
  return spec ? <Scene spec={spec} uid={`sc-${theme}-${mode}`} /> : null;
}

const DefaultSlots: ThemeSlots = {
  Background: ({ mode }) => <SceneFor theme="default" mode={mode} />,
  Loader: ({ size = 28 }) => (
    <svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      className="lv-spin"
      role="img"
      aria-label="Loading"
    >
      <circle cx="12" cy="12" r="9" {...stroke} opacity="0.2" />
      <path d="M12 3a9 9 0 0 1 9 9" {...stroke} />
    </svg>
  ),
  EmptyArt: () => (
    <svg width="120" height="96" viewBox="0 0 120 96" aria-hidden="true">
      <rect
        x="18"
        y="22"
        width="84"
        height="56"
        rx="12"
        fill="var(--lv-surface-2)"
        stroke="var(--lv-border-strong)"
        strokeWidth="1.5"
      />
      <rect x="30" y="36" width="40" height="6" rx="3" fill="var(--lv-border-strong)" />
      <rect x="30" y="50" width="60" height="6" rx="3" fill="var(--lv-border)" />
      <circle cx="92" cy="24" r="12" fill="var(--lv-accent)" />
      <path
        d="M86.5 24.5l4 4 7-8"
        fill="none"
        stroke="var(--lv-accent-contrast)"
        strokeWidth="2.4"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </svg>
  ),
};

const ForestSlots: ThemeSlots = {
  Background: ({ mode }) => (
    <>
      <SceneFor theme="forest" mode={mode} />
      <ForestScene mode={mode} />
      <FallingLeaves mode={mode} />
      <ForestSound mode={mode} />
      <ForestOfflineSync />
    </>
  ),
  Loader: ({ size = 28 }) => (
    <img
      src={`${import.meta.env.BASE_URL}themes/forest/extras/spinner.webp`}
      width={size}
      height={size}
      className="lv-leaf-spin"
      alt="Loading"
      draggable={false}
    />
  ),
  EmptyArt: () => (
    <svg width="120" height="96" viewBox="0 0 120 96" aria-hidden="true">
      <path d="M60 88V46" stroke="var(--lv-border-strong)" strokeWidth="3" strokeLinecap="round" />
      <path d="M60 52C60 30 42 18 22 20c0 20 14 34 38 32z" fill="var(--lv-accent)" opacity="0.85" />
      <path d="M60 64c0-18 14-28 36-28 0 18-14 30-36 28z" fill="var(--lv-accent)" opacity="0.5" />
      <ellipse cx="60" cy="90" rx="32" ry="4" fill="var(--lv-surface-3)" />
    </svg>
  ),
};

const MidnightSlots: ThemeSlots = {
  Background: () => <MidnightScene />,
  // A thin arc with a dot at its head, like a satellite crossing.
  Loader: ({ size = 28 }) => (
    <svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      className="lv-spin"
      role="img"
      aria-label="Loading"
    >
      <circle cx="12" cy="12" r="9" {...stroke} strokeWidth={1.25} opacity="0.18" />
      <path d="M12 3a9 9 0 0 1 8.2 5.3" {...stroke} strokeWidth={1.25} />
      <circle cx="20.2" cy="8.3" r="1.6" fill="currentColor" />
    </svg>
  ),
  // A crescent moon and two stars in hairline strokes.
  EmptyArt: () => (
    <svg width="120" height="96" viewBox="0 0 120 96" aria-hidden="true">
      <path
        d="M70 20a30 30 0 1 0 22 50 24 24 0 0 1-22-50z"
        fill="none"
        stroke="var(--lv-border-strong)"
        strokeWidth="1.5"
        strokeLinejoin="round"
      />
      <path
        d="M96 22v10M91 27h10"
        stroke="var(--lv-accent)"
        strokeWidth="1.5"
        strokeLinecap="round"
      />
      <path
        d="M30 24v6M27 27h6"
        stroke="var(--lv-border-strong)"
        strokeWidth="1.25"
        strokeLinecap="round"
      />
      <circle cx="40" cy="72" r="1.5" fill="var(--lv-accent)" />
    </svg>
  ),
};

const StormSlots: ThemeSlots = {
  Background: () => (
    <>
      <StormScene />
      <StormSound />
      <StormOfflineSync />
    </>
  ),
  // A thin ring with a small bolt at its head.
  Loader: ({ size = 28 }) => (
    <svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      className="lv-spin"
      role="img"
      aria-label="Loading"
    >
      <circle cx="12" cy="12" r="9" {...stroke} strokeWidth={1.25} opacity="0.18" />
      <path d="M12 3a9 9 0 0 1 8.2 5.3" {...stroke} strokeWidth={1.25} />
      <path d="M20.6 5.8l-2.2 3h2l-1.6 2.8" {...stroke} strokeWidth={1.25} strokeLinejoin="round" />
    </svg>
  ),
  // A cloud with a bolt and two raindrops.
  EmptyArt: () => (
    <svg width="120" height="96" viewBox="0 0 120 96" aria-hidden="true">
      <path
        d="M34 56a16 16 0 0 1 3-31 22 22 0 0 1 42-4 18 18 0 0 1 5 35z"
        fill="none"
        stroke="var(--lv-border-strong)"
        strokeWidth="1.5"
        strokeLinejoin="round"
      />
      <path
        d="M64 50l-9 14h8l-5 16"
        fill="none"
        stroke="var(--lv-accent)"
        strokeWidth="1.75"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
      <path
        d="M38 66l-3 8M84 64l-3 8"
        stroke="var(--lv-border-strong)"
        strokeWidth="1.5"
        strokeLinecap="round"
      />
    </svg>
  ),
};

/** The pine and lantern picture of the current mode for empty states. */
function SnowEmpty() {
  const { mode } = useTheme();
  return (
    <img
      src={`${import.meta.env.BASE_URL}themes/snow/extras/empty-${mode}.webp`}
      width={120}
      height={120}
      alt=""
      aria-hidden="true"
      draggable={false}
      style={{ height: 96, width: "auto" }}
    />
  );
}

const SnowSlots: ThemeSlots = {
  Background: ({ mode }) => (
    <>
      <SnowScene mode={mode} />
      <SnowSound />
      <SnowOfflineSync />
    </>
  ),
  // A thin ring with a small six-armed snowflake at its head.
  Loader: ({ size = 28 }) => (
    <svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      className="lv-spin"
      role="img"
      aria-label="Loading"
    >
      <circle cx="12" cy="12" r="9" {...stroke} strokeWidth={1.25} opacity="0.18" />
      <path d="M12 3a9 9 0 0 1 8.2 5.3" {...stroke} strokeWidth={1.25} />
      <g {...stroke} strokeWidth={1}>
        <path d="M20.2 5.7v5.2M17.9 7l4.5 2.6M17.9 9.6L22.4 7" />
      </g>
    </svg>
  ),
  EmptyArt: SnowEmpty,
};

export const slots: Record<ThemeId, ThemeSlots> = {
  default: DefaultSlots,
  forest: ForestSlots,
  midnight: MidnightSlots,
  storm: StormSlots,
  snow: SnowSlots,
};
