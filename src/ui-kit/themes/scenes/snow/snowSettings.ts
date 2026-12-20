import { useSyncExternalStore } from "react";
import type { Aurora, Density, Wind } from "./snow.ts";

/** What the student can switch in the Snow theme (Animation itself is the shared Background motion setting). */
export interface SnowSettings {
  /** Falling snow on or off (the pictures still move). */
  snowfall: boolean;
  density: Density;
  wind: Wind;
  /** Frost on buttons and in the corners of the screen. */
  frost: boolean;
  /** Dark mode only. */
  aurora: Aurora;
}

const KEY = "learivo.snow";
const DEFAULTS: SnowSettings = {
  snowfall: true,
  density: "normal",
  wind: "breezy",
  frost: true,
  aurora: "soft",
};

const DENSITY: Density[] = ["light", "normal", "heavy"];
const WIND: Wind[] = ["calm", "breezy", "gusty"];
const AURORA: Aurora[] = ["off", "soft", "full"];

export function sanitizeSnow(raw: unknown): SnowSettings {
  const o = (raw && typeof raw === "object" ? raw : {}) as Record<string, unknown>;
  const pick = <T extends string>(v: unknown, list: T[], d: T): T =>
    list.includes(v as T) ? (v as T) : d;
  return {
    snowfall: typeof o.snowfall === "boolean" ? o.snowfall : DEFAULTS.snowfall,
    density: pick(o.density, DENSITY, DEFAULTS.density),
    wind: pick(o.wind, WIND, DEFAULTS.wind),
    frost: typeof o.frost === "boolean" ? o.frost : DEFAULTS.frost,
    aurora: pick(o.aurora, AURORA, DEFAULTS.aurora),
  };
}

function load(): SnowSettings {
  try {
    const raw = localStorage.getItem(KEY);
    return sanitizeSnow(raw ? JSON.parse(raw) : null);
  } catch {
    return { ...DEFAULTS };
  }
}

let current = load();
const listeners = new Set<() => void>();

export const getSnow = () => current;

export function setSnow(patch: Partial<SnowSettings>) {
  current = sanitizeSnow({ ...current, ...patch });
  try {
    localStorage.setItem(KEY, JSON.stringify(current));
  } catch {
    /* Private window: the choice lasts until the page closes. */
  }
  listeners.forEach((l) => l());
}

/** Test hook: read storage again. */
export function reloadSnow() {
  current = load();
  listeners.forEach((l) => l());
}

export function useSnow(): SnowSettings {
  return useSyncExternalStore(
    (l) => {
      listeners.add(l);
      return () => {
        listeners.delete(l);
      };
    },
    getSnow,
    getSnow,
  );
}
