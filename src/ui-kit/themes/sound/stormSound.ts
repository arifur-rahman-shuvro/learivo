/**
 * The Thunderstorm's sound, made on the device with Web Audio (no recordings): rain, wind that follows the
 * scene's wind, a swelling sea, and thunder that arrives a few seconds after each flash, lower and softer
 * when the lightning was far away. Starts only after a tap (browsers require it) and pauses when the page
 * is hidden.
 */
import { windSpeed, windTime } from "../scenes/forest/wind.ts";
import { stormBus, type StrikeEvent } from "../scenes/storm/stormBus.ts";
import { thunderDelay, thunderPower } from "../scenes/storm/storm.ts";
import type { StormSoundSettings } from "./stormSoundSettings.ts";

type AudioCtor = typeof AudioContext;
const ctor = (): AudioCtor | null => {
  const w = window as unknown as { AudioContext?: AudioCtor; webkitAudioContext?: AudioCtor };
  return w.AudioContext ?? w.webkitAudioContext ?? null;
};

/** Loudness of the three buses from the settings; the gain of the whole storm is quieter on reading pages. */
export function stormGains(s: StormSoundSettings, quiet: boolean) {
  const q = quiet ? 0.5 : 1;
  return { master: s.volume, ambience: s.ambience * q * 0.5, thunder: s.thunder * q * 0.9 };
}

interface Run {
  ctx: AudioContext;
  master: GainNode;
  ambience: GainNode;
  thunder: GainNode;
  wind: GainNode;
  sea: GainNode;
  timers: number[];
  off: () => void;
}

function noise(ctx: AudioContext, brown: boolean): AudioBufferSourceNode {
  const len = ctx.sampleRate * 4;
  const buf = ctx.createBuffer(1, len, ctx.sampleRate);
  const d = buf.getChannelData(0);
  let last = 0;
  for (let i = 0; i < len; i++) {
    const w = Math.random() * 2 - 1;
    if (brown) {
      last = (last + 0.02 * w) / 1.02;
      d[i] = last * 3.5;
    } else d[i] = w;
  }
  const src = ctx.createBufferSource();
  src.buffer = buf;
  src.loop = true;
  return src;
}

class StormSoundEngine {
  private run: Run | null = null;
  private quiet = false;
  private settings!: StormSoundSettings;
  private vibrate = false;

  get running() {
    return this.run !== null;
  }

  start(settings: StormSoundSettings, quiet: boolean, vibrate: boolean): void {
    if (this.run) return;
    const C = ctor();
    if (!C) return;
    this.settings = settings;
    this.quiet = quiet;
    this.vibrate = vibrate;
    const ctx = new C();
    const master = ctx.createGain();
    const ambience = ctx.createGain();
    const thunder = ctx.createGain();
    ambience.connect(master);
    thunder.connect(master);
    master.connect(ctx.destination);

    // Rain: hiss plus a brighter patter.
    const hiss = noise(ctx, false);
    const hp = ctx.createBiquadFilter();
    hp.type = "highpass";
    hp.frequency.value = 1200;
    const lp = ctx.createBiquadFilter();
    lp.type = "lowpass";
    lp.frequency.value = 7500;
    const rainGain = ctx.createGain();
    rainGain.gain.value = 0.5;
    hiss.connect(hp).connect(lp).connect(rainGain).connect(ambience);
    const patter = noise(ctx, false);
    const bp = ctx.createBiquadFilter();
    bp.type = "bandpass";
    bp.frequency.value = 3200;
    bp.Q.value = 0.8;
    const patterGain = ctx.createGain();
    patterGain.gain.value = 0.25;
    patter.connect(bp).connect(patterGain).connect(ambience);
    // Wind and sea: low rumbles whose loudness moves.
    const windSrc = noise(ctx, true);
    const windLp = ctx.createBiquadFilter();
    windLp.type = "lowpass";
    windLp.frequency.value = 650;
    const wind = ctx.createGain();
    wind.gain.value = 0.2;
    windSrc.connect(windLp).connect(wind).connect(ambience);
    const seaSrc = noise(ctx, true);
    const seaLp = ctx.createBiquadFilter();
    seaLp.type = "lowpass";
    seaLp.frequency.value = 260;
    const sea = ctx.createGain();
    sea.gain.value = 0.3;
    seaSrc.connect(seaLp).connect(sea).connect(ambience);
    [hiss, patter, windSrc, seaSrc].forEach((n) => n.start());

    const run: Run = {
      ctx,
      master,
      ambience,
      thunder,
      wind,
      sea,
      timers: [],
      off: () => undefined,
    };
    this.run = run;
    this.apply();

    // The wind and the sea follow the scene.
    run.timers.push(
      window.setInterval(() => {
        const t = windTime();
        const v = windSpeed(t);
        wind.gain.setTargetAtTime(0.1 + v * 0.25, ctx.currentTime, 0.4);
        windLp.frequency.setTargetAtTime(350 + v * 450, ctx.currentTime, 0.4);
        sea.gain.setTargetAtTime(
          0.22 + 0.16 * Math.sin(t * 0.55) * Math.sin(t * 0.21 + 1),
          ctx.currentTime,
          0.6,
        );
      }, 250),
    );
    // A far rumble now and then when the scene is not showing lightning itself.
    const rumble = () => {
      if (!stormBus.live)
        this.thunder({ distance: 0.75 + Math.random() * 0.25, power: 0.5 }, false);
      run.timers.push(window.setTimeout(rumble, 25000 + Math.random() * 45000));
    };
    run.timers.push(window.setTimeout(rumble, 12000 + Math.random() * 15000));

    const offStrike = stormBus.on((e) => this.thunder(e, true));
    const vis = () => (document.hidden ? void ctx.suspend() : void ctx.resume());
    const wake = () => void ctx.resume();
    document.addEventListener("visibilitychange", vis);
    window.addEventListener("pointerdown", wake);
    run.off = () => {
      offStrike();
      document.removeEventListener("visibilitychange", vis);
      window.removeEventListener("pointerdown", wake);
    };
    if (ctx.state === "suspended") void ctx.resume().catch(() => undefined);
  }

  private apply() {
    const r = this.run;
    if (!r) return;
    const g = stormGains(this.settings, this.quiet);
    const t = r.ctx.currentTime;
    r.master.gain.setTargetAtTime(g.master, t, 0.1);
    r.ambience.gain.setTargetAtTime(g.ambience, t, 0.2);
    r.thunder.gain.setTargetAtTime(g.thunder, t, 0.1);
  }

  setVolumes(s: StormSoundSettings, quiet: boolean, vibrate: boolean) {
    this.settings = s;
    this.quiet = quiet;
    this.vibrate = vibrate;
    this.apply();
  }

  /** Thunder after the flash. `synced` strikes also buzz the phone, if the student asked for that. */
  thunder(e: StrikeEvent, synced: boolean): void {
    const r = this.run;
    if (!r) return;
    const delay = synced ? thunderDelay(e.distance) : 0.1;
    const power = thunderPower(e.power, e.distance);
    const ctx = r.ctx;
    const at = ctx.currentTime + delay;
    const len = 3 + power * 3.5 + e.distance * 2;
    const src = noise(ctx, true);
    const lp = ctx.createBiquadFilter();
    lp.type = "lowpass";
    lp.frequency.setValueAtTime(900 - e.distance * 520, at);
    lp.frequency.exponentialRampToValueAtTime(70, at + len);
    const env = ctx.createGain();
    env.gain.setValueAtTime(0.0001, at);
    env.gain.exponentialRampToValueAtTime(0.9 * power + 0.1, at + 0.08 + e.distance * 0.4);
    // A few rolling swells, like real thunder.
    env.gain.setTargetAtTime(0.35 * power, at + 0.6, 0.5);
    env.gain.setTargetAtTime(0.6 * power, at + 1.4, 0.4);
    env.gain.exponentialRampToValueAtTime(0.0001, at + len);
    const sub = ctx.createOscillator();
    sub.type = "sine";
    sub.frequency.setValueAtTime(52, at);
    sub.frequency.exponentialRampToValueAtTime(34, at + len);
    const subGain = ctx.createGain();
    subGain.gain.setValueAtTime(0.0001, at);
    subGain.gain.exponentialRampToValueAtTime(0.35 * power, at + 0.2);
    subGain.gain.exponentialRampToValueAtTime(0.0001, at + len * 0.8);
    src.connect(lp).connect(env).connect(r.thunder);
    sub.connect(subGain).connect(r.thunder);
    src.start(at);
    src.stop(at + len + 0.2);
    sub.start(at);
    sub.stop(at + len + 0.2);
    if (synced && this.vibrate && power > 0.3 && typeof navigator.vibrate === "function") {
      const id = window.setTimeout(
        () => navigator.vibrate([Math.round(40 + power * 90), 60, Math.round(30 + power * 50)]),
        delay * 1000,
      );
      r.timers.push(id);
    }
  }

  /** A test thunder right now; false while the browser is holding the sound back. */
  preview(): boolean {
    const r = this.run;
    if (!r) return false;
    void r.ctx.resume().catch(() => undefined);
    if (r.ctx.state !== "running") return false;
    this.thunder({ distance: 0.3, power: 0.8 }, false);
    return true;
  }

  stop(): void {
    const r = this.run;
    if (!r) return;
    this.run = null;
    r.off();
    r.timers.forEach((id) => {
      clearInterval(id);
      clearTimeout(id);
    });
    r.master.gain.setTargetAtTime(0, r.ctx.currentTime, 0.1);
    window.setTimeout(() => void r.ctx.close().catch(() => undefined), 400);
  }
}

export const stormSound = new StormSoundEngine();
