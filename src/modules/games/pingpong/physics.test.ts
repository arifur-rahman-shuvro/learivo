import { describe, expect, it } from "vitest";
import { PADDLE_Y, PHYSICS as P, TABLE } from "./config.ts";
import {
  newBall,
  newPaddle,
  nextBounce,
  returnShot,
  serveShot,
  stepBall,
  toss,
  type Ball,
  type BallEvent,
} from "./physics.ts";

const fly = (b: Ball, seconds: number, dt: number = P.step) => {
  const ev: BallEvent[] = [];
  for (let t = 0; t < seconds; t += dt) stepBall(b, dt, ev);
  return ev;
};
const ball = (o: Partial<Ball>): Ball => ({ ...newBall(), ...o });

describe("the ball in three dimensions", () => {
  it("falls under gravity and bounces off the table only inside its edges", () => {
    const on = ball({ x: 0.7, y: 2.0, z: 0.3 });
    const evOn = fly(on, 0.6);
    expect(evOn.some((e) => e.type === "bounce")).toBe(true);
    const off = ball({ x: TABLE.w + 0.3, y: 2.0, z: 0.3 });
    const evOff = fly(off, 1.2);
    expect(evOff.some((e) => e.type === "bounce")).toBe(false);
    expect(evOff.some((e) => e.type === "floor")).toBe(true);
  });
  it("loses some height on every bounce", () => {
    const b = ball({ x: 0.7, y: 2.0, z: 0.4 });
    let bounces = 0;
    const heights: number[] = [];
    const ev: BallEvent[] = [];
    let peak = 0;
    for (let i = 0; i < 120 * 3 && bounces < 3; i++) {
      ev.length = 0;
      stepBall(b, P.step, ev);
      peak = Math.max(peak, b.z);
      if (ev.some((e) => e.type === "bounce")) {
        heights.push(peak);
        peak = 0;
        bounces++;
      }
    }
    expect(heights[0]!).toBeLessThan(0.4);
    expect(heights[1]!).toBeLessThan(heights[0]!);
  });
  it("a ball well above the net goes over it; one below the net height is stopped", () => {
    const high = ball({ x: 0.7, y: TABLE.netY + 0.3, z: 0.4, vy: -2 });
    expect(fly(high, 0.5).some((e) => e.type === "net")).toBe(false);
    expect(high.y).toBeLessThan(TABLE.netY);
    const low = ball({ x: 0.7, y: TABLE.netY + 0.3, z: 0.04, vy: -2 });
    const ev = fly(low, 0.5);
    expect(ev.find((e) => e.type === "net")).toMatchObject({ kind: "block" });
    expect(low.y).toBeGreaterThan(TABLE.netY);
  });
  it("gives the same flight at any frame rate", () => {
    const a = ball({ x: 0.6, y: 2.2, z: 0.3, vx: 0.4, vy: -2.5, vz: 0.5, top: 0.5, side: 0.4 });
    const b = { ...a };
    fly(a, 0.5, 1 / 120);
    fly(b, 0.5, 1 / 480);
    expect(Math.abs(a.x - b.x)).toBeLessThan(0.02);
    expect(Math.abs(a.y - b.y)).toBeLessThan(0.02);
  });
});

describe("spin", () => {
  const start = (o: Partial<Ball>) => ball({ x: 0.76, y: 2.4, z: 0.2, vy: -3, vz: 0.4, ...o });
  it("side spin bends the path left or right, and the two sides bend opposite ways", () => {
    const a = start({ side: 1 });
    const b = start({ side: -1 });
    const c = start({ side: 0 });
    for (const x of [a, b, c]) fly(x, 0.35);
    expect(a.x - c.x).toBeGreaterThan(0.005);
    expect(b.x - c.x).toBeLessThan(-0.005);
  });
  it("top spin dips the ball sooner than back spin", () => {
    const top = start({ top: 1 });
    const back = start({ top: -1 });
    fly(top, 0.3);
    fly(back, 0.3);
    expect(top.z).toBeLessThan(back.z);
  });
  it("top spin kicks forward off the table and back spin slows the ball", () => {
    const run = (spin: number) => {
      const b = ball({ x: 0.76, y: 2.0, z: 0.1, vy: -2.5, vz: -1, top: spin });
      let before = 0;
      const ev: BallEvent[] = [];
      for (let i = 0; i < 400; i++) {
        ev.length = 0;
        before = b.vy;
        stepBall(b, P.step, ev);
        if (ev.some((e) => e.type === "bounce")) return b.vy;
      }
      return before;
    };
    // vy is negative (toward the top end): a more negative vy after the bounce is a faster ball.
    expect(run(1)).toBeLessThan(run(-1));
  });
});

describe("shots", () => {
  it("a serve is legal: it bounces on the server's half and then the receiver's", () => {
    const b = newBall();
    const paddle = newPaddle();
    paddle.x = paddle.target = 0.8;
    toss(b, 0, paddle.x);
    for (let i = 0; i < 400 && !(b.vz < 0 && b.z <= 0.26); i++) stepBall(b, P.step, []);
    expect(serveShot(b, 0, paddle, 1).legal).toBe(true);
    const sides: number[] = [];
    const ev: BallEvent[] = [];
    for (let i = 0; i < 600 && sides.length < 2; i++) {
      ev.length = 0;
      stepBall(b, P.step, ev);
      for (const e of ev) {
        if (e.type === "bounce") sides.push(e.side);
      }
    }
    expect(sides).toEqual([0, 1]);
  });
  it("hitting off-centre sends the ball sideways, and the sides are opposite", () => {
    const land = (px: number) => {
      const b = ball({ x: 0.76, y: PADDLE_Y[0] - 0.05, z: 0.12, vy: 1.5, vz: 0 });
      const paddle = newPaddle();
      paddle.x = px;
      paddle.target = px;
      returnShot(b, 0, paddle, { rally: 0, scale: 1 });
      return nextBounce(b);
    };
    const left = land(0.76 + 0.12);
    const right = land(0.76 - 0.12);
    expect(left && right).toBeTruthy();
    expect(left!.x).not.toBeCloseTo(right!.x, 2);
  });
  it("a harder hit lands deeper in the opponent's court", () => {
    const depth = (speed: number) => {
      const b = ball({ x: 0.76, y: PADDLE_Y[0] - 0.05, z: 0.12, vy: 1.5, vz: 0 });
      const paddle = newPaddle();
      paddle.x = paddle.target = 0.76;
      paddle.vx = speed;
      returnShot(b, 0, paddle, { rally: 0, scale: 1 });
      return nextBounce(b)?.y ?? 99;
    };
    expect(depth(3)).toBeLessThan(depth(0));
  });
});
