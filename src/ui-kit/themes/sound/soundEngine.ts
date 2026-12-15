/**
 * Owns the audio device for the Forest sound: one AudioContext, a small mixer and the lifecycle
 * (start, stop, pause while the tab is hidden). It runs only while Forest is the theme in use and
 * the student has switched sound on, and it never starts by itself: browsers only allow sound
 * after a tap, so the first tap after a reload wakes it.
 */
import type { Mode } from "../types.ts";
import { windTime } from "../scenes/forest/wind.ts";
import { Ambience, type Samples } from "./ambience.ts";
import { birdPan, busGains, uiKindFor, type ElementInfo } from "./soundLogic.ts";
import type { SoundSettings } from "./soundSettings.ts";
import { reverbImpulse, uiSound, type UiSound } from "./voices.ts";

const SAMPLE_FILES: Record<keyof Samples, string> = {
  wind: "wind",
  waterLight: "water-light",
  waterDark: "water-dark",
  birdsLight: "birds-light",
  nightDark: "night-dark",
};

let sampleCache: Promise<Samples> | null = null;

/** Real recordings placed in public/themes/forest/sound/*.mp3 replace the matching synthesized layer. */
function loadSamples(ctx: BaseAudioContext): Promise<Samples> {
  sampleCache ??= (async () => {
    const out: Samples = {};
    await Promise.all(
      (Object.keys(SAMPLE_FILES) as (keyof Samples)[]).map(async (key) => {
        try {
          const res = await fetch(
            `${import.meta.env.BASE_URL}themes/forest/sound/${SAMPLE_FILES[key]}.mp3`,
          );
          const type = res.headers.get("content-type") ?? "";
          // A host that answers a missing file with the app's page must not be mistaken for audio.
          if (!res.ok || !/audio|mpeg|ogg|octet-stream/.test(type)) return;
          out[key] = await ctx.decodeAudioData(await res.arrayBuffer());
        } catch {
          /* no recording, or it could not be decoded: the synthesized sound is used */
        }
      }),
    );
    return out;
  })();
  return sampleCache;
}

type AudioCtor = typeof AudioContext;

function audioCtor(): AudioCtor | null {
  const w = window as unknown as { AudioContext?: AudioCtor; webkitAudioContext?: AudioCtor };
  return w.AudioContext ?? w.webkitAudioContext ?? null;
}

interface Running {
  ctx: AudioContext;
  master: GainNode;
  nature: GainNode;
  wildlife: GainNode;
  effects: GainNode;
  ambience: Ambience | null;
  timer: number;
}

class ForestSoundEngine {
  private run: Running | null = null;
  private mode: Mode = "light";
  private volumes: ReturnType<typeof busGains> | null = null;
  private cleanups: (() => void)[] = [];
  private lastUi = 0;

  get running(): boolean {
    return this.run !== null;
  }

  start(mode: Mode, settings: SoundSettings, quiet: boolean): void {
    if (this.run) return;
    const Ctor = audioCtor();
    if (!Ctor) return;
    this.mode = mode;
    let ctx: AudioContext;
    try {
      ctx = new Ctor({ latencyHint: "playback" });
    } catch {
      return;
    }

    const master = ctx.createGain();
    master.gain.value = 0;
    const comp = ctx.createDynamicsCompressor();
    comp.threshold.value = -10;
    comp.knee.value = 12;
    comp.ratio.value = 4;
    comp.attack.value = 0.005;
    comp.release.value = 0.25;
    master.connect(comp).connect(ctx.destination);

    const nature = ctx.createGain();
    const wildlife = ctx.createGain();
    const effects = ctx.createGain();
    for (const b of [nature, wildlife, effects]) {
      b.gain.value = 0;
      b.connect(master);
    }
    // One shared outdoor room for birds and chimes.
    const room = ctx.createConvolver();
    room.buffer = reverbImpulse(ctx);
    const wet = ctx.createGain();
    wet.gain.value = 0.7;
    room.connect(wet).connect(master);
    const wildSend = ctx.createGain();
    wildSend.gain.value = 0.32;
    wildlife.connect(wildSend).connect(room);
    const fxSend = ctx.createGain();
    fxSend.gain.value = 0.2;
    effects.connect(fxSend).connect(room);

    const run: Running = { ctx, master, nature, wildlife, effects, ambience: null, timer: 0 };
    this.run = run;
    this.setVolumes(settings, quiet);

    const wake = () => {
      void ctx.resume().catch(() => {});
    };
    wake();
    // If the browser keeps the sound paused (no tap yet since the page opened, or a call took the
    // audio away), every tap tries again until it runs.
    const unlock = () => {
      if (ctx.state !== "running") wake();
    };
    window.addEventListener("pointerdown", unlock, true);
    window.addEventListener("touchend", unlock, true);
    window.addEventListener("keydown", unlock, true);
    this.cleanups.push(() => {
      window.removeEventListener("pointerdown", unlock, true);
      window.removeEventListener("touchend", unlock, true);
      window.removeEventListener("keydown", unlock, true);
    });
    if (ctx.state === "running") this.playUi("chime");

    void loadSamples(ctx).then((samples) => {
      if (this.run !== run) return;
      run.ambience = new Ambience(
        ctx,
        { nature, wildlife },
        {
          mode: this.mode,
          windOffset: windTime() - ctx.currentTime,
          hour: () => new Date().getHours(),
          samples,
        },
      );
      run.timer = window.setInterval(() => {
        if (ctx.state !== "running") return;
        run.ambience!.windOffset = windTime() - ctx.currentTime;
        run.ambience!.tick(ctx.currentTime + 1.5);
      }, 250);
      run.ambience.tick(ctx.currentTime + 1.5);
    });

    // Silence while the tab is hidden; nothing runs in the background.
    const onVis = () => {
      if (!this.run) return;
      if (document.hidden) void ctx.suspend().catch(() => {});
      else void ctx.resume().catch(() => {});
    };
    document.addEventListener("visibilitychange", onVis);
    this.cleanups.push(() => document.removeEventListener("visibilitychange", onVis));
    this.cleanups.push(installUiSounds((k) => this.playUi(k)));
    const onBird = (e: Event) => {
      const d = (e as CustomEvent<{ dir: 1 | -1; seconds?: number }>).detail;
      this.birdCrossing(d?.dir ?? 1, d?.seconds ?? 20);
    };
    window.addEventListener("lv:bird", onBird);
    this.cleanups.push(() => window.removeEventListener("lv:bird", onBird));
  }

  stop(): void {
    const run = this.run;
    if (!run) return;
    this.run = null;
    this.cleanups.forEach((c) => c());
    this.cleanups = [];
    window.clearInterval(run.timer);
    const { ctx, master } = run;
    try {
      master.gain.cancelScheduledValues(ctx.currentTime);
      master.gain.setTargetAtTime(0, ctx.currentTime, 0.12);
    } catch {
      /* context already closed */
    }
    window.setTimeout(() => {
      run.ambience?.dispose();
      void ctx.close().catch(() => {});
    }, 700);
  }

  setMode(mode: Mode): void {
    this.mode = mode;
    this.run?.ambience?.setMode(mode);
  }

  setVolumes(s: SoundSettings, quiet: boolean): void {
    this.volumes = busGains(s, quiet);
    const run = this.run;
    if (!run) return;
    const v = this.volumes;
    const t = run.ctx.currentTime;
    run.master.gain.setTargetAtTime(v.master, t, 0.35);
    run.nature.gain.setTargetAtTime(v.nature, t, 0.2);
    run.wildlife.gain.setTargetAtTime(v.wildlife, t, 0.2);
    run.effects.gain.setTargetAtTime(v.effects, t, 0.05);
  }

  playUi(kind: UiSound): void {
    const run = this.run;
    if (!run || run.ctx.state !== "running") return;
    const now = performance.now();
    if (now - this.lastUi < 45) return; // one sound per touch
    this.lastUi = now;
    uiSound(run.ctx, run.effects, run.ctx.currentTime + 0.004, kind);
  }

  /**
   * "Test sound": a chime and a bird call right now. Returns false when the audio is not running
   * (switched off, or the browser is still holding it back), so the screen can say so.
   */
  preview(): boolean {
    const run = this.run;
    if (!run) return false;
    void run.ctx.resume().catch(() => {});
    if (run.ctx.state !== "running") return false;
    this.lastUi = 0;
    this.playUi("chime");
    run.ambience?.chirp(0, run.ctx.currentTime + 0.7);
    return true;
  }

  /** A bird crosses the picture: it calls a few times on the way, moving from one ear to the other. */
  private birdCrossing(dir: 1 | -1, total: number): void {
    const run = this.run;
    if (!run?.ambience || this.mode !== "light") return;
    // Three calls spread over the crossing (the time it takes is sent with the event).
    [0.06, 0.32, 0.62]
      .map((f) => f * total)
      .forEach((delay, i) => {
        if (i > 0 && Math.random() < 0.35) return;
        run.ambience!.chirp(birdPan(dir, delay / total), run.ctx.currentTime + delay);
      });
  }
}

export const forestSound = new ForestSoundEngine();

const SELECTOR =
  'button, [role="button"], [role="tab"], [role="switch"], [role="radio"], [role="checkbox"], a.lv-btn';

function describe(el: Element): ElementInfo {
  return {
    tag: el.tagName.toLowerCase(),
    role: el.getAttribute("role"),
    disabled: el.hasAttribute("disabled") || el.getAttribute("aria-disabled") === "true",
    primary: el.classList.contains("lv-btn-primary"),
    checked: el.getAttribute("aria-checked"),
    isSlider: el.getAttribute("role") === "slider",
  };
}

/** Plays the interface sounds for taps on buttons and toggles anywhere in the app. Returns the undo. */
export function installUiSounds(play: (k: UiSound) => void): () => void {
  const onDown = (e: Event) => {
    const el = (e.target as Element | null)?.closest?.(SELECTOR);
    if (!el) return;
    const kind = uiKindFor(describe(el));
    // Toggles sound on the click, once the new state is known to the user; buttons answer at once.
    if (kind === "press" || kind === "tap") play(kind);
  };
  const onClick = (e: Event) => {
    const el = (e.target as Element | null)?.closest?.(SELECTOR);
    if (!el) return;
    const kind = uiKindFor(describe(el));
    if (kind === "tickOn" || kind === "tickOff") play(kind);
    // Keyboard presses have no pointerdown.
    else if (kind && (e as MouseEvent).detail === 0) play(kind);
  };
  document.addEventListener("pointerdown", onDown, true);
  document.addEventListener("click", onClick, true);
  return () => {
    document.removeEventListener("pointerdown", onDown, true);
    document.removeEventListener("click", onClick, true);
  };
}

/** The "Test sound" button. */
export function previewForestSound(): boolean {
  return forestSound.preview();
}

/** For the rest of the app (a message appears): does nothing unless Forest sound is running. */
export function playForestUi(kind: UiSound): void {
  forestSound.playUi(kind);
}
