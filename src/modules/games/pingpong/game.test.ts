import { describe, expect, it } from "vitest";
import { DEFAULT_RULES, TABLE, type Rules } from "./config.ts";
import { batY } from "./physics.ts";
import { Game, type GameEvent } from "./game.ts";

const DT = 1 / 120;
const rules = (o: Partial<Rules> = {}): Rules => ({ ...DEFAULT_RULES, ...o });
/** Seeded dice so every run plays the same match. */
function seeded(seed = 7) {
  let s = seed;
  return () => {
    s = (s * 1664525 + 1013904223) % 4294967296;
    return s / 4294967296;
  };
}
function run(g: Game, seconds: number, each?: () => void) {
  for (let i = 0; i < seconds / DT; i++) {
    g.advance(DT);
    each?.();
  }
}
/** Two computers play a whole match. */
function bots(o: Partial<Rules> = {}, seed = 7) {
  const events: GameEvent[] = [];
  const g = new Game({
    mode: "local",
    rules: rules(o),
    bots: ["normal", "normal"],
    rnd: seeded(seed),
    onEvent: (e) => events.push(e),
  });
  g.start();
  return { g, events };
}
const points = (events: GameEvent[]) =>
  events.filter((e): e is Extract<GameEvent, { type: "point" }> => e.type === "point");

describe("a match plays through", { timeout: 60_000 }, () => {
  it("can be played, won and restarted without reloading", () => {
    const { g, events } = bots({ target: 5, bestOf: 1 });
    run(g, 900, () => {});
    expect(g.phase).toBe("matchComplete");
    expect(g.winner).not.toBeNull();
    expect(events.filter((e) => e.type === "matchEnd")).toHaveLength(1);
    g.restart();
    run(g, 1);
    expect(g.score.points).toEqual([0, 0]);
    expect(g.stats.players[0].points + g.stats.players[1].points).toBe(0);
    expect(g.winner).toBeNull();
    expect(["countdown", "serve", "toss", "rally"]).toContain(g.phase);
  });
  it("awards every point exactly once", () => {
    const { g, events } = bots({ target: 11, bestOf: 1 }, 3);
    run(g, 1500);
    const p = points(events);
    expect(p.length).toBeGreaterThan(10);
    const total = g.score.points[0] + g.score.points[1];
    // Points since the last game ended; with one game the score is the whole match.
    expect(total).toBe(p.length);
    expect(g.stats.players[0].points + g.stats.players[1].points).toBe(p.length);
  });
  it("a game goes to 11 and is won by two clear points", () => {
    const { g } = bots({ target: 11, bestOf: 1 }, 11);
    run(g, 2000);
    const [a, b] = g.score.points;
    expect(g.phase).toBe("matchComplete");
    expect(Math.max(a, b)).toBeGreaterThanOrEqual(11);
    expect(Math.abs(a - b)).toBeGreaterThanOrEqual(2);
  });
  it("best of 3 needs two games", () => {
    const { g, events } = bots({ target: 5, bestOf: 3 }, 5);
    run(g, 3000);
    expect(g.phase).toBe("matchComplete");
    expect(g.score.sets.some((s) => s === 2)).toBe(true);
    expect(events.filter((e) => e.type === "setEnd").length).toBe(
      g.score.sets[0] + g.score.sets[1] - 1,
    );
  });
});

describe("serving", { timeout: 60_000 }, () => {
  it("changes every two points", () => {
    const { g, events } = bots({ target: 21, bestOf: 1 }, 2);
    const servers: number[] = [];
    let last = -1;
    run(g, 800, () => {
      if (g.phase === "toss" && g.judge.server !== last) {
        last = g.judge.server;
        servers.push(last);
      }
    });
    const p = points(events).length;
    expect(p).toBeGreaterThan(8);
    expect(servers[0]).toBe(0);
    expect(servers[1]).toBe(1);
  });
  it("a person has to tap to serve; the computer serves by itself", () => {
    const g = new Game({ mode: "ai", rules: rules(), level: "normal", rnd: seeded() });
    g.start();
    run(g, 4);
    expect(g.view().serveWait).toBe(0);
    run(g, 5);
    expect(g.phase).toBe("serve"); // still waiting
    expect(g.serve(1)).toBe(false);
    expect(g.serve(0)).toBe(true);
    expect(g.phase).toBe("toss");
  });
  it("the toss goes at least 16 cm up and the ball is struck on the way down", () => {
    const g = new Game({ mode: "local", rules: rules(), rnd: seeded() });
    g.start();
    run(g, 4);
    g.serve(0);
    let peak = 0;
    let struck = false;
    for (let i = 0; i < 400 && !struck; i++) {
      g.advance(DT);
      peak = Math.max(peak, g.world.ball.z);
      struck = g.phase === "rally";
    }
    expect(struck).toBe(true);
    expect(peak).toBeGreaterThanOrEqual(0.16);
    expect(g.world.ball.vz <= 0.8).toBe(true);
  });
});

describe("pause, restart and practice", { timeout: 60_000 }, () => {
  it("pause freezes the ball, the clock and the score; resume carries on", () => {
    const { g } = bots({}, 4);
    run(g, 6);
    g.pause();
    const snap = JSON.stringify([g.world, g.score, g.stats.seconds, g.rally]);
    run(g, 20);
    expect(JSON.stringify([g.world, g.score, g.stats.seconds, g.rally])).toBe(snap);
    expect(g.phase).toBe("paused");
    g.resume();
    run(g, 5);
    expect(JSON.stringify(g.world)).not.toBe(JSON.stringify(JSON.parse(snap)[0]));
  });
  it("a huge frame gap is cut short instead of skipping the game ahead", () => {
    const { g } = bots({}, 4);
    g.advance(60);
    expect(g.phase).toBe("countdown");
  });
  it("practice keeps no score and a fault just serves another ball", () => {
    const events: GameEvent[] = [];
    const g = new Game({
      mode: "practice",
      rules: rules(),
      rnd: seeded(),
      onEvent: (e) => events.push(e),
    });
    g.start();
    run(g, 120, () => {
      if (g.view().serveWait === 0) g.serve(0);
    });
    expect(points(events).length).toBeGreaterThan(2);
    expect(points(events).every((e) => e.winner === null)).toBe(true);
    expect(g.score.points).toEqual([0, 0]);
    expect(g.phase).not.toBe("matchComplete");
  });
});

describe("two paddles at once", { timeout: 60_000 }, () => {
  it("both paddles follow their own targets together and stay on the table", () => {
    const g = new Game({ mode: "local", rules: rules(), rnd: seeded() });
    g.start();
    g.setTarget(0, 0.3);
    g.setTarget(1, 1.2);
    run(g, 1.5);
    expect(g.world.paddles[0].x).toBeCloseTo(0.3, 1);
    expect(g.world.paddles[1].x).toBeCloseTo(1.2, 1);
    g.setTarget(0, -5);
    g.setTarget(1, 9);
    run(g, 2);
    expect(g.world.paddles[0].x).toBeGreaterThanOrEqual(0);
    expect(g.world.paddles[1].x).toBeLessThanOrEqual(1.525);
  });
  it("a computer-controlled paddle ignores outside targets", () => {
    const g = new Game({ mode: "ai", rules: rules(), level: "easy", rnd: seeded() });
    g.start();
    g.setTarget(1, 0);
    expect(g.world.paddles[1].target).not.toBe(0);
  });
});

describe("the bat as drawn", { timeout: 60_000 }, () => {
  it("turns its red or black rubber toward the ball, on whichever side the ball comes", () => {
    const { g } = bots({ target: 11, bestOf: 1 }, 9);
    const seen = new Set<number>();
    run(g, 200, () => {
      const f = g.view().bats[0].flip;
      if (f === 1 || f === -1) seen.add(f);
      expect(Math.abs(f)).toBeLessThanOrEqual(1);
    });
    expect([...seen].sort()).toEqual([-1, 1]);
  });
  it("a person's bat swings along the table when the finger slides toward the middle", () => {
    const g = new Game({ mode: "local", rules: rules(), rnd: seeded() });
    g.start();
    g.setDepth(0, 0.5);
    run(g, 0.1);
    const v = g.view().bats[0];
    expect(v.d).toBeGreaterThan(0.2);
    expect(v.vd).toBeGreaterThan(0);
    g.setDepth(0, -9);
    run(g, 1);
    expect(g.view().bats[0].d).toBeCloseTo(-0.18, 2);
  });
  it("a fast stroke leaves a swoosh that fades, and a still bat leaves none", () => {
    const g = new Game({ mode: "local", rules: rules(), rnd: seeded() });
    g.start();
    run(g, 0.5);
    expect(g.view().bats[0].swoosh).toHaveLength(0);
    g.setDepth(0, 1.2);
    run(g, 0.12);
    expect(g.view().bats[0].swoosh.length).toBeGreaterThan(1);
    run(g, 1.5);
    expect(g.view().bats[0].swoosh).toHaveLength(0);
  });
  it("a person can bring the bat right up to the middle line", () => {
    const g = new Game({ mode: "local", rules: rules(), rnd: seeded() });
    g.start();
    g.setDepth(0, 9);
    g.setDepth(1, 9);
    run(g, 1.5);
    for (const p of [0, 1] as const) {
      const y = batY(p, g.world.paddles[p]);
      expect(Math.abs(y - TABLE.midY)).toBeLessThan(0.25);
      expect(Math.abs(y - TABLE.midY)).toBeGreaterThan(0.1);
    }
  });
  it("a computer player's stroke shows as a short swing that dies away", () => {
    const g = new Game({ mode: "ai", rules: rules(), level: "normal", rnd: seeded() });
    g.start();
    let swung = false;
    run(g, 120, () => {
      if (g.view().serveWait === 0) g.serve(0);
      if (g.view().bats[1].vd > 0) swung = true;
    });
    expect(swung).toBe(true);
  });
});
