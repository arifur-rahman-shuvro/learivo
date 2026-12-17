import { useSyncExternalStore } from "react";

/** What the student can switch in the Midnight sky (Animation itself is the shared Background motion setting). */
export interface MidnightSettings {
  aurora: boolean;
  shooting: boolean;
}

const KEY = "learivo.midnight";
const DEFAULTS: MidnightSettings = { aurora: true, shooting: true };

export function sanitizeMidnight(raw: unknown): MidnightSettings {
  const o = (raw && typeof raw === "object" ? raw : {}) as Partial<MidnightSettings>;
  return {
    aurora: typeof o.aurora === "boolean" ? o.aurora : DEFAULTS.aurora,
    shooting: typeof o.shooting === "boolean" ? o.shooting : DEFAULTS.shooting,
  };
}

function load(): MidnightSettings {
  try {
    const raw = localStorage.getItem(KEY);
    return sanitizeMidnight(raw ? JSON.parse(raw) : null);
  } catch {
    return DEFAULTS;
  }
}

let current = load();
const listeners = new Set<() => void>();

export const getMidnight = () => current;

export function setMidnight(patch: Partial<MidnightSettings>) {
  current = sanitizeMidnight({ ...current, ...patch });
  try {
    localStorage.setItem(KEY, JSON.stringify(current));
  } catch {
    /* Private window: the choice lasts until the page closes. */
  }
  listeners.forEach((l) => l());
}

/** Test hook: read storage again. */
export function reloadMidnight() {
  current = load();
  listeners.forEach((l) => l());
}

export function useMidnight(): MidnightSettings {
  return useSyncExternalStore(
    (l) => {
      listeners.add(l);
      return () => {
        listeners.delete(l);
      };
    },
    getMidnight,
    getMidnight,
  );
}
