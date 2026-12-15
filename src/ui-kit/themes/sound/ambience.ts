/**
 * The always-on forest sound: wind that follows the same wind as the picture, running water,
 * rustling leaves, crickets after dark, and birds that come and go. Everything is scheduled a
 * little ahead of time by `tick`, so it runs smoothly even when the page is busy.
 */
import type { Mode } from "../types.ts";
import { gustAt, turbulence, windSpeed } from "../scenes/forest/wind.ts";
import {
  clamp,
  mulberry32,
  nextBirdIn,
  pickBird,
  rustleGainFor,
  whistleGainFor,
  windGainFor,
  windHzFor,
  type BirdKind,
} from "./soundLogic.ts";
import { bird, noiseBuffer } from "./voices.ts";

type Ctx = BaseAudioContext;

/** Real recordings, when the project has them (public/themes/forest/sound). Missing ones are made by the synth. */
export interface Samples {
  wind?: AudioBuffer;
  waterLight?: AudioBuffer;
  waterDark?: AudioBuffer;
  birdsLight?: AudioBuffer;
  nightDark?: AudioBuffer;
}

export interface AmbienceOptions {
  mode: Mode;
  /** Wind clock (page seconds) at audio time 0. The engine keeps this fresh so sound follows the picture. */
  windOffset: number;
  /** Local hour 0-23, for the dawn chorus. */
  hour: () => number;
  seed?: number;
  samples?: Samples;
}

interface Group {
  out: GainNode;
  sources: AudioScheduledSourceNode[];
  lfos: GainNode[];
  mode: Mode;
}

const AUTO_STEP = 0.1;
/** Filtered noise is quiet for its peak level; these bring the wind up to sit with the water. */
const WIND_TRIM = 3.6;
const RUSTLE_TRIM = 2.2;

export class Ambience {
  windOffset: number;
  private readonly rand: () => number;
  private readonly sources: AudioScheduledSourceNode[] = [];
  private readonly windGain: GainNode;
  private readonly windBand: BiquadFilterNode | null;
  private readonly whistleGain: GainNode | null;
  private readonly whistleBand: BiquadFilterNode | null;
  private readonly rustleGain: GainNode;
  private readonly natureIn: GainNode;
  private group: Group | null = null;
  private autoTo = 0;
  private nextBubble = 0;
  private nextBird = 0;
  private readonly recent = new Set<BirdKind>();
  private mode: Mode;
  private disposed = false;

  constructor(
    private readonly ctx: Ctx,
    private readonly buses: { nature: AudioNode; wildlife: AudioNode },
    private readonly opts: AmbienceOptions,
  ) {
    this.mode = opts.mode;
    this.windOffset = opts.windOffset;
    this.rand = mulberry32(opts.seed ?? 20261215);
    const now = ctx.currentTime;
    this.autoTo = now;
    this.nextBubble = now + 0.5;
    this.nextBird = now + 2 + this.rand() * 3;

    this.natureIn = ctx.createGain();
    this.natureIn.connect(buses.nature);

    // Wind: filtered pink noise, or a recording when there is one.
    const sample = opts.samples?.wind;
    const buf = sample ?? noiseBuffer(ctx, 6, "pink", 3);
    this.windGain = ctx.createGain();
    this.windGain.gain.value = 0;
    const wind = this.loop(buf);
    if (sample) {
      wind.connect(this.windGain);
      this.windBand = null;
      this.whistleGain = null;
      this.whistleBand = null;
    } else {
      this.windBand = ctx.createBiquadFilter();
      this.windBand.type = "bandpass";
      this.windBand.Q.value = 0.55;
      this.windBand.frequency.value = 400;
      const lp = ctx.createBiquadFilter();
      lp.type = "lowpass";
      lp.frequency.value = 2200;
      wind.connect(this.windBand).connect(lp).connect(this.windGain);
      // A thin whistle that only appears in a real gust.
      this.whistleBand = ctx.createBiquadFilter();
      this.whistleBand.type = "bandpass";
      this.whistleBand.Q.value = 9;
      this.whistleBand.frequency.value = 800;
      this.whistleGain = ctx.createGain();
      this.whistleGain.gain.value = 0;
      this.loop(buf).connect(this.whistleBand).connect(this.whistleGain).connect(this.natureIn);
    }
    this.windGain.connect(this.natureIn);

    // Leaves rustling: bright noise that swells with the gusts.
    const hp = ctx.createBiquadFilter();
    hp.type = "highpass";
    hp.frequency.value = 3000;
    const rb = ctx.createBiquadFilter();
    rb.type = "bandpass";
    rb.frequency.value = 6500;
    rb.Q.value = 0.6;
    this.rustleGain = ctx.createGain();
    this.rustleGain.gain.value = 0;
    this.loop(noiseBuffer(ctx, 5, "white", 17))
      .connect(hp)
      .connect(rb)
      .connect(this.rustleGain)
      .connect(this.natureIn);

    this.buildGroup(this.mode, true);
  }

  /** Looping source starting at a random place, so layers sharing a recording do not line up. */
  private loop(buf: AudioBuffer): AudioBufferSourceNode {
    const s = this.ctx.createBufferSource();
    s.buffer = buf;
    s.loop = true;
    s.start(this.ctx.currentTime, this.rand() * buf.duration);
    this.sources.push(s);
    return s;
  }

  private buildGroup(mode: Mode, instant: boolean) {
    const ctx = this.ctx;
    const t = ctx.currentTime;
    const out = ctx.createGain();
    out.gain.setValueAtTime(instant ? 0.0001 : 0.0001, t);
    out.gain.linearRampToValueAtTime(1, t + (instant ? 2 : 4));
    out.connect(this.natureIn);
    const g: Group = { out, sources: [], lfos: [], mode };
    const add = <T extends AudioScheduledSourceNode>(s: T) => {
      g.sources.push(s);
      return s;
    };
    const samples = this.opts.samples;
    const water = mode === "light" ? samples?.waterLight : samples?.waterDark;

    if (water) {
      const s = add(ctx.createBufferSource());
      s.buffer = water;
      s.loop = true;
      s.start(t, this.rand() * water.duration);
      const lv = ctx.createGain();
      lv.gain.value = 0.9;
      s.connect(lv).connect(out);
    } else if (mode === "light") {
      // A small stream: a soft body of sound and a few bright, bubbling voices.
      this.body(g, add, 700, 0.075, "brown", out);
      for (const [hz, gain, rate] of [
        [520, 0.05, 0.37],
        [1150, 0.045, 0.61],
        [2400, 0.03, 0.93],
      ] as const) {
        this.babble(g, add, hz, gain, rate, out);
      }
    } else {
      // A waterfall: a broad rush, hiss and a low rumble underneath.
      this.body(g, add, 1500, 0.17, "brown", out);
      this.body(g, add, 160, 0.14, "brown", out);
      this.babble(g, add, 2600, 0.05, 0.43, out);
      this.babble(g, add, 900, 0.05, 0.71, out);
    }

    if (mode === "dark") {
      const night = samples?.nightDark;
      if (night) {
        const s = add(ctx.createBufferSource());
        s.buffer = night;
        s.loop = true;
        s.start(t, this.rand() * night.duration);
        const lv = ctx.createGain();
        lv.gain.value = 1;
        s.connect(lv).connect(this.buses.wildlife);
        g.lfos.push(lv);
      } else {
        this.crickets(g, add);
      }
    } else if (samples?.birdsLight) {
      const s = add(ctx.createBufferSource());
      s.buffer = samples.birdsLight;
      s.loop = true;
      s.start(t, this.rand() * samples.birdsLight.duration);
      const lv = ctx.createGain();
      lv.gain.value = 1;
      s.connect(lv).connect(this.buses.wildlife);
      g.lfos.push(lv);
    }
    this.group = g;
  }

  private body(
    g: Group,
    add: <T extends AudioScheduledSourceNode>(s: T) => T,
    lowpassHz: number,
    gain: number,
    color: "brown" | "pink",
    out: AudioNode,
  ) {
    const s = add(this.ctx.createBufferSource());
    s.buffer = noiseBuffer(this.ctx, 5, color, 41 + Math.floor(lowpassHz));
    s.loop = true;
    s.start(this.ctx.currentTime, this.rand() * 4);
    const lp = this.ctx.createBiquadFilter();
    lp.type = "lowpass";
    lp.frequency.value = lowpassHz;
    const lv = this.ctx.createGain();
    lv.gain.value = gain;
    s.connect(lp).connect(lv).connect(out);
    void g;
  }

  /** One voice of the babbling: a band of noise whose loudness and pitch wander slowly. */
  private babble(
    g: Group,
    add: <T extends AudioScheduledSourceNode>(s: T) => T,
    hz: number,
    gain: number,
    rate: number,
    out: AudioNode,
  ) {
    const ctx = this.ctx;
    const s = add(ctx.createBufferSource());
    s.buffer = noiseBuffer(ctx, 4, "pink", 71 + Math.floor(hz));
    s.loop = true;
    s.start(ctx.currentTime, this.rand() * 3);
    const bp = ctx.createBiquadFilter();
    bp.type = "bandpass";
    bp.Q.value = 2.2;
    bp.frequency.value = hz;
    const lv = ctx.createGain();
    lv.gain.value = gain;
    const lfo = add(ctx.createOscillator());
    lfo.frequency.value = rate * (0.85 + this.rand() * 0.3);
    const depth = ctx.createGain();
    depth.gain.value = gain * 0.7;
    lfo.connect(depth).connect(lv.gain);
    const fm = add(ctx.createOscillator());
    fm.frequency.value = rate * 1.7;
    const fdepth = ctx.createGain();
    fdepth.gain.value = hz * 0.35;
    fm.connect(fdepth).connect(bp.frequency);
    lfo.start();
    fm.start();
    s.connect(bp).connect(lv).connect(out);
    g.lfos.push(depth, fdepth);
  }

  /** Three crickets, each chirping in short bursts at its own pace so they drift in and out of step. */
  private crickets(g: Group, add: <T extends AudioScheduledSourceNode>(s: T) => T) {
    const ctx = this.ctx;
    // A sine turned into soft-edged pulses.
    const pulse = (threshold: number) => {
      const w = ctx.createWaveShaper();
      const curve = new Float32Array(256);
      for (let i = 0; i < 256; i++) {
        const x = (i / 255) * 2 - 1;
        curve[i] = clamp((x - threshold) * 3.5);
      }
      w.curve = curve;
      return w;
    };
    const out = ctx.createGain();
    out.gain.value = 0.05;
    const lp = ctx.createBiquadFilter();
    lp.type = "lowpass";
    lp.frequency.value = 6000;
    out.connect(lp).connect(this.buses.wildlife);
    g.lfos.push(out);
    [
      [4180, 15.5, 2.1],
      [4560, 17.2, 1.7],
      [4930, 14.3, 2.6],
    ].forEach(([hz, pulseHz, burstHz], i) => {
      const carrier = add(ctx.createOscillator());
      carrier.frequency.value = hz!;
      const gate1 = ctx.createGain();
      gate1.gain.value = 0;
      const gate2 = ctx.createGain();
      gate2.gain.value = 0;
      const fade = ctx.createGain();
      fade.gain.value = 0.55;
      const p = add(ctx.createOscillator());
      p.frequency.value = pulseHz!;
      const pShape = pulse(0);
      const b = add(ctx.createOscillator());
      b.frequency.value = burstHz!;
      const bShape = pulse(0.25);
      const slow = add(ctx.createOscillator());
      slow.frequency.value = 0.04 + i * 0.013;
      const slowDepth = ctx.createGain();
      slowDepth.gain.value = 0.45;
      p.connect(pShape).connect(gate1.gain);
      b.connect(bShape).connect(gate2.gain);
      slow.connect(slowDepth).connect(fade.gain);
      carrier.connect(gate1).connect(gate2).connect(fade).connect(out);
      carrier.start();
      p.start();
      b.start();
      slow.start();
      g.lfos.push(gate1, gate2, fade, slowDepth);
    });
  }

  setMode(mode: Mode) {
    if (mode === this.mode) return;
    this.mode = mode;
    const old = this.group;
    if (old) {
      const t = this.ctx.currentTime;
      old.out.gain.cancelScheduledValues(t);
      old.out.gain.setValueAtTime(old.out.gain.value, t);
      old.out.gain.linearRampToValueAtTime(0.0001, t + 3);
      old.sources.forEach((s) => s.stop(t + 3.2));
      old.sources[old.sources.length - 1]!.onended = () => {
        old.out.disconnect();
        old.lfos.forEach((n) => n.disconnect());
      };
    }
    this.buildGroup(mode, false);
  }

  /** A bird heard right now (used when one flies across the picture). */
  chirp(pan: number, at = this.ctx.currentTime + 0.02) {
    if (this.mode !== "light" || this.opts.samples?.birdsLight) return;
    const kind = pickBird(this.mode, this.rand(), this.recent);
    bird(this.ctx, this.buses.wildlife, at, kind === "coo" || kind === "koel" ? "tweet" : kind, {
      pan,
      distance: 0.15 + this.rand() * 0.2,
      gain: 0.9,
      rand: this.rand,
    });
  }

  /** Schedules everything up to audio time `until`. Call often, a second or two ahead. */
  tick(until: number) {
    if (this.disposed) return;
    const ctx = this.ctx;
    const mode = this.mode;

    for (let t = this.autoTo; t < until; t += AUTO_STEP) {
      const tw = t + this.windOffset;
      const speed = windSpeed(tw);
      const gust = gustAt(tw);
      const turb = turbulence(tw, 3);
      const tc = 0.12;
      this.windGain.gain.setTargetAtTime(windGainFor(speed) * WIND_TRIM, t, tc);
      this.windBand?.frequency.setTargetAtTime(windHzFor(speed) * (1 + 0.08 * turb), t, tc);
      this.whistleGain?.gain.setTargetAtTime(whistleGainFor(gust) * WIND_TRIM, t, tc);
      this.whistleBand?.frequency.setTargetAtTime(700 + 420 * gust + 110 * turb, t, tc);
      this.rustleGain.gain.setTargetAtTime(rustleGainFor(speed, turb) * RUSTLE_TRIM, t, 0.08);
      this.autoTo = t + AUTO_STEP;
    }

    // Bubbles in the water.
    const sampled = mode === "light" ? this.opts.samples?.waterLight : this.opts.samples?.waterDark;
    if (!sampled) {
      while (this.nextBubble < until) {
        const t = Math.max(this.nextBubble, ctx.currentTime);
        const f = (mode === "light" ? 750 : 320) + this.rand() * (mode === "light" ? 1100 : 380);
        const osc = ctx.createOscillator();
        osc.frequency.setValueAtTime(f, t);
        osc.frequency.exponentialRampToValueAtTime(f * 1.7, t + 0.07);
        const g = ctx.createGain();
        const peak = (mode === "light" ? 0.028 : 0.02) * (0.4 + this.rand());
        g.gain.setValueAtTime(0.0001, t);
        g.gain.linearRampToValueAtTime(peak, t + 0.008);
        g.gain.exponentialRampToValueAtTime(0.0001, t + 0.09);
        osc.connect(g).connect(this.natureIn);
        osc.start(t);
        osc.stop(t + 0.1);
        osc.onended = () => {
          osc.disconnect();
          g.disconnect();
        };
        this.nextBubble +=
          (mode === "light" ? 0.08 : 0.25) + this.rand() * (mode === "light" ? 0.3 : 0.6);
      }
    } else this.nextBubble = until;

    // Birds by day, an owl at night.
    if (this.opts.samples?.birdsLight && mode === "light") {
      this.nextBird = until + 60;
    }
    while (this.nextBird < until) {
      const t = Math.max(this.nextBird, ctx.currentTime);
      const kind = pickBird(mode, this.rand(), this.recent);
      this.recent.clear();
      this.recent.add(kind);
      const far = kind === "owl" ? 0.55 : kind === "koel" ? 0.45 : this.rand() * 0.7;
      bird(ctx, this.buses.wildlife, t, kind, {
        pan: (this.rand() * 2 - 1) * 0.85,
        distance: far,
        gain: kind === "owl" ? 0.42 : 0.9,
        rand: this.rand,
      });
      this.nextBird = t + nextBirdIn(mode, this.opts.hour(), this.rand());
    }
  }

  dispose(at = this.ctx.currentTime) {
    this.disposed = true;
    const stopAt = at + 0.1;
    const all = [...this.sources, ...(this.group?.sources ?? [])];
    for (const s of all) {
      try {
        s.stop(stopAt);
      } catch {
        /* already stopped */
      }
    }
    const last = all[all.length - 1];
    if (last) {
      last.onended = () => {
        this.natureIn.disconnect();
        this.group?.out.disconnect();
      };
    }
  }
}
