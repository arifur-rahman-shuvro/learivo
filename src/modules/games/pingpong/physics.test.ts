import { describe, expect, it } from "vitest";
import { PADDLE, PADDLE_Y, PHYSICS as P, TABLE } from "./config.ts";
import {
  batY,
  movePaddle,
  newBall,
  newPaddle,
  nextBounce,
  reachedPaddle,
  returnShot,
  serveShot,
  sideOfBat,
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

describe("the bat", () => {
  /** A ball arriving at player 0's bat, struck with a stroke of the given speeds. */
  const stroke = (o: {
    vd?: number;
    vx?: number;
    offset?: number;
    z?: number;
    rally?: number;
    vy?: number;
  }) => {
    const paddle = newPaddle();
    paddle.x = paddle.target = 0.76;
    paddle.vd = o.vd ?? 0;
    paddle.vx = o.vx ?? 0;
    const b = ball({
      x: 0.76 + (o.offset ?? 0) * PADDLE.halfW,
      y: PADDLE_Y[0] - 0.02,
      z: o.z ?? 0.12,
      vy: o.vy ?? 2,
      vz: 0,
    });
    const hit = returnShot(b, 0, paddle, { rally: o.rally ?? 0, scale: 1 });
    return { hit, b };
  };
  it("a fast forward stroke brushes the ball up and over (topspin); a slow or backward bat slides under it (backspin)", () => {
    expect(stroke({ vd: 0.9 * PADDLE.maxSpeedD }).hit.top).toBeGreaterThan(0.3);
    expect(stroke({ vd: 0.05 * PADDLE.maxSpeedD }).hit.top).toBeLessThan(-0.3);
    expect(stroke({ vd: -0.5 * PADDLE.maxSpeedD }).hit.top).toBeLessThan(stroke({ vd: 0 }).hit.top);
  });
  it("a harder forward stroke sends the ball faster and deeper; a backward bat gives a soft ball", () => {
    const slow = stroke({ vd: 0 });
    const fast = stroke({ vd: PADDLE.maxSpeedD });
    expect(fast.hit.speed).toBeGreaterThan(slow.hit.speed);
    expect(fast.hit.power).toBeGreaterThan(slow.hit.power);
    expect(stroke({ vd: -PADDLE.maxSpeedD }).hit.power).toBeCloseTo(slow.hit.power, 5);
  });
  it("sweeping the bat sideways puts sidespin on the ball, the two ways opposite", () => {
    const left = stroke({ vx: -PADDLE.maxSpeed * 0.8 }).hit.side;
    const right = stroke({ vx: PADDLE.maxSpeed * 0.8 }).hit.side;
    expect(left).toBeLessThan(-0.3);
    expect(right).toBeGreaterThan(0.3);
    expect(stroke({}).hit.side).toBeCloseTo(0, 5);
  });
  it("a ball struck high is hit flat, with less spin than the same stroke on a low ball", () => {
    const low = stroke({ vd: PADDLE.maxSpeedD, z: 0.1 }).hit.top;
    const high = stroke({ vd: PADDLE.maxSpeedD, z: 0.3 }).hit.top;
    expect(high).toBeLessThan(low);
  });
  it("the spin put on the ball changes where it goes after it bounces", () => {
    const land = (side: number, top: number) => {
      const b = ball({ x: 0.76, y: 1.7, z: 0.25, vy: 1.2, vz: -0.2, side, top });
      const ev: BallEvent[] = [];
      let after = { x: 0, y: 0 };
      for (let i = 0; i < 400; i++) {
        ev.length = 0;
        stepBall(b, P.step, ev);
        const bo = ev.find((e) => e.type === "bounce");
        if (bo) {
          after = { x: b.vx, y: b.vy };
          break;
        }
      }
      return after;
    };
    expect(land(1, 0).x).toBeGreaterThan(land(0, 0).x + 0.3);
    expect(land(-1, 0).x).toBeLessThan(land(0, 0).x - 0.3);
    expect(land(0, 1).y).toBeGreaterThan(land(0, -1).y);
  });
  it("a player eases off to keep an ordinary fast shot from a low contact on the table", () => {
    for (const vy of [4, 5]) {
      for (const vd of [0.3, 0.5]) {
        const { hit } = stroke({ vd: vd * PADDLE.maxSpeedD, z: 0.05, vy });
        expect(hit.legal, `vy ${vy} vd ${vd} power ${hit.power}`).toBe(true);
      }
    }
  });
  it("spin changes where the ball goes after the bounce by a lot, enough to see", () => {
    const off = (side: number, top: number) => {
      const b = ball({ x: 0.76, y: 1.7, z: 0.25, vy: 1.2, vz: -0.2, side, top });
      const ev: BallEvent[] = [];
      for (let i = 0; i < 400; i++) {
        ev.length = 0;
        stepBall(b, P.step, ev);
        if (ev.some((e) => e.type === "bounce")) return { vx: b.vx, vy: b.vy, vz: b.vz };
      }
      return { vx: 0, vy: 0, vz: 0 };
    };
    const plain = off(0, 0);
    expect(off(1, 0).vx - plain.vx).toBeGreaterThan(1);
    expect(off(-1, 0).vx - plain.vx).toBeLessThan(-1);
    // Topspin shoots on, backspin brakes hard; backspin also lifts a little more.
    expect(off(0, 1).vy / plain.vy).toBeGreaterThan(1.25);
    expect(off(0, -1).vy / plain.vy).toBeLessThan(0.7);
    expect(off(0, -1).vz).toBeGreaterThan(off(0, 1).vz);
  });
  it("moves along the table, quickly but within its limits", () => {
    const paddle = newPaddle();
    paddle.targetD = 5;
    let peak = 0;
    for (let i = 0; i < 240; i++) {
      movePaddle(paddle, P.step);
      peak = Math.max(peak, paddle.vd);
    }
    expect(paddle.d).toBeCloseTo(PADDLE.forwardReach, 3);
    // All the way up to just short of the net, and it gets there smoothly (not in one jump).
    expect(batY(0, paddle)).toBeGreaterThan(TABLE.netY);
    expect(batY(0, paddle)).toBeLessThan(TABLE.netY + 0.25);
    expect(peak).toBeLessThanOrEqual(PADDLE.maxSpeedD + 1e-9);
    expect(peak).toBeGreaterThan(2);
    paddle.targetD = -5;
    for (let i = 0; i < 240; i++) movePaddle(paddle, P.step);
    expect(paddle.d).toBeCloseTo(-PADDLE.backReach, 3);
  });
  it("meets the ball where the bat is, even when it has swung forward", () => {
    const paddle = newPaddle();
    paddle.x = 0.76;
    paddle.d = 0.4;
    const y = batY(0, paddle);
    const before = sideOfBat(0, y - 0.01, paddle);
    expect(before).toBeLessThan(0);
    expect(
      reachedPaddle(before, ball({ x: 0.76, y: y + 0.01, z: 0.12 }), 0, paddle),
    ).not.toBeNull();
    // Not in the blade, too high, or not yet there: no contact.
    expect(reachedPaddle(before, ball({ x: 0.2, y: y + 0.01, z: 0.12 }), 0, paddle)).toBeNull();
    expect(reachedPaddle(before, ball({ x: 0.76, y: y + 0.01, z: 0.9 }), 0, paddle)).toBeNull();
    expect(reachedPaddle(before, ball({ x: 0.76, y: y - 0.005, z: 0.12 }), 0, paddle)).toBeNull();
    // A ball already behind the bat is not hit a second time.
    const behind = sideOfBat(0, y + 0.02, paddle);
    expect(reachedPaddle(behind, ball({ x: 0.76, y: y + 0.03, z: 0.12 }), 0, paddle)).toBeNull();
  });
});
