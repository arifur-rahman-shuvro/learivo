/**
 * The Thunderstorm's rules, kept free of drawing so they can be tested: the storm's phases, when
 * lightning strikes, the flash itself (soft attack, slow fade, never more than three rises in a second),
 * forked bolts, rain drops and the delay before thunder.
 */

/** A small seeded random generator (same as the other scenes) so tests can repeat a run. */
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

export type Phase = "brewing" | "peak" | "passing";
export type Lightning = "off" | "soft" | "full";
export type RainLevel = "drizzle" | "rain" | "downpour";

interface PhaseRule {
  /** Seconds the phase lasts: min to max. */
  duration: [number, number];
  /** Seconds between strikes: min to max. */
  gap: [number, number];
  /** Chance that a strike is a visible bolt (otherwise only the clouds light up). */
  bolt: number;
  /** Strength of the strikes, 0 to 1. */
  power: [number, number];
  /** Rain is scaled by this. */
  rain: number;
}

/** A storm builds, peaks and passes, then the sky gathers again. */
export const PHASES: Record<Phase, PhaseRule> = {
  brewing: { duration: [50, 110], gap: [14, 30], bolt: 0.1, power: [0.3, 0.55], rain: 0.8 },
  peak: { duration: [70, 140], gap: [6, 17], bolt: 0.55, power: [0.5, 1], rain: 1.15 },
  passing: { duration: [40, 90], gap: [18, 40], bolt: 0.2, power: [0.25, 0.6], rain: 0.7 },
};

export const NEXT_PHASE: Record<Phase, Phase> = {
  brewing: "peak",
  peak: "passing",
  passing: "brewing",
};

const between = (rnd: () => number, [a, b]: [number, number]) => a + rnd() * (b - a);

export const phaseDuration = (p: Phase, rnd: () => number) => between(rnd, PHASES[p].duration);

/** Seconds until the next strike. Reading pages wait twice as long. */
export function nextStrikeIn(p: Phase, rnd: () => number, quiet: boolean): number {
  return between(rnd, PHASES[p].gap) * (quiet ? 2 : 1);
}

export interface Pulse {
  /** Seconds after the strike starts. */
  at: number;
  amp: number;
}

export interface Strike {
  /** Where the lightning is: 0 near the right edge of the view, 1 far; used for thunder delay. */
  dist: number;
  /** Horizontal position of the bolt, 0 to 1 across the view. */
  x: number;
  bolt: boolean;
  power: number;
  pulses: Pulse[];
  seed: number;
}

/** Longest flash level: Soft stays gentle, Full is stronger, nothing is a full white-out. */
export const FLASH_CAP: Record<Exclude<Lightning, "off">, number> = { soft: 0.55, full: 0.9 };

/** Pulses of one strike: a main flash, often followed by one or two weaker re-strikes. At least 0.2 s apart. */
export function makeStrike(
  rnd: () => number,
  phase: Phase,
  mode: Exclude<Lightning, "off">,
  quiet: boolean,
): Strike {
  const rule = PHASES[phase];
  const power = between(rnd, rule.power) * (quiet ? 0.5 : 1);
  const count = rnd() < 0.55 ? 1 : rnd() < 0.6 ? 2 : 3;
  const pulses: Pulse[] = [{ at: 0, amp: 1 }];
  let at = 0;
  for (let i = 1; i < count; i++) {
    at += 0.22 + rnd() * 0.18;
    pulses.push({ at, amp: 0.45 + rnd() * 0.35 });
  }
  return {
    dist: rnd(),
    x: 0.5 + rnd() * 0.35,
    bolt: !quiet && rnd() < rule.bolt + (mode === "full" ? 0.15 : 0),
    power: Math.min(1, power),
    pulses,
    seed: Math.floor(rnd() * 1e9),
  };
}

const ATTACK = 0.05;
const DECAY = 0.26;

/** Light of one pulse at time s after it began: a quick rise and a slower fade. */
function pulseLevel(s: number): number {
  if (s <= 0) return 0;
  if (s < ATTACK) return s / ATTACK;
  return Math.exp(-(s - ATTACK) / (DECAY * 0.55));
}

/** Total light of a strike (0 to 1 before the cap): its pulses add, never beyond 1. */
export function flashAt(strike: Strike, s: number): number {
  let v = 0;
  for (const p of strike.pulses) v += p.amp * pulseLevel(s - p.at);
  return Math.min(1, v) * strike.power;
}

/** How long a strike lasts on screen. */
export function strikeLength(strike: Strike): number {
  return strike.pulses[strike.pulses.length - 1]!.at + 1.2;
}

/** Seconds from the flash to thunder: sound travels slowly, so a far strike is heard later. */
export function thunderDelay(dist: number): number {
  return 0.8 + dist * 6.5;
}

/** Thunder gets quieter and lower with distance. */
export function thunderPower(strikePower: number, dist: number): number {
  return Math.max(0.1, strikePower * (1 - dist * 0.65));
}

export interface Segment {
  x1: number;
  y1: number;
  x2: number;
  y2: number;
  /** 1 for the main channel, smaller for branches. */
  w: number;
}

/**
 * A forked bolt from (x0, y0) down to (x1, y1) in a 0..1 box, by splitting the line in the middle and
 * pushing the middle sideways, again and again. Side branches break off the main channel.
 */
export function makeBolt(
  rnd: () => number,
  x0: number,
  y0: number,
  x1: number,
  y1: number,
  depth = 6,
  w = 1,
  out: Segment[] = [],
): Segment[] {
  const split = (ax: number, ay: number, bx: number, by: number, sway: number, d: number) => {
    if (d === 0) {
      out.push({ x1: ax, y1: ay, x2: bx, y2: by, w });
      return;
    }
    const mx = (ax + bx) / 2 + (rnd() - 0.5) * sway;
    const my = (ay + by) / 2 + (rnd() - 0.5) * sway * 0.3;
    split(ax, ay, mx, my, sway / 2, d - 1);
    split(mx, my, bx, by, sway / 2, d - 1);
    // A branch leaves the channel now and then, heading outward and downward.
    if (d <= depth - 2 && d >= 2 && w > 0.3 && rnd() < 0.3) {
      const dir = rnd() < 0.5 ? -1 : 1;
      const len = Math.hypot(bx - ax, by - ay) * (1.4 + rnd());
      makeBolt(
        rnd,
        mx,
        my,
        mx + dir * len * (0.5 + rnd() * 0.5),
        my + len * (0.6 + rnd() * 0.5),
        d - 2,
        w * 0.5,
        out,
      );
    }
  };
  split(x0, y0, x1, y1, Math.hypot(x1 - x0, y1 - y0) * 0.45, depth);
  return out;
}

export interface Drop {
  x: number;
  y: number;
  /** Length in view heights (0 to 1) and speed in view heights per second. */
  len: number;
  speed: number;
  alpha: number;
}

/** Number of rain streaks for a view of this size, at this level. A reading page gets about half. */
export function rainCount(area: number, level: RainLevel, phase: Phase, quiet: boolean): number {
  const per100k = { drizzle: 28, rain: 62, downpour: 120 }[level];
  const n = (area / 100000) * per100k * PHASES[phase].rain * (quiet ? 0.5 : 1);
  return Math.max(10, Math.min(520, Math.round(n)));
}

/** Three depths: far streaks are short, slow and faint; near ones long, fast and bright. */
export function makeDrops(
  count: number,
  rnd: () => number,
): { far: Drop[]; mid: Drop[]; near: Drop[] } {
  const mk = (n: number, len: number, speed: number, alpha: number): Drop[] =>
    Array.from({ length: n }, () => ({
      x: rnd(),
      y: rnd(),
      len: len * (0.7 + rnd() * 0.6),
      speed: speed * (0.85 + rnd() * 0.3),
      alpha: alpha * (0.6 + rnd() * 0.4),
    }));
  const far = Math.round(count * 0.5);
  const mid = Math.round(count * 0.32);
  return {
    far: mk(far, 0.022, 0.95, 0.16),
    mid: mk(mid, 0.04, 1.35, 0.26),
    near: mk(count - far - mid, 0.07, 1.9, 0.38),
  };
}

/** How many view widths a drop leans sideways per view height fallen: wind blowing right to left. */
export function rainSlant(windSpeed: number): number {
  return -(0.1 + 0.1 * Math.min(2, windSpeed));
}

/** Moves a drop (`aspect` is view height over width); when it leaves the bottom or the side it comes back at the top. */
export function stepDrop(
  d: Drop,
  dt: number,
  slant: number,
  aspect: number,
  rnd: () => number,
): void {
  d.y += d.speed * dt;
  d.x += slant * d.speed * dt * aspect;
  if (d.y > 1.05 || d.x < -0.1) {
    d.y = -d.len;
    d.x = rnd() * 1.15;
  }
}

/** Light of the whole sky for the page: reading pages get a quieter storm. */
export function stormDim(quiet: boolean): { rain: number; flash: number } {
  return quiet ? { rain: 0.5, flash: 0.45 } : { rain: 1, flash: 1 };
}
