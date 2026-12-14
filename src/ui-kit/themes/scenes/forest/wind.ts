/**
 * Wind for the Forest scene. One wind drives everything that moves: branches, plants, mist,
 * water and the falling leaves, so a gust that bends a branch also carries a leaf.
 *
 * The wind is a pure function of time (a steady breeze, slow swells and now and then a gust), so
 * every part of the scene can ask for it on its own and still agree. Things that bend are damped
 * spring systems pushed by the wind: they swing out, overshoot, ring and settle, the way a real
 * branch does, instead of following the wind exactly.
 */

/** 0 to 1: how strongly a gust is blowing. Gusts come about every 57 seconds and last a few. */
export function gustAt(t: number): number {
  return Math.max(0, Math.sin(t * 0.11 + 1.7)) ** 6;
}

/** Steady breeze plus slow swells, about 0.25 to 0.85. */
export function breezeAt(t: number): number {
  return 0.55 + 0.2 * Math.sin(t * 0.17 + 0.4) + 0.1 * Math.sin(t * 0.53 + 1.3);
}

/** Wind speed, 0.15 in a lull to about 1.9 in a strong gust. */
export function windSpeed(t: number): number {
  return breezeAt(t) + gustAt(t) * 1.05;
}

/** Quick small variation (gusts are never smooth). Roughly -1 to 1; `seed` separates objects. */
export function turbulence(t: number, seed = 0): number {
  return (
    0.5 * Math.sin(t * 2.3 + seed * 1.7) +
    0.3 * Math.sin(t * 3.7 + seed * 4.1 + 1.1) +
    0.2 * Math.sin(t * 6.1 + seed * 2.3 + 2.4)
  );
}

/** The clock everything shares, in seconds. */
export function windTime(): number {
  return typeof performance === "undefined" ? 0 : performance.now() / 1000;
}

/**
 * Something springy pushed by wind: x'' = -w^2 x - 2 z w x' + force.
 * `freq` is how fast it swings on its own (Hz), `damping` how quickly it settles (0 to 1; below 1
 * it overshoots). Stepped in small fixed slices so it stays stable at any frame rate.
 */
export class Spring {
  x = 0;
  v = 0;
  constructor(
    readonly freq: number,
    readonly damping: number,
  ) {}

  step(dt: number, force: number): void {
    const w = 2 * Math.PI * this.freq;
    const n = Math.max(1, Math.ceil(dt / (1 / 120)));
    const h = dt / n;
    for (let i = 0; i < n; i++) {
      const a = force - w * w * this.x - 2 * this.damping * w * this.v;
      this.v += a * h;
      this.x += this.v * h;
    }
  }
}

/**
 * Force on a thing standing in the wind. Air drag grows with the square of the speed, and wind
 * arrives at things further along its path a little later (`delay` seconds), which is what makes
 * a gust visibly sweep across the scene. Scaled by `stiffness` so the steady displacement is
 * `gain` times the wind drag.
 */
export function windForce(t: number, freq: number, delay: number, seed: number, gain: number) {
  const tt = t - delay;
  const v = windSpeed(tt) * (1 + 0.35 * turbulence(tt, seed));
  const w = 2 * Math.PI * freq;
  return gain * v * Math.abs(v) * w * w;
}
