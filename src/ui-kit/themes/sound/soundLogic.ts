/**
 * The decisions behind the Forest sound, as plain functions of numbers so they can be tested
 * without an audio device. The Web Audio code (voices.ts, ambience.ts, soundEngine.ts) only
 * turns these numbers into sound.
 */
import type { Mode } from "../types.ts";
import type { SoundSettings } from "./soundSettings.ts";

export const clamp = (x: number, lo = 0, hi = 1) => Math.min(hi, Math.max(lo, x));

/** A small seeded random generator, so noise and test renders are repeatable. */
export function mulberry32(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

export type NoiseColor = "white" | "pink" | "brown";

/**
 * Fills `out` with noise that can loop without a click: it is generated a little longer, and the
 * start is blended with the extra tail so the end runs straight into the beginning.
 */
export function fillNoise(out: Float32Array, color: NoiseColor, seed: number): void {
  const n = out.length;
  const xf = Math.min(Math.floor(n / 8), 4096);
  const total = n + xf;
  const raw = new Float32Array(total);
  const r = mulberry32(seed);
  let b0 = 0,
    b1 = 0,
    b2 = 0,
    b3 = 0,
    b4 = 0,
    b5 = 0,
    b6 = 0,
    brown = 0;
  for (let i = 0; i < total; i++) {
    const w = r() * 2 - 1;
    if (color === "white") raw[i] = w;
    else if (color === "pink") {
      // Paul Kellet's economy pink filter.
      b0 = 0.99886 * b0 + w * 0.0555179;
      b1 = 0.99332 * b1 + w * 0.0750759;
      b2 = 0.969 * b2 + w * 0.153852;
      b3 = 0.8665 * b3 + w * 0.3104856;
      b4 = 0.55 * b4 + w * 0.5329522;
      b5 = -0.7616 * b5 - w * 0.016898;
      raw[i] = (b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362) * 0.11;
      b6 = w * 0.115926;
    } else {
      brown = (brown + 0.02 * w) / 1.02;
      raw[i] = brown * 3.5;
    }
  }
  for (let i = 0; i < n; i++) out[i] = raw[i]!;
  for (let i = 0; i < xf; i++) {
    const f = i / xf; // equal-power blend of the start with the extra tail
    out[i] = raw[i]! * Math.sin((f * Math.PI) / 2) + raw[n + i]! * Math.cos((f * Math.PI) / 2);
  }
  let peak = 0;
  for (let i = 0; i < n; i++) peak = Math.max(peak, Math.abs(out[i]!));
  const k = peak > 0 ? 0.9 / peak : 1;
  for (let i = 0; i < n; i++) out[i] = out[i]! * k;
}

/** Slider position to loudness. Squared, because ears hear loudness on a curve. */
export const loudness = (slider: number) => clamp(slider) ** 2;

/** Lifts each group so a middle slider is clearly audible on a phone speaker, which is quiet and has no deep bass. */
export const NATURE_TRIM = 3.4;
/** The same for birds and crickets (quiet noises in themselves) and for the interface sounds. */
export const WILDLIFE_TRIM = 3.6;
export const EFFECTS_TRIM = 2.8;

export interface BusGains {
  nature: number;
  wildlife: number;
  effects: number;
  master: number;
}

/**
 * Loudness of each group. On reading and question pages (quiet) the ambience drops so it never
 * competes with concentration; the sounds of the buttons stay as they are.
 */
export function busGains(s: SoundSettings, quiet: boolean): BusGains {
  return {
    master: loudness(s.master),
    nature: loudness(s.nature) * NATURE_TRIM * (quiet ? 0.55 : 1),
    wildlife: loudness(s.wildlife) * WILDLIFE_TRIM * (quiet ? 0.35 : 1),
    effects: loudness(s.effects) * EFFECTS_TRIM,
  };
}

/** Wind strength (about 0.15 to 1.9) as 0 to 1. */
export const windAmount = (speed: number) => clamp((speed - 0.15) / 1.75);

/** How loud the wind bed is, 0 to about 0.22. Rises faster than the speed, like a real gust. */
export const windGainFor = (speed: number) => 0.045 + 0.175 * windAmount(speed) ** 1.3;

/** Centre pitch of the wind: it moves up as it gets stronger. */
export const windHzFor = (speed: number) => 420 + 800 * windAmount(speed);

/** The thin whistle only appears in a real gust. */
export const whistleGainFor = (gust: number) => 0.05 * clamp(gust) ** 1.5;

/** Leaves rustle once the wind passes a gentle breeze. `turb` is the small quick variation, -1 to 1. */
export const rustleGainFor = (speed: number, turb: number) =>
  0.012 + 0.085 * clamp((speed - 0.65) / 1.3) * (0.65 + 0.35 * turb);

export type BirdKind = "tweet" | "warble" | "whistle" | "coo" | "koel" | "owl";

/**
 * Which call comes next. By day: small birds mostly, a dove now and then and, rarely, a koel.
 * At night: only the owl. `roll` is a random number from 0 to 1.
 */
export function pickBird(mode: Mode, roll: number, recent: ReadonlySet<BirdKind>): BirdKind {
  if (mode === "dark") return "owl";
  const table: [BirdKind, number][] = [
    ["tweet", 0.34],
    ["warble", 0.26],
    ["whistle", 0.16],
    ["coo", 0.15],
    ["koel", 0.09],
  ];
  let acc = 0;
  let pick: BirdKind = "tweet";
  for (const [k, w] of table) {
    acc += w;
    if (roll < acc) {
      pick = k;
      break;
    }
  }
  // Long calls are not repeated one after the other.
  if ((pick === "coo" || pick === "koel") && recent.has(pick)) pick = "tweet";
  return pick;
}

/** Seconds until the next bird call. Busier in the early morning, quieter around dusk. */
export function nextBirdIn(mode: Mode, hour: number, roll: number): number {
  if (mode === "dark") return 38 + roll * 50;
  const busy = hour >= 5 && hour < 10 ? 0.6 : hour >= 17 ? 1.5 : 1;
  return (3.5 + roll * 7) * busy;
}

/** Which sound a tap on this element makes, or null when it should stay quiet. */
export type UiKind = "press" | "tap" | "tickOn" | "tickOff";

export interface ElementInfo {
  tag: string;
  role: string | null;
  disabled: boolean;
  primary: boolean;
  checked: string | null;
  isSlider: boolean;
}

export function uiKindFor(el: ElementInfo): UiKind | null {
  if (el.disabled || el.isSlider) return null;
  if (el.role === "switch" || el.role === "radio" || el.role === "checkbox") {
    // Read before the click changes it: the sound says what it is about to become.
    if (el.role === "switch" || el.role === "checkbox")
      return el.checked === "true" ? "tickOff" : "tickOn";
    return "tickOn";
  }
  if (el.primary) return "press";
  return "tap";
}

/** Where a bird flying across is heard: -1 left to 1 right, `progress` 0 at entry to 1 at exit. */
export const birdPan = (dir: 1 | -1, progress: number) =>
  clamp(dir * (-0.85 + 1.7 * clamp(progress)), -1, 1);

/** Converts the shared wind clock (page seconds) to audio time, so sound and picture agree. */
export const windClockAt = (audioTime: number, windNow: number, audioNow: number) =>
  windNow + (audioTime - audioNow);
