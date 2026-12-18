/**
 * Quality tiers for the Thunderstorm canvas. A phone that cannot keep up steps down by itself (and never
 * back up, so it does not flip-flop); a phone that is known to be weak or on Save-Data starts lower.
 * Pure rules, so they can be tested without a browser.
 */
export type Tier = 0 | 1 | 2;

export interface TierSpec {
  /** Multiplier on the canvas resolution. */
  dpr: number;
  /** Frame-rate ceiling (0: use the Calm / Full default). */
  fps: number;
  /** Multiplier on the number of rain drops and on drops running down the glass. */
  rain: number;
  glass: number;
  /** Blown leaves (Full only). */
  leaves: boolean;
  /** Horizontal strips the sea is cut into. */
  strips: number;
}

export const TIERS: readonly TierSpec[] = [
  { dpr: 1, fps: 0, rain: 1, glass: 1, leaves: true, strips: 22 },
  { dpr: 0.8, fps: 30, rain: 0.65, glass: 0.5, leaves: false, strips: 14 },
  { dpr: 0.6, fps: 24, rain: 0.4, glass: 0, leaves: false, strips: 8 },
];

export interface Hardware {
  saveData?: boolean;
  /** navigator.deviceMemory in GB. */
  memory?: number;
  cores?: number;
}

/** Where to start: weak hardware begins one step down, very weak (or Save-Data) two. */
export function startTier(h: Hardware): Tier {
  if (h.saveData) return 2;
  const weak = (h.memory !== undefined && h.memory <= 2) || (h.cores !== undefined && h.cores <= 2);
  if (h.memory !== undefined && h.memory <= 1) return 2;
  return weak ? 1 : 0;
}

export function readHardware(): Hardware {
  const n = (typeof navigator === "undefined" ? {} : navigator) as Navigator & {
    deviceMemory?: number;
    connection?: { saveData?: boolean };
  };
  return {
    saveData: n.connection?.saveData === true,
    memory: n.deviceMemory,
    cores: n.hardwareConcurrency,
  };
}

/**
 * Counts drawn frames in 2-second windows. When two windows in a row are under 75% of the target
 * frame rate, it says "step down". The first seconds after a start or a resize are ignored.
 */
export function createGovernor(targetFps: () => number, warmUpMs = 3000) {
  let started = -1;
  let winStart = -1;
  let frames = 0;
  let bad = 0;
  return {
    /** Call once per drawn frame with the time in ms. True: drop one tier now. */
    frame(now: number): boolean {
      if (started < 0) started = now;
      if (now - started < warmUpMs) return false;
      if (winStart < 0) {
        winStart = now;
        frames = 0;
      }
      frames++;
      if (now - winStart < 2000) return false;
      const fps = (frames * 1000) / (now - winStart);
      winStart = now;
      frames = 0;
      bad = fps < targetFps() * 0.75 ? bad + 1 : 0;
      if (bad >= 2) {
        bad = 0;
        return true;
      }
      return false;
    },
    /** Forget the current window (after a resize or a tier change). */
    reset(now: number) {
      started = now;
      winStart = -1;
      bad = 0;
    },
  };
}
