/**
 * Mini racing: the rules and physics, with no React and no canvas.
 * A top-down road of four lanes (x from 0 to 4, one unit per lane). The player's car stays at
 * y = 0 and traffic comes down the road: a car's `y` is how far ahead of the player it is.
 * All randomness comes from the injected `rnd`, so a run can be replayed in a test.
 */

export const LANES = 4;
export const ROAD = { width: LANES, ahead: 10, behind: 2 } as const;

export const CAR = {
  /** Half sizes used for a crash. A little smaller than the drawn car, so a close pass is fair. */
  halfW: 0.29,
  halfL: 0.4,
  /** Sideways speed limit in lanes per second. */
  maxSide: 6.5,
  /** How quickly the car follows the finger (per second). */
  follow: 14,
} as const;

export const RUN = {
  lives: 3,
  baseSpeed: 6,
  topSpeed: 11,
  /** Road distance that adds one unit of base speed. */
  perSpeed: 150,
  trafficSpeed: 3,
  nitroBoost: 1.35,
  nitroDrain: 0.4,
  nitroGain: 0.4,
  nearGain: 0.06,
  nearBonus: 5,
  nearReach: 0.85,
  invulnerable: 1.6,
  /** After a crash the car loses this share of its speed. */
  crashKeep: 0.5,
  /** Rows of traffic are at least this far apart on the road (enough to change one lane), or this many seconds apart. */
  rowSeconds: 0.55,
  rowMin: 2.6,
  step: 1 / 60,
  maxFrame: 0.1,
} as const;

export interface Traffic {
  id: number;
  x: number;
  y: number;
  /** Which of a few body colours to draw. */
  tint: number;
}
/** A row of traffic: how far ahead it is, and the two lanes that are empty in it (the way in and the way out). */
export interface Row {
  y: number;
  from: number;
  to: number;
}
export interface Bolt {
  id: number;
  x: number;
  y: number;
}

export type RaceEvent =
  { type: "crash"; livesLeft: number } | { type: "bolt" } | { type: "near" } | { type: "over" };

export interface RaceView {
  x: number;
  speed: number;
  distance: number;
  score: number;
  lives: number;
  nitro: number;
  boosting: boolean;
  invulnerable: boolean;
  over: boolean;
  cars: readonly Traffic[];
  bolts: readonly Bolt[];
  /** Road distance, for scrolling the lane marks. */
  scroll: number;
}

export const laneX = (lane: number) => lane + 0.5;
const clamp = (v: number, lo: number, hi: number) => Math.min(hi, Math.max(lo, v));

export class Race {
  x = laneX(1);
  speed: number = RUN.baseSpeed;
  distance = 0;
  bonus = 0;
  lives: number = RUN.lives;
  nitro = 0.5;
  over = false;
  cars: Traffic[] = [];
  bolts: Bolt[] = [];
  rows: Row[] = [];
  private target = laneX(1);
  private wantBoost = false;
  private boosting = false;
  private immune = 0;
  private safeLane = 1;
  /** How far ahead the newest row of traffic is. */
  private lastRow: number = ROAD.ahead + 1;
  private nextId = 1;
  private spare = 0;

  constructor(private readonly rnd: () => number = Math.random) {
    this.safeLane = Math.floor(this.rnd() * LANES);
  }

  get score(): number {
    return Math.floor(this.distance * 2) + this.bonus;
  }

  /** Where the finger wants the car, in road units. */
  steer(x: number) {
    this.target = clamp(x, CAR.halfW + 0.05, LANES - CAR.halfW - 0.05);
  }
  setNitro(on: boolean) {
    this.wantBoost = on;
  }

  /** The speed the road asks for at this distance, before any boost. */
  private cruise(): number {
    return Math.min(RUN.topSpeed, RUN.baseSpeed + this.distance / RUN.perSpeed);
  }

  advance(dt: number): RaceEvent[] {
    const out: RaceEvent[] = [];
    if (this.over) return out;
    this.spare += clamp(dt, 0, RUN.maxFrame);
    while (this.spare >= RUN.step && !this.over) {
      this.spare -= RUN.step;
      this.tick(RUN.step, out);
    }
    return out;
  }

  private tick(dt: number, out: RaceEvent[]) {
    // sideways: ease toward the finger, never faster than the car can turn
    const want = clamp((this.target - this.x) * CAR.follow, -CAR.maxSide, CAR.maxSide);
    this.x += want * dt;

    // speed: climb back to cruise, boost while the nitro lasts
    this.boosting = this.wantBoost && this.nitro > 0;
    if (this.boosting) this.nitro = Math.max(0, this.nitro - RUN.nitroDrain * dt);
    const goal = this.cruise() * (this.boosting ? RUN.nitroBoost : 1);
    this.speed += (goal - this.speed) * Math.min(1, dt * 1.6);
    this.immune = Math.max(0, this.immune - dt);

    const run = this.speed * dt;
    this.distance += run;
    const closing = this.speed - RUN.trafficSpeed;
    for (const c of this.cars) c.y -= closing * dt;
    for (const b of this.bolts) b.y -= this.speed * dt;
    for (const w of this.rows) w.y -= closing * dt;

    // rows of traffic
    this.lastRow -= closing * dt;
    if (this.lastRow <= ROAD.ahead + 1 - Math.max(RUN.rowMin, closing * RUN.rowSeconds)) {
      this.spawnRow();
    }

    // pickups and near misses and crashes
    for (const b of this.bolts) {
      if (Math.abs(b.y) < 0.6 && Math.abs(b.x - this.x) < 0.5) {
        b.y = -99;
        this.nitro = Math.min(1, this.nitro + RUN.nitroGain);
        out.push({ type: "bolt" });
      }
    }
    for (const c of this.cars) {
      const hit = Math.abs(c.y) < CAR.halfL * 2 && Math.abs(c.x - this.x) < CAR.halfW * 2;
      if (hit && this.immune === 0) {
        this.lives--;
        this.immune = RUN.invulnerable;
        this.speed *= RUN.crashKeep;
        this.nitro = Math.max(0, this.nitro - 0.15);
        out.push({ type: "crash", livesLeft: this.lives });
        if (this.lives <= 0) {
          this.over = true;
          out.push({ type: "over" });
          return;
        }
      }
      const prev = c.y + closing * dt;
      if (prev > 0 && c.y <= 0 && !hit && Math.abs(c.x - this.x) < RUN.nearReach) {
        this.bonus += RUN.nearBonus;
        this.nitro = Math.min(1, this.nitro + RUN.nearGain);
        out.push({ type: "near" });
      }
    }
    this.cars = this.cars.filter((c) => c.y > -ROAD.behind - 1);
    this.bolts = this.bolts.filter((b) => b.y > -ROAD.behind - 1);
    this.rows = this.rows.filter((w) => w.y > -ROAD.behind - 1);
  }

  /** One row of traffic. One lane is always left open, and it is never more than a lane from the last one. */
  private spawnRow() {
    const open = this.safeLane;
    const step = Math.floor(this.rnd() * 3) - 1; // -1, 0 or +1
    this.safeLane = clamp(open + step, 0, LANES - 1);
    this.rows.push({ y: ROAD.ahead + 1, from: open, to: this.safeLane });
    const most = Math.min(LANES - 1, 1 + Math.floor(this.distance / 400));
    const free = new Set<number>([open, this.safeLane]);
    // every lane the car may use to get from the last open lane to the new one stays empty
    const lanes: number[] = [];
    for (let l = 0; l < LANES; l++) if (!free.has(l)) lanes.push(l);
    let count = Math.min(lanes.length, 1 + Math.floor(this.rnd() * most));
    while (count-- > 0) {
      const i = Math.floor(this.rnd() * lanes.length);
      const lane = lanes.splice(i, 1)[0]!;
      this.cars.push({
        id: this.nextId++,
        x: laneX(lane),
        y: ROAD.ahead + 1,
        tint: Math.floor(this.rnd() * 4),
      });
    }
    if (this.rnd() < 0.14) {
      this.bolts.push({ id: this.nextId++, x: laneX(this.safeLane), y: ROAD.ahead + 3 });
    }
    this.lastRow = ROAD.ahead + 1;
  }

  /** The lane that is open in the most recent row (used by tests and bots). */
  get openLane(): number {
    return this.safeLane;
  }

  view(): RaceView {
    return {
      x: this.x,
      speed: this.speed,
      distance: this.distance,
      score: this.score,
      lives: this.lives,
      nitro: this.nitro,
      boosting: this.boosting,
      invulnerable: this.immune > 0,
      over: this.over,
      cars: this.cars,
      bolts: this.bolts,
      scroll: this.distance,
    };
  }
}
