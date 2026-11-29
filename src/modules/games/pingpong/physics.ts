import {
  BALL_R,
  PADDLE,
  PADDLE_Y,
  PHYSICS as P,
  SERVE,
  SHOT,
  TABLE,
  type Player,
} from "./config.ts";

/*
 * The ball is simulated in 3D: x across the table, y along it, z up. The table top is z = 0. Gravity, air
 * drag, a bounce that keeps some energy, spin that curves the flight and changes the bounce, and a net
 * with a real height. Everything is a pure function of its inputs, so tests can check the physics
 * without a screen or a clock.
 */
export interface Ball {
  x: number;
  y: number;
  z: number;
  vx: number;
  vy: number;
  vz: number;
  /** Topspin (+) dips and kicks forward; backspin (-) floats and dies. -1 to 1. */
  top: number;
  /** Sidespin curves the ball toward +x (+) or -x (-). -1 to 1. */
  side: number;
}

export interface Paddle {
  x: number;
  vx: number;
  /** How far the bat is along the table from the end line toward the net (m); negative is the backswing. */
  d: number;
  /** Forward speed of the bat (m/s, toward the net is positive). */
  vd: number;
  targetD: number;
  /** Where the finger (or the computer) wants the paddle. */
  target: number;
  maxSpeed: number;
}

export interface World {
  ball: Ball;
  paddles: [Paddle, Paddle];
}

export type BallEvent =
  | { type: "bounce"; x: number; y: number; side: Player; speed: number }
  /** Every crossing of the net plane, with how far the ball's underside passed above the net top (m). */
  | { type: "cross"; x: number; clearance: number }
  | { type: "net"; kind: "cord" | "block"; x: number; z: number }
  | { type: "floor" };

export const clamp = (v: number, lo: number, hi: number) => Math.min(hi, Math.max(lo, v));
export const clampX = (x: number) => clamp(x, 0, TABLE.w);
export const other = (p: Player): Player => (p === 0 ? 1 : 0);
/** The half of the table a y position is on: player 0's (below the net) or player 1's. */
export const halfOf = (y: number): Player => (y > TABLE.netY ? 0 : 1);
/** The direction player `p`'s shots travel along y. */
export const forward = (p: Player) => (p === 0 ? -1 : 1);
export const onTable = (x: number, y: number) => x >= 0 && x <= TABLE.w && y >= 0 && y <= TABLE.l;
export const speedOf = (b: Ball) => Math.hypot(b.vx, b.vy, b.vz);

export const newBall = (): Ball => ({
  x: TABLE.w / 2,
  y: TABLE.l,
  z: 0.2,
  vx: 0,
  vy: 0,
  vz: 0,
  top: 0,
  side: 0,
});
export const newPaddle = (maxSpeed: number = PADDLE.maxSpeed): Paddle => ({
  x: TABLE.w / 2,
  vx: 0,
  d: 0,
  vd: 0,
  targetD: 0,
  target: TABLE.w / 2,
  maxSpeed,
});

/** Where the bat is along the table (y), which depends on how far it has swung forward or back. */
export const batY = (p: Player, paddle: Paddle) => PADDLE_Y[p] + forward(p) * paddle.d;
export const newWorld = (): World => ({ ball: newBall(), paddles: [newPaddle(), newPaddle()] });

/** One physics step of the ball. Pushes what happened (bounces, net, floor) onto `ev`. */
export function stepBall(b: Ball, dt: number, ev: BallEvent[]) {
  const px = b.x;
  const py = b.y;
  const pz = b.z;
  const vh = Math.hypot(b.vx, b.vy);
  const ax =
    -P.drag * b.vx + clamp(P.sideCurve * b.side * Math.abs(b.vy), -P.maxSideAccel, P.maxSideAccel);
  const ay = -P.drag * b.vy;
  const az =
    -P.gravity - P.drag * b.vz - clamp(P.topDip * b.top * vh, -P.maxTopAccel, P.maxTopAccel);
  b.vx += ax * dt;
  b.vy += ay * dt;
  b.vz += az * dt;
  b.x += b.vx * dt;
  b.y += b.vy * dt;
  b.z += b.vz * dt;
  const decay = Math.exp(-P.spinDecay * dt);
  b.top *= decay;
  b.side *= decay;

  // The net: found by where the ball crosses its plane, so a fast ball cannot skip over it.
  if ((py - TABLE.netY) * (b.y - TABLE.netY) < 0) {
    const f = (TABLE.netY - py) / (b.y - py);
    const xc = px + f * (b.x - px);
    const zc = pz + f * (b.z - pz);
    const clearance = zc - BALL_R - TABLE.netH;
    const atNet = xc > -TABLE.postOut && xc < TABLE.w + TABLE.postOut;
    ev.push({ type: "cross", x: xc, clearance: atNet ? clearance : 1 });
    if (atNet && clearance < 0) {
      if (clearance > -P.cordBand) {
        // Clips the top of the net: slows, pops up a little and carries on.
        b.vy *= 0.55;
        b.vx *= 0.8;
        b.vz = Math.max(b.vz, 0.9);
        ev.push({ type: "net", kind: "cord", x: xc, z: zc });
      } else {
        // Hits the net and drops back on the side it came from.
        const dir = Math.sign(b.vy);
        b.y = TABLE.netY - dir * (BALL_R + 0.004);
        b.vy = -dir * Math.abs(b.vy) * 0.25;
        b.vx *= 0.3;
        b.vz = Math.min(b.vz, 0) * 0.2;
        b.top = 0;
        b.side = 0;
        ev.push({ type: "net", kind: "block", x: xc, z: zc });
      }
    }
  }

  // The table: only a ball coming down onto the playing surface, inside its edges, bounces.
  if (b.vz < 0 && b.z - BALL_R <= 0 && b.z > -0.1 && onTable(b.x, b.y)) {
    b.z = BALL_R;
    b.vz = -b.vz * P.restitution;
    const kick = clamp(1 + P.bounceTopKick * b.top, 0.6, 1.4);
    b.vy *= (1 - P.bounceFriction) * kick;
    b.vx = b.vx * (1 - P.bounceFriction) + P.bounceSideKick * b.side;
    // Backspin lifts the ball off the table a little, topspin keeps it low.
    b.vz *= clamp(1 - 0.25 * b.top, 0.8, 1.2);
    b.top *= P.bounceSpinKeep;
    b.side *= P.bounceSpinKeep;
    ev.push({ type: "bounce", x: b.x, y: b.y, side: halfOf(b.y), speed: speedOf(b) });
  }

  if (b.z < P.floor) ev.push({ type: "floor" });
}

export function movePaddle(p: Paddle, dt: number) {
  const want = clamp((clampX(p.target) - p.x) * PADDLE.follow, -p.maxSpeed, p.maxSpeed);
  const before = p.x;
  p.x = clampX(p.x + want * dt);
  p.vx = (p.x - before) / dt;
  // Along the table the bat follows quickly, so a quick finger gives a real stroke.
  const targetD = clamp(p.targetD, -PADDLE.backReach, PADDLE.forwardReach);
  const wantD = clamp((targetD - p.d) * PADDLE.followD, -PADDLE.maxSpeedD, PADDLE.maxSpeedD);
  const beforeD = p.d;
  p.d = clamp(p.d + wantD * dt, -PADDLE.backReach, PADDLE.forwardReach);
  p.vd = (p.d - beforeD) / dt;
}

/** What the planner learned from flying a shot forward. */
interface Flight {
  bounces: { x: number; y: number; side: Player }[];
  net: "none" | "cord" | "block";
  clearance: number;
}

/** Flies a copy of the ball until it has bounced `count` times, hit the net, or been lost. */
export function flight(from: Ball, count: number): Flight {
  const b = { ...from };
  const ev: BallEvent[] = [];
  const out: Flight = { bounces: [], net: "none", clearance: Infinity };
  for (let t = 0; t < P.maxFlight; t += P.step) {
    ev.length = 0;
    stepBall(b, P.step, ev);
    for (const e of ev) {
      if (e.type === "bounce") out.bounces.push({ x: e.x, y: e.y, side: e.side });
      else if (e.type === "cross") out.clearance = Math.min(out.clearance, e.clearance);
      else if (e.type === "net") {
        if (e.kind === "block") out.net = "block";
        else if (out.net === "none") out.net = "cord";
      } else if (e.type === "floor") return out;
    }
    if (out.net === "block" || out.bounces.length >= count) return out;
  }
  return out;
}

/** Where a ball would bounce next if nobody touched it (the training marker and the computer player use this). */
export function nextBounce(b: Ball): { x: number; y: number; side: Player } | null {
  return flight(b, 1).bounces[0] ?? null;
}

/**
 * Where the ball would cross a paddle's plane after bouncing on that player's own half, and the height
 * and time at which it does. Null if it never gets there (it would be out, or hit the net).
 */
export function arrival(
  b: Ball,
  p: Player,
  alreadyBounced = false,
): { x: number; z: number; t: number } | null {
  const c = { ...b };
  const ev: BallEvent[] = [];
  const plane = PADDLE_Y[p];
  const dir = p === 0 ? 1 : -1;
  let bounced = alreadyBounced;
  for (let t = 0; t < P.maxFlight; t += P.step) {
    const py = c.y;
    ev.length = 0;
    stepBall(c, P.step, ev);
    for (const e of ev) {
      if (e.type === "bounce" && e.side === p) bounced = true;
      if (e.type === "floor" || (e.type === "net" && e.kind === "block")) return null;
    }
    if (dir * (py - plane) < 0 && dir * (c.y - plane) >= 0) {
      const f = (plane - py) / (c.y - py || 1);
      return bounced ? { x: c.x - (1 - f) * c.vx * P.step, z: c.z, t } : null;
    }
  }
  return null;
}

interface PlanIn {
  x: number;
  y: number;
  z: number;
  /** The player making the shot. */
  p: Player;
  speed: number;
  aimX: number;
  targetY: number;
  top: number;
  side: number;
  /** 1 for a return (the first bounce is the target), 2 for a serve (own half first, then the other). */
  bounces: 1 | 2;
  /** For a serve: where the first bounce should be. */
  firstY?: number;
}
export interface Planned {
  vx: number;
  vy: number;
  vz: number;
  landX: number;
  landY: number;
  /** The ball clears the net and bounces where the rules need it to. */
  legal: boolean;
}

function tryPlan(i: PlanIn, aimX: number): Planned {
  const dx = aimX - i.x;
  const dy = i.targetY - i.y;
  const n = Math.hypot(dx, dy) || 1;
  const vx = (dx / n) * i.speed;
  const vy = (dy / n) * i.speed;
  const other_ = other(i.p);
  let best: Planned = { vx, vy, vz: SHOT.vzMax, landX: i.x, landY: i.y, legal: false };
  let bestErr = Infinity;
  const tryVz = (vz: number) => {
    const f = flight({ x: i.x, y: i.y, z: i.z, vx, vy, vz, top: i.top, side: i.side }, i.bounces);
    const last = f.bounces[i.bounces - 1];
    if (!last) return;
    const first = f.bounces[0]!;
    const sidesOk =
      i.bounces === 1
        ? first.side === other_
        : first.side === i.p && last.side === other_ && f.bounces.length === 2;
    const clear = f.net !== "block" && f.clearance >= SHOT.netMargin;
    let err = Math.abs(last.y - i.targetY);
    if (i.bounces === 2 && i.firstY !== undefined) err += 0.4 * Math.abs(first.y - i.firstY);
    if (!sidesOk) err += 3;
    if (!clear) err += 2 + Math.max(0, SHOT.netMargin - f.clearance) * 6;
    if (err < bestErr) {
      bestErr = err;
      best = { vx, vy, vz, landX: last.x, landY: last.y, legal: sidesOk && clear };
    }
  };
  for (let vz = SHOT.vzMin; vz <= SHOT.vzMax + 1e-9; vz += SHOT.vzCoarse) tryVz(vz);
  const centre = best.vz;
  for (let vz = centre - SHOT.vzCoarse; vz <= centre + SHOT.vzCoarse + 1e-9; vz += SHOT.vzFine)
    tryVz(vz);
  return best;
}

/**
 * Finds the launch height that sends the ball over the net to the wanted depth, for a given sideways
 * aim, speed and spin. The sideways curve of spin is only partly corrected, so spin shots really curve.
 */
export function planShot(i: PlanIn): Planned {
  const first = tryPlan(i, i.aimX);
  const err = first.landX - i.aimX;
  const aim2 = clamp(i.aimX - SHOT.curveFix * err, SHOT.sideMargin, TABLE.w - SHOT.sideMargin);
  if (Math.abs(err) < 0.01) return first;
  const second = tryPlan(i, aim2);
  return second.legal || !first.legal ? second : first;
}

export interface Hit {
  player: Player;
  /** -1 (left edge of the paddle) to 1 (right edge) where the ball met it. */
  u: number;
  power: number;
  perfect: boolean;
  smash: boolean;
  speed: number;
  top: number;
  side: number;
  /** The planner found a shot that clears the net and lands on the other half. */
  legal: boolean;
}

/** `scale` slows or quickens every ball (practice speed); `bonus` is extra power from a computer player. */
export interface HitOpts {
  rally: number;
  scale: number;
  bonus?: number;
  /** A computer player may aim somewhere other than where its paddle position suggests. */
  aimOffset?: number;
}

/** The paddle returns the ball: works out the new velocity and spin, and writes them onto the ball. */
export function returnShot(b: Ball, p: Player, paddle: Paddle, o: HitOpts): Hit {
  const u = clamp((b.x - paddle.x) / PADDLE.halfW, -1, 1);
  const vIn = Math.hypot(b.vx, b.vy);
  const sp = clamp((vIn - SHOT.ballSlow) / (SHOT.ballFast - SHOT.ballSlow), 0, 1);
  // The stroke: how fast the bat goes forward (a backward-moving bat is negative) and sideways.
  const pv = clamp(paddle.vx / PADDLE.maxSpeed, -1, 1);
  const swing = clamp(paddle.vd / PADDLE.maxSpeedD, -1, 1);
  const power = clamp(
    SHOT.base +
      SHOT.fromBall * sp +
      SHOT.fromSwing * Math.max(0, swing) +
      SHOT.fromSweep * Math.abs(pv) +
      Math.min(SHOT.rallyCap, o.rally * SHOT.rallyGain) +
      (o.bonus ?? 0),
    0,
    1,
  );
  const speed = (SHOT.speedMin + (SHOT.speedMax - SHOT.speedMin) * power) * o.scale;
  const depth = SHOT.depthMin + (SHOT.depthMax - SHOT.depthMin) * power;
  const targetY = TABLE.netY + forward(p) * depth;
  const half = TABLE.w / 2;
  const off = clamp((o.aimOffset ?? u * SHOT.angleFromOffset) + pv * SHOT.angleFromSpeed, -1, 1);
  const aimX = clamp(
    half + off * (half - SHOT.sideMargin),
    SHOT.sideMargin,
    TABLE.w - SHOT.sideMargin,
  );
  // A ball struck high is hit flat; otherwise the swing speed decides topspin or backspin.
  const flat = b.z > SHOT.flatHeight ? SHOT.flatSpin : 1;
  const top = clamp((swing - SHOT.topPivot) * SHOT.topGain * flat, -1, 1);
  const side = clamp(pv * SHOT.sweepSpin + u * Math.abs(swing) * SHOT.edgeSpin, -1, 1);
  const z = clamp(b.z, 0.04, 0.45);
  const y0 = batY(p, paddle);
  const shot = (v: number) =>
    planShot({ x: b.x, y: y0, z, p, speed: v, aimX, targetY, top, side, bounces: 1 });
  let plan = shot(speed);
  // A player who cannot get a fast ball to stay on the table, from a low contact, eases off to keep it in.
  // Only an all-out smash is left to fly long.
  for (let k = 0; k < SHOT.easeSteps.length && !plan.legal && power < SHOT.noEase; k++) {
    const eased = shot(speed * SHOT.easeSteps[k]!);
    if (eased.legal) plan = eased;
  }
  b.y = y0;
  b.z = z;
  b.vx = plan.vx;
  b.vy = plan.vy;
  b.vz = plan.vz;
  b.top = top;
  b.side = side;
  return {
    player: p,
    u,
    power,
    perfect: Math.abs(u) <= SHOT.perfectZone,
    smash: power >= SHOT.smashPower,
    speed: Math.hypot(plan.vx, plan.vy),
    top,
    side,
    legal: plan.legal,
  };
}

/** The ball goes up from the server's paddle, at least 16 cm, and comes back down. */
export function toss(b: Ball, p: Player, x: number) {
  b.x = x;
  b.y = PADDLE_Y[p];
  b.z = SERVE.tossZ;
  b.vx = 0;
  b.vy = 0;
  b.vz = Math.sqrt(2 * P.gravity * SERVE.tossRise);
  b.top = 0;
  b.side = 0;
}

/** The server strikes the falling ball so that it bounces on the server's half, clears the net and bounces on the other. */
export function serveShot(b: Ball, p: Player, paddle: Paddle, scale: number): Planned {
  const half = TABLE.w / 2;
  const pv = clamp(paddle.vx / PADDLE.maxSpeed, -1, 1);
  const cross = clamp(
    -((paddle.x - half) / half) * SERVE.crossFromPaddle + pv * SERVE.crossFromSpeed,
    -1,
    1,
  );
  const aimX = clamp(
    half + cross * (half - SHOT.sideMargin),
    SHOT.sideMargin,
    TABLE.w - SHOT.sideMargin,
  );
  const dir = forward(p);
  const swing = clamp(paddle.vd / PADDLE.maxSpeedD, -1, 1);
  const top = clamp((swing - SHOT.topPivot) * SHOT.serveTop, -SHOT.serveTopMax, SHOT.serveTopMax);
  const y0 = b.y; // the serve is struck where the ball was tossed
  const plan = planShot({
    x: b.x,
    y: y0,
    z: b.z,
    p,
    speed: SERVE.speed * scale,
    aimX,
    targetY: TABLE.netY + dir * SERVE.secondDepth,
    firstY: p === 0 ? TABLE.l - SERVE.firstDepth : SERVE.firstDepth,
    top,
    side: clamp(pv * 0.5, -1, 1),
    bounces: 2,
  });
  b.vx = plan.vx;
  b.vy = plan.vy;
  b.vz = plan.vz;
  b.side = clamp(pv * 0.5, -1, 1);
  b.top = top;
  return plan;
}

/**
 * Where the ball is relative to the bat along the table: negative while it has yet to reach the bat,
 * zero or positive once it has passed it (toward the player's end). Works for a bat that is moving.
 */
export const sideOfBat = (p: Player, y: number, paddle: Paddle) =>
  -forward(p) * (y - batY(p, paddle));

/**
 * If the ball met player `p`'s bat since `prevRel` (its `sideOfBat` before this step) and it is within the
 * blade, where and how high. The bat can be swinging, so the ball is found against the bat's own position.
 */
export function reachedPaddle(
  prevRel: number,
  b: Ball,
  p: Player,
  paddle: Paddle,
): { x: number; z: number } | null {
  const rel = sideOfBat(p, b.y, paddle);
  if (!(prevRel < 0 && rel >= 0)) return null;
  const x = b.x;
  const z = b.z;
  if (Math.abs(x - paddle.x) > PADDLE.halfW + BALL_R) return null;
  if (z < PADDLE.reachDown || z > PADDLE.reachUp) return null;
  return { x, z };
}
