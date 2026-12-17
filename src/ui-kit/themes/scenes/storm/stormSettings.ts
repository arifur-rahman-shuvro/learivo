import { useSyncExternalStore } from "react";
import type { Lightning, RainLevel } from "./storm.ts";

/** What the student can switch in the Thunderstorm (Animation itself is the shared Background motion setting). */
export interface StormSettings {
  rain: RainLevel;
  /** Soft by default: gentle flashes. Full is stronger; Off draws no flashes or bolts. */
  lightning: Lightning;
  /** Raindrops running down the screen. */
  glass: boolean;
  /** A short buzz with each thunder (phones that can vibrate). */
  vibrate: boolean;
}

const KEY = "learivo.storm";
const DEFAULTS: StormSettings = { rain: "rain", lightning: "soft", glass: true, vibrate: false };

const RAIN: RainLevel[] = ["drizzle", "rain", "downpour"];
const LIGHT: Lightning[] = ["off", "soft", "full"];

export function sanitizeStorm(raw: unknown): StormSettings {
  const o = (raw && typeof raw === "object" ? raw : {}) as Record<string, unknown>;
  return {
    rain: RAIN.includes(o.rain as RainLevel) ? (o.rain as RainLevel) : DEFAULTS.rain,
    lightning: LIGHT.includes(o.lightning as Lightning)
      ? (o.lightning as Lightning)
      : DEFAULTS.lightning,
    glass: typeof o.glass === "boolean" ? o.glass : DEFAULTS.glass,
    vibrate: typeof o.vibrate === "boolean" ? o.vibrate : DEFAULTS.vibrate,
  };
}

function load(): StormSettings {
  try {
    const raw = localStorage.getItem(KEY);
    return sanitizeStorm(raw ? JSON.parse(raw) : null);
  } catch {
    return { ...DEFAULTS };
  }
}

let current = load();
const listeners = new Set<() => void>();

export const getStorm = () => current;

export function setStorm(patch: Partial<StormSettings>) {
  current = sanitizeStorm({ ...current, ...patch });
  try {
    localStorage.setItem(KEY, JSON.stringify(current));
  } catch {
    /* Private window: the choice lasts until the page closes. */
  }
  listeners.forEach((l) => l());
}

/** Test hook: read storage again. */
export function reloadStorm() {
  current = load();
  listeners.forEach((l) => l());
}

export function useStorm(): StormSettings {
  return useSyncExternalStore(
    (l) => {
      listeners.add(l);
      return () => {
        listeners.delete(l);
      };
    },
    getStorm,
    getStorm,
  );
}
