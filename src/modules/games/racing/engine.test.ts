import { describe, expect, it } from "vitest";
import { CAR, LANES, RUN, Race, laneX } from "./engine.ts";

/** A small repeatable random source. */
function seeded(seed: number) {
  let s = seed >>> 0;
  return () => {
    s = (s * 1664525 + 1013904223) >>> 0;
    return s / 2 ** 32;
  };
}
const run = (r: Race, seconds: number, each?: () => void) => {
  const events = [];
  for (let t = 0; t < seconds * 60 && !r.over; t++) {
    each?.();
    events.push(...r.advance(1 / 60));
  }
  return events;
};
/** A driver that heads for the way out of the next row of traffic. */
function drive(r: Race) {
  const next = r.rows.filter((w) => w.y > -0.9).sort((p, q) => p.y - q.y)[0];
  if (next) r.steer(laneX(next.to));
}

describe("racing engine", { timeout: 60_000 }, () => {
  it("starts with three lives, in the middle, with nothing hit", () => {
    const r = new Race(seeded(1));
    expect(r.lives).toBe(3);
    expect(r.x).toBe(laneX(1));
    expect(r.score).toBe(0);
  });

  it("the same seed gives the same run", () => {
    const a = new Race(seeded(7));
    const b = new Race(seeded(7));
    run(a, 20);
    run(b, 20);
    expect(a.view()).toEqual(b.view());
  });

  it("the run does not depend on how the frames are cut", () => {
    const a = new Race(seeded(3));
    const b = new Race(seeded(3));
    for (let i = 0; i < 600; i++) a.advance(1 / 60);
    for (let i = 0; i < 300; i++) b.advance(1 / 30);
    expect(b.distance).toBeCloseTo(a.distance, 6);
    expect(b.cars.length).toBe(a.cars.length);
  });

  it("a long freeze is cut short, not replayed", () => {
    const r = new Race(seeded(2));
    r.advance(60);
    expect(r.distance).toBeLessThan(RUN.topSpeed * 0.2);
  });

  it("every row of traffic leaves a lane open that is within a lane of the last", () => {
    for (let seed = 1; seed <= 30; seed++) {
      const r = new Race(seeded(seed));
      let prev = r.openLane;
      for (let i = 0; i < 60 * 120; i++) {
        r.advance(1 / 60);
        if (r.openLane !== prev) {
          expect(Math.abs(r.openLane - prev)).toBeLessThanOrEqual(1);
          prev = r.openLane;
        }
        const rows = new Map<number, number>();
        for (const c of r.cars) {
          const key = Math.round(c.y * 100);
          rows.set(key, (rows.get(key) ?? 0) + 1);
        }
        for (const n of rows.values()) expect(n).toBeLessThan(LANES);
      }
    }
  });

  it("a driver who always takes an open lane survives two minutes without a crash", () => {
    for (let seed = 1; seed <= 12; seed++) {
      const r = new Race(seeded(seed));
      run(r, 120, () => drive(r));
      expect([seed, r.lives]).toEqual([seed, 3]);
      expect(r.distance).toBeGreaterThan(500);
    }
  });

  it("a car that never moves is hit by the traffic and the run ends", () => {
    for (let seed = 1; seed <= 5; seed++) {
      const r = new Race(seeded(seed));
      run(r, 180);
      expect(r.over).toBe(true);
    }
  });

  it("sitting on a lane line does not slip between the cars", () => {
    const r = new Race(seeded(2));
    r.x = 2;
    r.steer(2);
    run(r, 180);
    expect(r.lives).toBeLessThan(3);
  });

  it("steering follows the finger but cannot leave the road", () => {
    const r = new Race(seeded(1));
    r.steer(-5);
    run(r, 2);
    expect(r.x).toBeGreaterThan(0);
    expect(r.x).toBeLessThan(0.6);
    r.steer(99);
    run(r, 3);
    expect(r.x).toBeLessThan(LANES);
    expect(r.x).toBeGreaterThan(LANES - 0.6);
  });

  it("the car cannot turn faster than the turn limit", () => {
    const r = new Race(seeded(1));
    r.steer(3.8);
    const before = r.x;
    r.advance(1 / 60);
    expect(r.x - before).toBeLessThanOrEqual((CAR.maxSide * 1) / 60 + 1e-9);
  });

  it("hitting a car costs a life, slows down, and the car is safe for a moment", () => {
    const r = new Race(seeded(1));
    r.cars.push({ id: 99, x: r.x, y: 1, tint: 0 });
    const events = run(r, 1);
    expect(events.filter((e) => e.type === "crash")).toHaveLength(1);
    expect(r.lives).toBe(2);
    expect(r.view().invulnerable).toBe(true);
    // a second car right on top of the first does not cost another life while safe
    r.cars.push({ id: 100, x: r.x, y: 0.2, tint: 0 });
    run(r, 0.1);
    expect(r.lives).toBe(2);
  });

  it("the third crash ends the run once, and nothing moves afterwards", () => {
    const r = new Race(seeded(1));
    let overs = 0;
    for (let i = 0; i < 3; i++) {
      r.cars.push({ id: 200 + i, x: r.x, y: 0.1, tint: 0 });
      overs += r.advance(1 / 60).filter((e) => e.type === "over").length;
      for (let t = 0; t < 120 && !r.over; t++) r.advance(1 / 60); // wait out the safe time
    }
    expect(r.over).toBe(true);
    expect(overs).toBe(1);
    const d = r.distance;
    expect(r.advance(1)).toEqual([]);
    expect(r.distance).toBe(d);
  });

  it("a car in another lane is not a crash", () => {
    const r = new Race(seeded(1));
    r.cars.push({ id: 5, x: r.x + 1, y: 0.1, tint: 0 });
    run(r, 0.5);
    expect(r.lives).toBe(3);
  });

  it("a close pass scores a bonus and fills a little nitro", () => {
    const r = new Race(seeded(1));
    r.cars.push({ id: 5, x: r.x + 0.7, y: 1, tint: 0 });
    const nitro = r.nitro;
    const events = run(r, 1);
    expect(events.some((e) => e.type === "near")).toBe(true);
    expect(r.bonus).toBe(RUN.nearBonus);
    expect(r.nitro).toBeGreaterThan(nitro);
  });

  it("nitro speeds the car up and uses up the bar, and does nothing when empty", () => {
    const a = new Race(seeded(4));
    const b = new Race(seeded(4));
    b.setNitro(true);
    run(a, 2);
    run(b, 2);
    expect(b.speed).toBeGreaterThan(a.speed);
    expect(b.nitro).toBeLessThan(0.5);
    const e = new Race(seeded(4));
    e.nitro = 0;
    e.setNitro(true);
    run(e, 2);
    expect(e.view().boosting).toBe(false);
  });

  it("a bolt refills nitro, never above full", () => {
    const r = new Race(seeded(1));
    r.nitro = 0.8;
    r.bolts.push({ id: 9, x: r.x, y: 0.2 });
    const events = run(r, 0.3);
    expect(events.some((e) => e.type === "bolt")).toBe(true);
    expect(r.nitro).toBeLessThanOrEqual(1);
    expect(r.nitro).toBeGreaterThan(0.8);
  });

  it("the road gets faster with distance up to a top speed", () => {
    const r = new Race(seeded(1));
    run(r, 5, () => drive(r));
    const early = r.speed;
    r.distance = 5000;
    run(r, 6);
    expect(r.speed).toBeGreaterThan(early);
    expect(r.speed).toBeLessThanOrEqual(RUN.topSpeed + 0.01);
  });

  it("score is the distance plus the bonuses", () => {
    const r = new Race(seeded(1));
    r.distance = 100.4;
    r.bonus = 15;
    expect(r.score).toBe(215);
  });
});
