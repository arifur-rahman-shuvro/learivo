import { useSyncExternalStore } from "react";

/** What the student chose for Snow sound. Off until they switch it on; kept in this browser only. */
export interface SnowSoundSettings {
  on: boolean;
  /** Overall loudness, 0 to 1. */
  volume: number;
  /** The wind. */
  wind: number;
  /** Falling snow (a very soft hush). */
  snowfall: number;
  /** The fire in the cabin. */
  hearth: number;
  /** A soft chime when a main button is pressed. */
  chimes: boolean;
}

export const SNOW_SOUND_KEY = "learivo.snowSound";
export const DEFAULT_SNOW_SOUND: SnowSoundSettings = {
  on: false,
  volume: 0.7,
  wind: 0.6,
  snowfall: 0.6,
  hearth: 0.5,
  chimes: true,
};

const clamp01 = (n: unknown, d: number) =>
  typeof n === "number" && Number.isFinite(n) ? Math.min(1, Math.max(0, n)) : d;

export function sanitizeSnowSound(raw: unknown): SnowSoundSettings {
  const o = (raw && typeof raw === "object" ? raw : {}) as Record<string, unknown>;
  return {
    on: o.on === true,
    volume: clamp01(o.volume, DEFAULT_SNOW_SOUND.volume),
    wind: clamp01(o.wind, DEFAULT_SNOW_SOUND.wind),
    snowfall: clamp01(o.snowfall, DEFAULT_SNOW_SOUND.snowfall),
    hearth: clamp01(o.hearth, DEFAULT_SNOW_SOUND.hearth),
    chimes: typeof o.chimes === "boolean" ? o.chimes : DEFAULT_SNOW_SOUND.chimes,
  };
}

function load(): SnowSoundSettings {
  try {
    const t = localStorage.getItem(SNOW_SOUND_KEY);
    return sanitizeSnowSound(t ? JSON.parse(t) : null);
  } catch {
    return { ...DEFAULT_SNOW_SOUND };
  }
}

let current = load();
const listeners = new Set<() => void>();
export const getSnowSound = () => current;

export function setSnowSound(patch: Partial<SnowSoundSettings>) {
  current = sanitizeSnowSound({ ...current, ...patch });
  try {
    localStorage.setItem(SNOW_SOUND_KEY, JSON.stringify(current));
  } catch {
    /* not remembered on this device */
  }
  listeners.forEach((l) => l());
}

/** Test hook. */
export function reloadSnowSound() {
  current = load();
  listeners.forEach((l) => l());
}

export function useSnowSound(): SnowSoundSettings {
  return useSyncExternalStore(
    (l) => {
      listeners.add(l);
      return () => {
        listeners.delete(l);
      };
    },
    getSnowSound,
    getSnowSound,
  );
}
