import { useSyncExternalStore } from "react";

/**
 * What the student chose for Forest sound. Off until they switch it on. Kept in this browser only
 * (like the theme itself), so it is the same on every screen and survives a reload.
 */
export interface SoundSettings {
  /** The one switch. Nothing makes a sound while this is off. */
  on: boolean;
  /** Overall loudness, 0 to 1. */
  master: number;
  /** Wind, water and rustling leaves. */
  nature: number;
  /** Birds, crickets and the owl. */
  wildlife: number;
  /** Button presses, toggles and the chime on a message. */
  effects: number;
}

export const SOUND_KEY = "learivo.sound";

export const DEFAULT_SOUND: SoundSettings = {
  on: false,
  master: 0.7,
  nature: 0.7,
  wildlife: 0.6,
  effects: 0.6,
};

const clamp01 = (n: unknown, fallback: number) =>
  typeof n === "number" && Number.isFinite(n) ? Math.min(1, Math.max(0, n)) : fallback;

/** Turns whatever was saved (possibly damaged or from an older version) into valid settings. */
export function sanitizeSound(raw: unknown): SoundSettings {
  const o = (raw && typeof raw === "object" ? raw : {}) as Record<string, unknown>;
  return {
    on: o.on === true,
    master: clamp01(o.master, DEFAULT_SOUND.master),
    nature: clamp01(o.nature, DEFAULT_SOUND.nature),
    wildlife: clamp01(o.wildlife, DEFAULT_SOUND.wildlife),
    effects: clamp01(o.effects, DEFAULT_SOUND.effects),
  };
}

function load(): SoundSettings {
  try {
    const text = localStorage.getItem(SOUND_KEY);
    return sanitizeSound(text ? JSON.parse(text) : null);
  } catch {
    return { ...DEFAULT_SOUND };
  }
}

let current: SoundSettings = load();
const listeners = new Set<() => void>();

export function getSound(): SoundSettings {
  return current;
}

export function setSound(patch: Partial<SoundSettings>): void {
  current = sanitizeSound({ ...current, ...patch });
  try {
    localStorage.setItem(SOUND_KEY, JSON.stringify(current));
  } catch {
    /* storage unavailable: the choice is simply not remembered on this device */
  }
  listeners.forEach((l) => l());
}

/** Test helper: read the saved value again (after a test changes storage). */
export function reloadSound(): void {
  current = load();
  listeners.forEach((l) => l());
}

function subscribe(l: () => void) {
  listeners.add(l);
  return () => {
    listeners.delete(l);
  };
}

export function useSoundSettings(): SoundSettings {
  return useSyncExternalStore(subscribe, getSound, getSound);
}
