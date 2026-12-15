/**
 * Single sounds built from Web Audio parts (oscillators, filtered noise). Nothing is downloaded:
 * every sound is made on the device, so it works offline and adds almost nothing to the app size.
 * Each function schedules one sound at audio time `t` and cleans itself up when it ends.
 *
 * They take any BaseAudioContext, so the same code runs live and in an offline render for checks.
 */
import { fillNoise, mulberry32, type BirdKind, type NoiseColor } from "./soundLogic.ts";

type Ctx = BaseAudioContext;
type Rand = () => number;

export function noiseBuffer(ctx: Ctx, seconds: number, color: NoiseColor, seed: number) {
  const n = Math.floor(ctx.sampleRate * seconds);
  const buf = ctx.createBuffer(2, n, ctx.sampleRate);
  // Two different noises, so the left and right ears hear a little different air.
  fillNoise(buf.getChannelData(0), color, seed);
  fillNoise(buf.getChannelData(1), color, seed + 977);
  return buf;
}

/** A forest-sized room: a couple of seconds of fading noise, used to make sounds feel outdoors. */
export function reverbImpulse(ctx: Ctx, seconds = 1.8, seed = 7) {
  const n = Math.floor(ctx.sampleRate * seconds);
  const buf = ctx.createBuffer(2, n, ctx.sampleRate);
  for (let c = 0; c < 2; c++) {
    const d = buf.getChannelData(c);
    const r = mulberry32(seed + c * 31);
    for (let i = 0; i < n; i++) {
      const x = i / n;
      // Fast fade, softened at the very start so it does not click.
      d[i] = (r() * 2 - 1) * Math.exp(-5.2 * x) * Math.min(1, i / (ctx.sampleRate * 0.012));
    }
  }
  return buf;
}

/** A pan node where the browser has one; otherwise the sound simply stays in the middle. */
function panner(ctx: Ctx, pan: number): AudioNode {
  if (typeof ctx.createStereoPanner === "function") {
    const p = ctx.createStereoPanner();
    p.pan.value = Math.max(-1, Math.min(1, pan));
    return p;
  }
  return ctx.createGain();
}

interface NoteOpts {
  f0: number;
  f1: number;
  dur: number;
  gain: number;
  /** Vibrato: speed in Hz and depth in Hz. */
  vib?: [number, number];
  /** Seconds the note takes to reach full volume. */
  attack?: number;
  /** Set on the octave-up copy so it does not add another one. */
  noHarm?: boolean;
}

/** One pitched note whose pitch glides from f0 to f1 and whose volume rises quickly and dies away. */
function note(ctx: Ctx, out: AudioNode, t: number, o: NoteOpts) {
  const osc = ctx.createOscillator();
  osc.type = "sine";
  osc.frequency.setValueAtTime(o.f0, t);
  osc.frequency.exponentialRampToValueAtTime(Math.max(20, o.f1), t + o.dur * 0.92);
  const g = ctx.createGain();
  const a = o.attack ?? 0.008;
  g.gain.setValueAtTime(0.0001, t);
  g.gain.linearRampToValueAtTime(o.gain, t + a);
  g.gain.exponentialRampToValueAtTime(0.0001, t + o.dur);
  osc.connect(g).connect(out);
  const extra: AudioNode[] = [osc, g];
  if (o.vib) {
    const lfo = ctx.createOscillator();
    lfo.frequency.value = o.vib[0];
    const depth = ctx.createGain();
    depth.gain.value = o.vib[1];
    lfo.connect(depth).connect(osc.frequency);
    lfo.start(t);
    lfo.stop(t + o.dur + 0.05);
    extra.push(lfo, depth);
  }
  osc.start(t);
  osc.stop(t + o.dur + 0.05);
  osc.onended = () => extra.forEach((n) => n.disconnect());
  // Low notes get a second tone an octave up: a phone speaker cannot play the deep one on its own.
  if (o.f0 < 900 && !o.noHarm) {
    note(ctx, out, t, { ...o, f0: o.f0 * 2, f1: o.f1 * 2, gain: o.gain * 0.7, noHarm: true });
  }
}

export interface BirdOpts {
  pan: number;
  /** 0 close and bright, 1 far away and dull. */
  distance: number;
  gain: number;
  rand: Rand;
}

/** How long the call lasts, for the caller to know when the voice may be released. */
export function bird(ctx: Ctx, dest: AudioNode, t: number, kind: BirdKind, o: BirdOpts): number {
  const { rand } = o;
  const lp = ctx.createBiquadFilter();
  lp.type = "lowpass";
  lp.frequency.value = 9000 - 6200 * o.distance;
  const p = panner(ctx, o.pan);
  const level = ctx.createGain();
  level.gain.value = o.gain * (1 - 0.55 * o.distance);
  lp.connect(p).connect(level).connect(dest);
  let at = t;

  if (kind === "tweet") {
    const count = 2 + Math.floor(rand() * 3);
    const base = 3000 + rand() * 1400;
    for (let i = 0; i < count; i++) {
      const up = rand() < 0.6;
      const dur = 0.05 + rand() * 0.05;
      const f0 = base * (0.9 + rand() * 0.25);
      note(ctx, lp, at, { f0, f1: up ? f0 * 1.35 : f0 * 0.72, dur, gain: 0.5 });
      at += dur + 0.04 + rand() * 0.06;
    }
  } else if (kind === "warble") {
    const count = 8 + Math.floor(rand() * 7);
    let f = 2600 + rand() * 1500;
    for (let i = 0; i < count; i++) {
      f = Math.min(5400, Math.max(2200, f * (0.82 + rand() * 0.38)));
      if (rand() < 0.22) {
        // a quick trill
        for (let k = 0; k < 4; k++) {
          note(ctx, lp, at, { f0: f, f1: f * 1.08, dur: 0.03, gain: 0.4 });
          at += 0.032;
        }
      } else {
        const dur = 0.04 + rand() * 0.07;
        note(ctx, lp, at, { f0: f, f1: f * (0.85 + rand() * 0.4), dur, gain: 0.45 });
        at += dur + 0.012 + rand() * 0.04;
      }
    }
  } else if (kind === "whistle") {
    const count = 2 + Math.floor(rand() * 2);
    let f = 1900 + rand() * 700;
    for (let i = 0; i < count; i++) {
      const dur = 0.22 + rand() * 0.2;
      note(ctx, lp, at, {
        f0: f,
        f1: f * (rand() < 0.5 ? 1.22 : 0.84),
        dur,
        gain: 0.5,
        attack: 0.03,
        vib: [5 + rand() * 2, 14],
      });
      at += dur + 0.12 + rand() * 0.1;
      f *= 0.9 + rand() * 0.3;
    }
  } else if (kind === "coo") {
    // A dove: "hoo, hoo-hoo, hoo", soft and low.
    lp.frequency.value = 1100;
    const f = 430 + rand() * 90;
    const seq: [number, number][] = [
      [0.28, 1],
      [0.2, 0.9],
      [0.2, 0.9],
      [0.42, 0.75],
    ];
    for (const [dur, k] of seq) {
      note(ctx, lp, at, { f0: f * 1.06, f1: f * 0.94, dur, gain: 0.9 * k, attack: 0.07 });
      at += dur + 0.1;
    }
  } else if (kind === "koel") {
    // The koel (kokil): "ku-oo, ku-oo, ku-oo", each call a little higher and faster.
    lp.frequency.value = 3200;
    let f = 620 + rand() * 60;
    const calls = 4 + Math.floor(rand() * 3);
    let gap = 0.5;
    for (let i = 0; i < calls; i++) {
      note(ctx, lp, at, { f0: f, f1: f * 1.12, dur: 0.1, gain: 0.55, attack: 0.02 });
      note(ctx, lp, at + 0.11, {
        f0: f * 1.15,
        f1: f * 1.42,
        dur: 0.3,
        gain: 0.7,
        attack: 0.04,
        vib: [6, 10],
      });
      at += 0.41 + gap * 0.3;
      f *= 1.065;
      gap *= 0.85;
    }
  } else {
    // An owl: a low, round "hoo, hoo-hoo-hooo".
    lp.frequency.value = 800;
    const f = 340 + rand() * 40;
    const seq: [number, number][] = [
      [0.34, 1],
      [0.5, 0.0],
      [0.22, 0.85],
      [0.22, 0.85],
      [0.7, 0.9],
    ];
    for (const [dur, k] of seq) {
      if (k > 0)
        note(ctx, lp, at, { f0: f * 1.04, f1: f * 0.88, dur, gain: 0.85 * k, attack: 0.06 });
      at += dur + (k > 0 ? 0.09 : 0);
    }
  }

  const total = at - t + 0.2;
  releaseLater(ctx, [lp, p, level], t + total + 0.3);
  return total;
}

/** Disconnect a voice's shared parts once its last note is over. */
function releaseLater(ctx: Ctx, nodes: AudioNode[], at: number) {
  const src = ctx.createConstantSource();
  src.start();
  src.stop(at);
  src.onended = () => {
    nodes.forEach((n) => n.disconnect());
    src.disconnect();
  };
}

export type UiSound = "press" | "tap" | "tickOn" | "tickOff" | "chime";

/** The small sounds of the interface: soft, short and woody, never a beep. */
export function uiSound(
  ctx: Ctx,
  dest: AudioNode,
  t: number,
  kind: UiSound,
  rand: Rand = Math.random,
) {
  if (kind === "press") {
    // A leaf brushing past, then a soft low pop.
    const src = ctx.createBufferSource();
    src.buffer = noiseBuffer(ctx, 0.3, "white", 11);
    const bp = ctx.createBiquadFilter();
    bp.type = "bandpass";
    bp.Q.value = 1.3;
    bp.frequency.setValueAtTime(1800, t);
    bp.frequency.exponentialRampToValueAtTime(5200, t + 0.14);
    const g = ctx.createGain();
    g.gain.setValueAtTime(0.0001, t);
    g.gain.linearRampToValueAtTime(0.36, t + 0.03);
    g.gain.exponentialRampToValueAtTime(0.0001, t + 0.16);
    src.connect(bp).connect(g).connect(dest);
    src.start(t);
    src.stop(t + 0.2);
    src.onended = () => [src, bp, g].forEach((n) => n.disconnect());
    note(ctx, dest, t, { f0: 250, f1: 150, dur: 0.09, gain: 0.35, attack: 0.004 });
  } else if (kind === "tap") {
    note(ctx, dest, t, { f0: 820, f1: 520, dur: 0.035, gain: 0.3, attack: 0.002 });
    const src = ctx.createBufferSource();
    src.buffer = noiseBuffer(ctx, 0.05, "white", 5);
    const bp = ctx.createBiquadFilter();
    bp.type = "bandpass";
    bp.frequency.value = 3000;
    const g = ctx.createGain();
    g.gain.setValueAtTime(0.18, t);
    g.gain.exponentialRampToValueAtTime(0.0001, t + 0.012);
    src.connect(bp).connect(g).connect(dest);
    src.start(t);
    src.stop(t + 0.05);
    src.onended = () => [src, bp, g].forEach((n) => n.disconnect());
  } else if (kind === "tickOn" || kind === "tickOff") {
    // A pebble dropped on wood: higher for "on", lower for "off".
    const f = kind === "tickOn" ? 640 : 430;
    note(ctx, dest, t, { f0: f, f1: f * 0.72, dur: 0.06, gain: 0.35, attack: 0.002 });
    note(ctx, dest, t + 0.045, { f0: f * 1.5, f1: f * 1.2, dur: 0.05, gain: 0.12, attack: 0.002 });
  } else {
    // A few wind-chime notes from one gentle scale, so any mix sounds pleasant.
    const scale = [1174.7, 1318.5, 1480, 1760, 1975.5];
    let i = Math.floor(rand() * 3);
    for (let k = 0; k < 3; k++) {
      const f = scale[Math.min(scale.length - 1, i)]!;
      note(ctx, dest, t + k * 0.11, { f0: f, f1: f * 0.995, dur: 1.2, gain: 0.2, attack: 0.004 });
      i += 1 + Math.floor(rand() * 2);
    }
  }
}
