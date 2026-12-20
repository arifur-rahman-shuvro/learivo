/**
 * The Snow theme's sound, made on the device with Web Audio (no recordings): wind that follows the
 * scene's wind, a very soft hush of falling snow, a crackling fire in the cabin and a soft bell
 * chime on a main button press. Starts only after a tap (browsers require it) and pauses when the page
 * is hidden. Everything is quiet by design: this is a calm theme.
 */
import { windSpeed, windTime } from "../scenes/forest/wind.ts";
import type { SnowSoundSettings } from "./snowSoundSettings.ts";

type AudioCtor = typeof AudioContext;
const ctor = (): AudioCtor | null => {
  const w = window as unknown as { AudioContext?: AudioCtor; webkitAudioContext?: AudioCtor };
  return w.AudioContext ?? w.webkitAudioContext ?? null;
};

/** Loudness of the buses from the settings; reading and question pages are half as loud. */
export function snowGains(s: SnowSoundSettings, quiet: boolean) {
  const q = quiet ? 0.5 : 1;
  return {
    master: s.volume,
    wind: s.wind * q * 0.5,
    snowfall: s.snowfall * q * 0.25,
    hearth: s.hearth * q * 0.5,
  };
}

/** Notes of the chime (a calm pentatonic set, Hz): a press plays one of them. */
export const CHIME_NOTES = [784, 880, 1046.5, 1318.5, 1568];

interface Run {
  ctx: AudioContext;
  master: GainNode;
  wind: GainNode;
  snowfall: GainNode;
  hearth: GainNode;
  chimes: GainNode;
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

class SnowSoundEngine {
  private run: Run | null = null;
  private quiet = false;
  private settings!: SnowSoundSettings;

  get running() {
    return this.run !== null;
  }

  start(settings: SnowSoundSettings, quiet: boolean): void {
    if (this.run) return;
    const C = ctor();
    if (!C) return;
    this.settings = settings;
    this.quiet = quiet;
    const ctx = new C();
    const master = ctx.createGain();
    const wind = ctx.createGain();
    const snowfall = ctx.createGain();
    const hearth = ctx.createGain();
    const chimes = ctx.createGain();
    chimes.gain.value = 0.35;
    [wind, snowfall, hearth, chimes].forEach((g) => g.connect(master));
    master.connect(ctx.destination);

    // Wind: low rumble plus a thin whistle, both moved by the scene's wind.
    const windSrc = noise(ctx, true);
    const windLp = ctx.createBiquadFilter();
    windLp.type = "lowpass";
    windLp.frequency.value = 500;
    const windBody = ctx.createGain();
    windBody.gain.value = 0.5;
    windSrc.connect(windLp).connect(windBody).connect(wind);
    const whistle = noise(ctx, false);
    const bp = ctx.createBiquadFilter();
    bp.type = "bandpass";
    bp.frequency.value = 1400;
    bp.Q.value = 6;
    const whistleGain = ctx.createGain();
    whistleGain.gain.value = 0.02;
    whistle.connect(bp).connect(whistleGain).connect(wind);
    // Falling snow: an airy hush, very soft.
    const hush = noise(ctx, false);
    const hp = ctx.createBiquadFilter();
    hp.type = "highpass";
    hp.frequency.value = 3800;
    const hushGain = ctx.createGain();
    hushGain.gain.value = 0.3;
    hush.connect(hp).connect(hushGain).connect(snowfall);
    // Fire: a warm low rumble; the crackles are scheduled below.
    const warm = noise(ctx, true);
    const warmLp = ctx.createBiquadFilter();
    warmLp.type = "lowpass";
    warmLp.frequency.value = 220;
    const warmGain = ctx.createGain();
    warmGain.gain.value = 0.5;
    warm.connect(warmLp).connect(warmGain).connect(hearth);
    const crack = noise(ctx, false);
    const crackBp = ctx.createBiquadFilter();
    crackBp.type = "bandpass";
    crackBp.frequency.value = 2200;
    crackBp.Q.value = 1.2;
    const crackGain = ctx.createGain();
    crackGain.gain.value = 0;
    crack.connect(crackBp).connect(crackGain).connect(hearth);
    [windSrc, whistle, hush, warm, crack].forEach((n) => n.start());

    const run: Run = {
      ctx,
      master,
      wind,
      snowfall,
      hearth,
      chimes,
      timers: [],
      off: () => undefined,
    };
    this.run = run;
    this.apply();

    run.timers.push(
      window.setInterval(() => {
        const v = windSpeed(windTime());
        windBody.gain.setTargetAtTime(0.25 + v * 0.4, ctx.currentTime, 0.5);
        windLp.frequency.setTargetAtTime(300 + v * 350, ctx.currentTime, 0.5);
        whistleGain.gain.setTargetAtTime(0.005 + Math.max(0, v - 0.9) * 0.05, ctx.currentTime, 0.6);
        hushGain.gain.setTargetAtTime(
          0.25 + 0.08 * Math.sin(windTime() * 0.3),
          ctx.currentTime,
          0.8,
        );
      }, 300),
    );
    // Little pops and cracks of the fire, now and then.
    const pop = () => {
      const t = ctx.currentTime;
      const a = 0.15 + Math.random() * 0.5;
      crackBp.frequency.setValueAtTime(1200 + Math.random() * 2500, t);
      crackGain.gain.cancelScheduledValues(t);
      crackGain.gain.setValueAtTime(0, t);
      crackGain.gain.linearRampToValueAtTime(a, t + 0.003);
      crackGain.gain.exponentialRampToValueAtTime(0.001, t + 0.03 + Math.random() * 0.05);
      run.timers.push(window.setTimeout(pop, 180 + Math.random() * 1400));
    };
    run.timers.push(window.setTimeout(pop, 600));

    const vis = () => (document.hidden ? void ctx.suspend() : void ctx.resume());
    const wake = () => void ctx.resume();
    const press = (e: PointerEvent) => {
      if (!this.settings.chimes) return;
      const b = (e.target as Element | null)?.closest?.(
        ".lv-btn-primary",
      ) as HTMLButtonElement | null;
      if (b && !b.disabled) this.chime();
    };
    document.addEventListener("visibilitychange", vis);
    window.addEventListener("pointerdown", wake);
    document.addEventListener("pointerdown", press, { passive: true });
    run.off = () => {
      document.removeEventListener("visibilitychange", vis);
      window.removeEventListener("pointerdown", wake);
      document.removeEventListener("pointerdown", press);
    };
    if (ctx.state === "suspended") void ctx.resume().catch(() => undefined);
  }

  private apply() {
    const r = this.run;
    if (!r) return;
    const g = snowGains(this.settings, this.quiet);
    const t = r.ctx.currentTime;
    r.master.gain.setTargetAtTime(g.master, t, 0.1);
    r.wind.gain.setTargetAtTime(g.wind, t, 0.2);
    r.snowfall.gain.setTargetAtTime(g.snowfall, t, 0.2);
    r.hearth.gain.setTargetAtTime(g.hearth, t, 0.2);
  }

  setVolumes(s: SnowSoundSettings, quiet: boolean) {
    this.settings = s;
    this.quiet = quiet;
    this.apply();
  }

  /** A soft two-partial bell. */
  chime(): void {
    const r = this.run;
    if (!r) return;
    const ctx = r.ctx;
    const t = ctx.currentTime;
    const f = CHIME_NOTES[Math.floor(Math.random() * CHIME_NOTES.length)]!;
    for (const [mult, amp, len] of [
      [1, 0.5, 1.3],
      [2.76, 0.12, 0.5],
    ] as const) {
      const o = ctx.createOscillator();
      o.type = "sine";
      o.frequency.value = f * mult;
      const g = ctx.createGain();
      g.gain.setValueAtTime(0.0001, t);
      g.gain.exponentialRampToValueAtTime(amp, t + 0.01);
      g.gain.exponentialRampToValueAtTime(0.0001, t + len);
      o.connect(g).connect(r.chimes);
      o.start(t);
      o.stop(t + len + 0.05);
    }
  }

  /** A test chime right now; false while the browser is holding the sound back. */
  preview(): boolean {
    const r = this.run;
    if (!r) return false;
    void r.ctx.resume().catch(() => undefined);
    if (r.ctx.state !== "running") return false;
    this.chime();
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

export const snowSound = new SnowSoundEngine();
