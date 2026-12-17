import { useSyncExternalStore } from "react";

/** What the student chose for Thunderstorm sound. Off until they switch it on; kept in this browser only. */
export interface StormSoundSettings {
  on: boolean;
  /** Overall loudness, 0 to 1. */
  volume: number;
  /** Rain, wind and the sea. */
  ambience: number;
  /** Thunder. */
  thunder: number;
}

export const STORM_SOUND_KEY = "learivo.stormSound";
export const DEFAULT_STORM_SOUND: StormSoundSettings = {
  on: false,
  volume: 0.7,
  ambience: 0.7,
  thunder: 0.7,
};

const clamp01 = (n: unknown, d: number) =>
  typeof n === "number" && Number.isFinite(n) ? Math.min(1, Math.max(0, n)) : d;

export function sanitizeStormSound(raw: unknown): StormSoundSettings {
  const o = (raw && typeof raw === "object" ? raw : {}) as Record<string, unknown>;
  return {
    on: o.on === true,
    volume: clamp01(o.volume, DEFAULT_STORM_SOUND.volume),
    ambience: clamp01(o.ambience, DEFAULT_STORM_SOUND.ambience),
    thunder: clamp01(o.thunder, DEFAULT_STORM_SOUND.thunder),
  };
}

function load(): StormSoundSettings {
  try {
    const t = localStorage.getItem(STORM_SOUND_KEY);
    return sanitizeStormSound(t ? JSON.parse(t) : null);
  } catch {
    return { ...DEFAULT_STORM_SOUND };
  }
}

let current = load();
const listeners = new Set<() => void>();
export const getStormSound = () => current;

export function setStormSound(patch: Partial<StormSoundSettings>) {
  current = sanitizeStormSound({ ...current, ...patch });
  try {
    localStorage.setItem(STORM_SOUND_KEY, JSON.stringify(current));
  } catch {
    /* not remembered on this device */
  }
  listeners.forEach((l) => l());
}

/** Test hook. */
export function reloadStormSound() {
  current = load();
  listeners.forEach((l) => l());
}

export function useStormSound(): StormSoundSettings {
  return useSyncExternalStore(
    (l) => {
      listeners.add(l);
      return () => {
        listeners.delete(l);
      };
    },
    getStormSound,
    getStormSound,
  );
}
