import type { ReactNode } from "react";
import type { Mode, ThemeId } from "./types.ts";
import { Scene } from "./scenes/Scene.tsx";
import { Foliage } from "./scenes/Foliage.tsx";
import { ForestStage } from "./scenes/stage/ForestStage.tsx";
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

function ForestFoliage({ mode }: { mode: Mode }) {
  const spec = scenes.forest?.[mode];
  return spec?.kind === "landscape" && spec.foliage ? <Foliage spec={spec.foliage} /> : null;
}

const ForestSlots: ThemeSlots = {
  Background: ({ mode }) => (
    <>
      <SceneFor theme="forest" mode={mode} />
      <ForestStage mode={mode} />
      <ForestFoliage mode={mode} />
      <FallingLeaves mode={mode} />
    </>
  ),
  Loader: ({ size = 28 }) => (
    <svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      className="lv-sway"
      role="img"
      aria-label="Loading"
    >
      <path d="M12 21V11" {...stroke} />
      <path d="M12 12C12 7 8 4.5 4 5c0 4.5 3 7.5 8 7z" fill="var(--lv-accent)" opacity="0.9" />
      <path d="M12 15c0-4 3-6.5 8-6.5 0 4.2-3 6.8-8 6.5z" fill="var(--lv-accent)" opacity="0.55" />
    </svg>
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

const SpaceSlots: ThemeSlots = {
  Background: ({ mode }) => <SceneFor theme="space" mode={mode} />,
  Loader: ({ size = 28 }) => (
    <svg width={size} height={size} viewBox="0 0 24 24" role="img" aria-label="Loading">
      <ellipse
        cx="12"
        cy="12"
        rx="9.5"
        ry="4"
        {...stroke}
        opacity="0.35"
        transform="rotate(-25 12 12)"
      />
      <circle cx="12" cy="12" r="2.6" fill="var(--lv-accent)" />
      <g className="lv-orbit">
        <circle cx="21" cy="12" r="1.8" fill="var(--lv-text)" />
      </g>
    </svg>
  ),
  EmptyArt: () => (
    <svg width="120" height="96" viewBox="0 0 120 96" aria-hidden="true">
      <ellipse
        cx="60"
        cy="52"
        rx="48"
        ry="14"
        fill="none"
        stroke="var(--lv-border-strong)"
        strokeWidth="1.5"
        transform="rotate(-18 60 52)"
      />
      <circle cx="60" cy="48" r="20" fill="var(--lv-accent)" opacity="0.9" />
      <circle cx="94" cy="40" r="4" fill="var(--lv-text)" />
      <circle cx="22" cy="22" r="1.6" fill="var(--lv-text)" opacity="0.8" />
      <circle cx="100" cy="14" r="1.2" fill="var(--lv-text)" opacity="0.6" />
    </svg>
  ),
};

/** Soft light pools drifting slowly behind the glass. Painted with gradients only, no blur filter. */
const GlassSlots: ThemeSlots = {
  ...DefaultSlots,
  Background: () => (
    <div className="lv-glass-scene" aria-hidden="true">
      <span className="lv-glass-orb lv-glass-orb-a" />
      <span className="lv-glass-orb lv-glass-orb-b" />
      <span className="lv-glass-orb lv-glass-orb-c" />
    </div>
  ),
};

export const slots: Record<ThemeId, ThemeSlots> = {
  default: DefaultSlots,
  forest: ForestSlots,
  space: SpaceSlots,
  amoled: { ...DefaultSlots, Background: () => null },
  glass: GlassSlots,
};
