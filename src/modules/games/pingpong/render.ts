import { BALL_R, BALL_VISUAL, PADDLE, PADDLE_Y, TABLE, type Player, type Theme } from "./config.ts";
import type { BatView, View } from "./game.ts";
import type { Quality } from "./storage.ts";

/*
 * Draws one frame from a `View`. It only reads the view: no rules live here. The picture is a fixed
 * 360 x 730 canvas that the page scales to fit.
 *
 * The camera sits above and behind the near end, looking down the table, so the far end is a little
 * narrower than the near end and a ball's height lifts it up the screen (a shadow stays on the table).
 * That slight slant is what makes the net read as an object standing on the table.
 */
export const W = 360;
export const H = 730;

/** The near end of the table is this wide on screen, the far end this share of it, and the whole length this tall. */
const NEAR_W = 332;
const FAR_RATIO = 0.8;
const SCREEN_LEN = 525;
/** Screen y of the near end line. */
const Y_NEAR = 565;
/** Distance of the camera from the near end (m), from the far/near width ratio. */
const D = (FAR_RATIO * TABLE.l) / (1 - FAR_RATIO);
const F = (NEAR_W * D) / TABLE.w;
/** Pixels per metre across the table at a given distance along it (y metres from the far end). */
const kAt = (y: number) => F / (D + TABLE.l - y);
const K_NEAR = kAt(TABLE.l);
const K_FAR = kAt(0);
const HC = SCREEN_LEN / (K_NEAR - K_FAR);
/** How far up the screen a metre of height lifts something, compared with a metre across the table. */
const LIFT = 0.95;

export interface Pt {
  x: number;
  y: number;
  /** Pixels per metre at this depth. */
  k: number;
}
/** Table position (x across, y along, z up; metres) to a point on the picture. */
export function project(x: number, y: number, z = 0): Pt {
  const k = kAt(y);
  return { x: W / 2 + (x - TABLE.w / 2) * k, y: Y_NEAR + (k - K_NEAR) * HC - z * LIFT * k, k };
}
/** A point on the picture to the table position under it (at table height). The inverse of `project`. */
export function unproject(cx: number, cy: number): { x: number; y: number } {
  const k = K_NEAR + (cy - Y_NEAR) / HC;
  return { x: TABLE.w / 2 + (cx - W / 2) / k, y: TABLE.l + D - F / k };
}

function roundRect(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  w: number,
  h: number,
  r: number,
) {
  ctx.beginPath();
  ctx.moveTo(x + r, y);
  ctx.arcTo(x + w, y, x + w, y + h, r);
  ctx.arcTo(x + w, y + h, x, y + h, r);
  ctx.arcTo(x, y + h, x, y, r);
  ctx.arcTo(x, y, x + w, y, r);
  ctx.closePath();
}

function poly(ctx: CanvasRenderingContext2D, pts: Pt[]) {
  ctx.beginPath();
  pts.forEach((p, i) => (i === 0 ? ctx.moveTo(p.x, p.y) : ctx.lineTo(p.x, p.y)));
  ctx.closePath();
}

const corner = (x: number, y: number) => project(x, y);

function drawTable(ctx: CanvasRenderingContext2D, v: View, t: Theme, high: boolean) {
  const { w, l, netY } = TABLE;
  const a = corner(0, 0);
  const b = corner(w, 0);
  const c = corner(w, l);
  const d = corner(0, l);
  const m0 = corner(0, netY);
  const m1 = corner(w, netY);
  if (high) {
    ctx.save();
    ctx.fillStyle = "rgba(0,0,0,0.32)";
    poly(ctx, [
      { ...a, x: a.x - 6, y: a.y + 12 },
      { ...b, x: b.x + 6, y: b.y + 12 },
      { ...c, x: c.x + 12, y: c.y + 22 },
      { ...d, x: d.x - 12, y: d.y + 22 },
    ]);
    ctx.fill();
    ctx.restore();
  }
  // The thickness of the table seen at the near edge.
  ctx.fillStyle = "rgba(0,0,0,0.45)";
  poly(ctx, [d, c, { ...c, y: c.y + 9 }, { ...d, y: d.y + 9 }]);
  ctx.fill();
  ctx.fillStyle = t.table;
  poly(ctx, [a, b, c, d]);
  ctx.fill();
  // The near half is a shade darker so the two ends are easy to tell apart.
  ctx.fillStyle = t.tableAlt;
  poly(ctx, [m0, m1, c, d]);
  ctx.fill();
  if (v.phase === "point" && v.pointWinner !== null) {
    ctx.globalAlpha = Math.max(0, 0.3 - v.phaseTime * 0.22);
    ctx.fillStyle = v.pointWinner === 0 ? t.p0 : t.p1;
    poly(ctx, v.pointWinner === 0 ? [m0, m1, c, d] : [a, b, m1, m0]);
    ctx.fill();
    ctx.globalAlpha = 1;
  }
  // White edge lines and the centre line (it only matters for doubles, so it is faint).
  ctx.strokeStyle = t.line;
  ctx.lineWidth = 3;
  const e = 0.012;
  const pts = [corner(e, e), corner(w - e, e), corner(w - e, l - e), corner(e, l - e)];
  poly(ctx, pts);
  ctx.stroke();
  ctx.globalAlpha = 0.45;
  ctx.lineWidth = 1.5;
  const t0 = corner(w / 2, e);
  const t1 = corner(w / 2, l - e);
  ctx.beginPath();
  ctx.moveTo(t0.x, t0.y);
  ctx.lineTo(t1.x, t1.y);
  ctx.stroke();
  ctx.globalAlpha = 1;
}

/** The net: two posts, a mesh with a white tape on top, and its shadow on the table. */
function drawNet(ctx: CanvasRenderingContext2D, t: Theme, high: boolean) {
  const { w, netY, netH, postOut } = TABLE;
  const x0 = -postOut;
  const x1 = w + postOut;
  const g0 = project(x0, netY, 0);
  const g1 = project(x1, netY, 0);
  const t0 = project(x0, netY, netH);
  const t1 = project(x1, netY, netH);
  if (high) {
    ctx.fillStyle = "rgba(0,0,0,0.3)";
    const s0 = project(0, netY + 0.05, 0);
    const s1 = project(w, netY + 0.05, 0);
    const n0 = project(0, netY, 0);
    const n1 = project(w, netY, 0);
    poly(ctx, [n0, n1, s1, s0]);
    ctx.fill();
  }
  // The mesh.
  ctx.fillStyle = "rgba(255,255,255,0.2)";
  poly(ctx, [g0, g1, t1, t0]);
  ctx.fill();
  ctx.strokeStyle = "rgba(255,255,255,0.35)";
  ctx.lineWidth = 1;
  ctx.beginPath();
  const cols = 22;
  for (let i = 1; i < cols; i++) {
    const f = i / cols;
    ctx.moveTo(g0.x + (g1.x - g0.x) * f, g0.y + (g1.y - g0.y) * f);
    ctx.lineTo(t0.x + (t1.x - t0.x) * f, t0.y + (t1.y - t0.y) * f);
  }
  for (let j = 1; j < 4; j++) {
    const f = j / 4;
    ctx.moveTo(g0.x + (t0.x - g0.x) * f, g0.y + (t0.y - g0.y) * f);
    ctx.lineTo(g1.x + (t1.x - g1.x) * f, g1.y + (t1.y - g1.y) * f);
  }
  ctx.stroke();
  // The white tape along the top, and the posts.
  ctx.strokeStyle = "rgba(255,255,255,0.95)";
  ctx.lineWidth = 3;
  ctx.beginPath();
  ctx.moveTo(t0.x, t0.y);
  ctx.lineTo(t1.x, t1.y);
  ctx.stroke();
  ctx.strokeStyle = "#cfd3da";
  ctx.lineWidth = 3.5;
  ctx.beginPath();
  ctx.moveTo(g0.x, g0.y);
  ctx.lineTo(t0.x, t0.y);
  ctx.moveTo(g1.x, g1.y);
  ctx.lineTo(t1.x, t1.y);
  ctx.stroke();
  ctx.fillStyle = t.line;
  for (const p of [t0, t1]) {
    ctx.beginPath();
    ctx.arc(p.x, p.y, 3.2, 0, Math.PI * 2);
    ctx.fill();
  }
}

/**
 * A real bat seen from above and behind: a round blade with red rubber on one face and black on the other,
 * a wooden handle toward the player, and a rim in the player's colour. `flip` turns the bat over (it goes
 * edge-on at 0), the blade leans into a sideways sweep, and a fast stroke leaves a tapered swoosh.
 */
function batPos(p: Player, x: number, d: number, z = 0.1) {
  return project(x, PADDLE_Y[p] + (p === 0 ? -d : d), z);
}

function drawSwoosh(ctx: CanvasRenderingContext2D, bat: BatView, p: Player, red: boolean) {
  const pts = bat.swoosh;
  if (pts.length < 2) return;
  for (let i = 1; i < pts.length; i++) {
    const a = batPos(p, pts[i - 1]!.x, pts[i - 1]!.d);
    const b = batPos(p, pts[i]!.x, pts[i]!.d);
    const life = 1 - Math.min(1, pts[i]!.age / 0.2);
    ctx.strokeStyle = red ? `rgba(255,90,90,${0.55 * life})` : `rgba(235,235,245,${0.5 * life})`;
    ctx.lineWidth = Math.max(1.5, PADDLE.halfW * 2 * b.k * 0.5 * life);
    ctx.lineCap = "round";
    ctx.beginPath();
    ctx.moveTo(a.x, a.y);
    ctx.lineTo(b.x, b.y);
    ctx.stroke();
  }
  ctx.lineCap = "butt";
}

function drawBat(
  ctx: CanvasRenderingContext2D,
  bat: BatView,
  p: Player,
  rim: string,
  high: boolean,
) {
  const red = bat.flip >= 0;
  drawSwoosh(ctx, bat, p, red);
  const c = batPos(p, bat.x, bat.d);
  const ground = batPos(p, bat.x, bat.d, 0);
  const a = p === 0 ? 1 : -1; // screen direction away from the net (the way the handle points)
  const R = PADDLE.halfW * c.k;
  // A forward stroke closes the blade over the ball and a slow one opens it, so it looks a little flatter or fuller.
  const stroke = Math.max(-1, Math.min(1, bat.vd / PADDLE.maxSpeedD));
  const ry = R * (0.88 - 0.06 * Math.max(0, stroke) + 0.05 * Math.max(0, -stroke));
  const turn = Math.max(0.12, Math.abs(bat.flip));
  const rx = R * turn;
  const lean = Math.max(-1, Math.min(1, bat.vx / PADDLE.maxSpeed)) * 0.4;
  const hl = R * 0.95; // handle length beyond the blade

  if (high) {
    ctx.fillStyle = "rgba(0,0,0,0.3)";
    ctx.beginPath();
    ctx.ellipse(ground.x + 2, ground.y + 4, rx, ry * 0.95, 0, 0, Math.PI * 2);
    ctx.fill();
  }
  ctx.save();
  ctx.translate(c.x, c.y);
  ctx.rotate(lean);

  // The handle: a flared wooden grip with a throat that runs into the blade.
  const y0 = a * ry * 0.82; // where the throat meets the blade
  const y1 = a * (ry + hl); // the end of the handle
  const wThroat = R * 0.3;
  const wMid = R * 0.2;
  const wEnd = R * 0.31;
  const grad = ctx.createLinearGradient(-wEnd, 0, wEnd, 0);
  grad.addColorStop(0, "#c8975a");
  grad.addColorStop(0.45, "#f0cf98");
  grad.addColorStop(1, "#b07d44");
  ctx.fillStyle = grad;
  ctx.beginPath();
  ctx.moveTo(-wThroat, y0);
  ctx.quadraticCurveTo(-wMid, y0 + (y1 - y0) * 0.45, -wMid, y0 + (y1 - y0) * 0.62);
  ctx.quadraticCurveTo(-wMid, y0 + (y1 - y0) * 0.9, -wEnd, y1);
  ctx.lineTo(wEnd, y1);
  ctx.quadraticCurveTo(wMid, y0 + (y1 - y0) * 0.9, wMid, y0 + (y1 - y0) * 0.62);
  ctx.quadraticCurveTo(wMid, y0 + (y1 - y0) * 0.45, wThroat, y0);
  ctx.closePath();
  ctx.fill();
  ctx.strokeStyle = "rgba(70,40,10,0.55)";
  ctx.lineWidth = 1;
  ctx.stroke();
  // Grip grooves and the end cap.
  ctx.strokeStyle = "rgba(90,55,20,0.45)";
  for (const f of [0.55, 0.68, 0.81]) {
    const gy = y0 + (y1 - y0) * f;
    ctx.beginPath();
    ctx.moveTo(-wMid * 0.95, gy);
    ctx.lineTo(wMid * 0.95, gy);
    ctx.stroke();
  }
  ctx.fillStyle = "#6b4423";
  roundRect(ctx, -wEnd, a > 0 ? y1 - 3.5 : y1, wEnd * 2, 3.5, 1.5);
  ctx.fill();

  // The blade: a wooden rim wrapped in edge tape in the player's colour, a sponge layer, then the rubber.
  ctx.fillStyle = rim;
  ctx.beginPath();
  ctx.ellipse(0, 0, rx + 3.4, ry + 3.4, 0, 0, Math.PI * 2);
  ctx.fill();
  ctx.fillStyle = "#e2bb83";
  ctx.beginPath();
  ctx.ellipse(0, 0, rx + 1.8, ry + 1.8, 0, 0, Math.PI * 2);
  ctx.fill();
  // The sponge shows as a thin band under the rubber, on the side nearest the player.
  ctx.fillStyle = red ? "#f2a0a0" : "#2a2a2f";
  ctx.beginPath();
  ctx.ellipse(0, 1.6 * a, rx, ry, 0, 0, Math.PI * 2);
  ctx.fill();
  const g = ctx.createRadialGradient(-rx * 0.3, -ry * 0.35, 2, 0, 0, Math.max(rx, 4));
  g.addColorStop(0, red ? "#ff5a5a" : "#4b4b57");
  g.addColorStop(0.65, red ? "#d11a28" : "#1c1c22");
  g.addColorStop(1, red ? "#9b1220" : "#0c0c0f");
  ctx.fillStyle = g;
  ctx.beginPath();
  ctx.ellipse(0, 0, rx, ry, 0, 0, Math.PI * 2);
  ctx.fill();
  if (rx > R * 0.5) {
    // The pimples of the rubber, and a soft sheen along the top.
    ctx.fillStyle = red ? "rgba(255,255,255,0.12)" : "rgba(255,255,255,0.09)";
    for (let gx = -rx * 0.8; gx <= rx * 0.8; gx += 6) {
      for (let gy = -ry * 0.8; gy <= ry * 0.8; gy += 6) {
        if ((gx / (rx * 0.85)) ** 2 + (gy / (ry * 0.85)) ** 2 < 1) {
          ctx.beginPath();
          ctx.arc(gx, gy, 0.8, 0, Math.PI * 2);
          ctx.fill();
        }
      }
    }
    ctx.strokeStyle = "rgba(255,255,255,0.28)";
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.ellipse(0, 0, rx * 0.82, ry * 0.82, 0, Math.PI * 1.15, Math.PI * 1.7);
    ctx.stroke();
  }
  ctx.restore();
}

function drawMachine(ctx: CanvasRenderingContext2D, x: number, t: Theme) {
  // Practice: a ball machine sits where the opponent would.
  const c = project(x, PADDLE_Y[1], 0.1);
  const k = c.k / K_NEAR;
  const rail0 = project(0.06, PADDLE_Y[1], 0.02);
  const rail1 = project(TABLE.w - 0.06, PADDLE_Y[1], 0.02);
  ctx.fillStyle = "rgba(255,255,255,0.16)";
  roundRect(ctx, rail0.x, rail0.y - 4, rail1.x - rail0.x, 10, 5);
  ctx.fill();
  ctx.fillStyle = t.p1;
  roundRect(ctx, c.x - 17 * k, c.y - 14 * k, 34 * k, 22 * k, 6);
  ctx.fill();
  ctx.fillStyle = "#1c1c22";
  ctx.beginPath();
  ctx.arc(c.x, c.y + 2 * k, 6 * k, 0, Math.PI * 2);
  ctx.fill();
}

function drawMarker(ctx: CanvasRenderingContext2D, v: View, t: Theme) {
  if (!v.marker) return;
  const p = project(v.marker.x, v.marker.y, 0);
  const rx = 0.05 * p.k;
  ctx.strokeStyle = t.ball;
  ctx.globalAlpha = 0.85;
  ctx.lineWidth = 2;
  ctx.setLineDash([4, 4]);
  ctx.beginPath();
  ctx.ellipse(p.x, p.y, rx, rx * 0.7, 0, 0, Math.PI * 2);
  ctx.stroke();
  ctx.setLineDash([]);
  ctx.beginPath();
  ctx.moveTo(p.x - 5, p.y);
  ctx.lineTo(p.x + 5, p.y);
  ctx.moveTo(p.x, p.y - 4);
  ctx.lineTo(p.x, p.y + 4);
  ctx.stroke();
  ctx.globalAlpha = 1;
}

/** How far the ball's marking has turned, advanced by the spin each frame. */
const spin = { top: 0, side: 0, last: 0 };
function advanceSpin(v: View, clock: number) {
  const dt = Math.min(0.05, Math.max(0, (clock - spin.last) / 1000));
  spin.last = clock;
  spin.top += v.ball.top * dt * 22;
  spin.side += v.ball.side * dt * 22;
}

function drawBall(ctx: CanvasRenderingContext2D, v: View, t: Theme, high: boolean) {
  if (!v.ball.visible) return;
  const b = v.ball;
  const z = Math.max(0, b.z);
  const c = project(b.x, b.y, z);
  const g0 = project(b.x, b.y, 0);
  const r = BALL_R * BALL_VISUAL * c.k;
  const grow = 1 + 0.35 * Math.min(1, z / 0.5);
  const bx = c.x;
  const by = c.y;

  // The trail follows the lifted ball.
  const n = v.trail.length;
  for (let i = 0; i < n; i++) {
    const q = v.trail[i]!;
    const pq = project(q.x, q.y, Math.max(0, q.z));
    const k = (i + 1) / n;
    ctx.globalAlpha = k * (0.12 + 0.35 * v.speed);
    ctx.fillStyle = t.ball;
    ctx.beginPath();
    ctx.arc(pq.x, pq.y, r * (0.3 + 0.55 * k), 0, Math.PI * 2);
    ctx.fill();
  }
  ctx.globalAlpha = 1;

  // The shadow stays on the table: it gets wider and fainter the higher the ball is.
  const sr = r * (1 + z * 1.4);
  ctx.fillStyle = `rgba(0,0,0,${Math.max(0.12, 0.42 - z * 0.7)})`;
  ctx.beginPath();
  ctx.ellipse(g0.x + 1.5, g0.y + 2, sr, sr * 0.7, 0, 0, Math.PI * 2);
  ctx.fill();
  if (c.y < g0.y - 3) {
    ctx.strokeStyle = "rgba(255,255,255,0.16)";
    ctx.lineWidth = 1;
    ctx.beginPath();
    ctx.moveTo(g0.x, g0.y);
    ctx.lineTo(bx, by + r * grow);
    ctx.stroke();
  }
  if (high) {
    const g = ctx.createRadialGradient(bx, by, r * 0.5, bx, by, r * 2.6);
    g.addColorStop(0, `${t.ball}66`);
    g.addColorStop(1, `${t.ball}00`);
    ctx.fillStyle = g;
    ctx.beginPath();
    ctx.arc(bx, by, r * 2.6, 0, Math.PI * 2);
    ctx.fill();
  }
  ctx.fillStyle = t.ball;
  ctx.beginPath();
  ctx.arc(bx, by, r * grow, 0, Math.PI * 2);
  ctx.fill();
  ctx.strokeStyle = "rgba(0,0,0,0.35)";
  ctx.lineWidth = 1.2;
  ctx.stroke();
  ctx.fillStyle = "rgba(255,255,255,0.7)";
  ctx.beginPath();
  ctx.arc(bx - r * 0.3 * grow, by - r * 0.35 * grow, r * 0.28 * grow, 0, Math.PI * 2);
  ctx.fill();
  // The ball's own marking rolls with its spin: forward over topspin, sideways around with sidespin.
  const spun = Math.min(1, (Math.abs(b.top) + Math.abs(b.side)) * 3);
  if (spun > 0.05) {
    const rr = r * grow * 0.66;
    for (const k of [0, Math.PI]) {
      const a = spin.top + k;
      const cc = spin.side + k;
      const vis = Math.max(0, Math.cos(a) * Math.cos(cc));
      if (vis < 0.05) continue;
      ctx.fillStyle = `rgba(30,30,40,${(0.3 + 0.6 * vis) * spun})`;
      ctx.beginPath();
      ctx.arc(bx + Math.sin(cc) * rr, by + Math.sin(a) * rr * 0.9, r * grow * 0.26, 0, Math.PI * 2);
      ctx.fill();
    }
  }
  // A curve mark when the ball has side spin.
  if (Math.abs(b.side) > 0.35) {
    ctx.strokeStyle = "rgba(255,255,255,0.9)";
    ctx.lineWidth = 1.8;
    ctx.beginPath();
    const rr = r * grow * 1.5;
    ctx.arc(bx, by, rr, b.side > 0 ? -0.9 : Math.PI - 0.9, b.side > 0 ? 0.9 : Math.PI + 0.9);
    ctx.stroke();
  }
}

/** The name of the spin a shot was given, or null when it was too light to matter. */
export function spinName(top: number, side: number): string | null {
  if (Math.abs(side) > 0.45 && Math.abs(side) >= Math.abs(top) * 0.8) {
    return side > 0 ? "Sidespin \u2192" : "\u2190 Sidespin";
  }
  if (top > 0.45) return "Topspin";
  if (top < -0.45) return "Backspin";
  return null;
}

function drawEffects(ctx: CanvasRenderingContext2D, v: View, t: Theme) {
  for (const f of v.effects) {
    const k = Math.min(1, f.age / 0.55);
    const p = project(f.x, f.y, Math.max(0, f.z));
    const s = p.k / K_NEAR;
    ctx.globalAlpha = 1 - k;
    if (f.kind === "bounce" || f.kind === "net") {
      ctx.strokeStyle = f.kind === "net" ? "#ffd23f" : t.line;
      ctx.lineWidth = 2;
      ctx.beginPath();
      const rad = (3 + (f.kind === "net" ? 12 : 9) * k) * s;
      ctx.ellipse(p.x, p.y, rad * (1 + Math.abs(f.side) * 0.8), rad * 0.7, 0, 0, Math.PI * 2);
      ctx.stroke();
      // The spin kicks the ball off the table: an arrow shows which way it was thrown sideways.
      if (f.kind === "bounce" && Math.abs(f.side) > 0.2) {
        const len = f.side * 34 * s * (0.4 + k);
        ctx.strokeStyle = "#ffd23f";
        ctx.lineWidth = 2.5;
        ctx.beginPath();
        ctx.moveTo(p.x, p.y);
        ctx.lineTo(p.x + len, p.y);
        ctx.lineTo(p.x + len - Math.sign(len) * 6, p.y - 4);
        ctx.moveTo(p.x + len, p.y);
        ctx.lineTo(p.x + len - Math.sign(len) * 6, p.y + 4);
        ctx.stroke();
      }
      continue;
    }
    const color = f.player === 1 ? t.p1 : t.p0;
    ctx.strokeStyle = f.perfect ? "#ffd23f" : color;
    ctx.lineWidth = f.smash ? 4 : 3;
    ctx.beginPath();
    ctx.arc(p.x, p.y, (8 + (f.smash ? 40 : 28) * k) * s, 0, Math.PI * 2);
    ctx.stroke();
    if (f.perfect) {
      ctx.beginPath();
      for (let i = 0; i < 8; i++) {
        const a = (i * Math.PI) / 4;
        ctx.moveTo(p.x + Math.cos(a) * (10 + 10 * k) * s, p.y + Math.sin(a) * (10 + 10 * k) * s);
        ctx.lineTo(p.x + Math.cos(a) * (18 + 22 * k) * s, p.y + Math.sin(a) * (18 + 22 * k) * s);
      }
      ctx.stroke();
    }
    // The spin of the shot, named, floating up from where the bat met the ball.
    const name = spinName(f.top, f.side);
    if (name) {
      ctx.globalAlpha = Math.min(1, (1 - k) * 1.6);
      ctx.font = "800 14px system-ui, sans-serif";
      ctx.textAlign = "center";
      ctx.textBaseline = "middle";
      const ty = p.y - 22 * s - k * 26;
      ctx.lineWidth = 4;
      ctx.strokeStyle = "rgba(0,0,0,0.55)";
      ctx.strokeText(name, p.x, ty);
      ctx.fillStyle = "#ffd23f";
      ctx.fillText(name, p.x, ty);
    }
  }
  ctx.globalAlpha = 1;
}

function drawCount(ctx: CanvasRenderingContext2D, v: View, t: Theme) {
  if (v.phase !== "countdown" || v.count <= 0) return;
  const stepT = (v.phaseTime % 0.8) / 0.8;
  const s = 1.5 - 0.5 * Math.min(1, stepT * 3);
  const c = project(TABLE.w / 2, TABLE.l / 2, 0);
  ctx.save();
  ctx.translate(c.x, c.y);
  ctx.scale(s, s);
  ctx.globalAlpha = 1 - stepT * stepT * 0.6;
  ctx.font = "900 120px system-ui, sans-serif";
  ctx.textAlign = "center";
  ctx.textBaseline = "middle";
  ctx.lineWidth = 8;
  ctx.strokeStyle = "rgba(0,0,0,0.35)";
  ctx.strokeText(String(v.count), 0, 0);
  ctx.fillStyle = t.line;
  ctx.fillText(String(v.count), 0, 0);
  ctx.restore();
}

function drawServePrompt(ctx: CanvasRenderingContext2D, v: View, t: Theme) {
  if (v.serveWait === null) return;
  // A pulsing ring on the ball, and a hint in the server's half.
  const pulse = 0.5 + 0.5 * Math.sin(v.phaseTime * 6);
  const c = project(v.ball.x, v.ball.y, v.ball.z);
  ctx.strokeStyle = t.ball;
  ctx.globalAlpha = 0.4 + 0.5 * pulse;
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.arc(c.x, c.y, (13 + 5 * pulse) * (c.k / K_NEAR), 0, Math.PI * 2);
  ctx.stroke();
  ctx.globalAlpha = 1;
  const own = v.serveWait === 0;
  const tp = project(TABLE.w / 2, own ? TABLE.l * 0.74 : TABLE.l * 0.26, 0);
  ctx.save();
  ctx.translate(tp.x, tp.y);
  if (!own) ctx.rotate(Math.PI);
  ctx.font = "800 20px system-ui, sans-serif";
  ctx.textAlign = "center";
  ctx.textBaseline = "middle";
  ctx.fillStyle = "rgba(0,0,0,0.35)";
  ctx.fillText("Tap to serve", 1, 2);
  ctx.fillStyle = v.serveWait === 0 ? t.p0 : t.p1;
  ctx.fillText("Tap to serve", 0, 0);
  ctx.restore();
}

function drawRally(ctx: CanvasRenderingContext2D, v: View, t: Theme) {
  if (v.phase === "rally" && v.rally >= 4) {
    const c = project(TABLE.w / 2, TABLE.l * 0.27, 0);
    ctx.save();
    ctx.globalAlpha = 0.25;
    ctx.font = "900 84px system-ui, sans-serif";
    ctx.textAlign = "center";
    ctx.textBaseline = "middle";
    ctx.fillStyle = t.line;
    ctx.fillText(String(v.rally), c.x, c.y);
    ctx.restore();
  }
  const mid = project(TABLE.w, TABLE.l / 2, 0).y;
  const bh = SCREEN_LEN * 0.4;
  const bx = W - 9;
  ctx.fillStyle = "rgba(255,255,255,0.12)";
  roundRect(ctx, bx, mid - bh / 2, 4, bh, 2);
  ctx.fill();
  const fill = bh * v.speed;
  ctx.fillStyle = v.speed > 0.8 ? "#ff6b6b" : t.ball;
  roundRect(ctx, bx, mid + bh / 2 - fill, 4, Math.max(2, fill), 2);
  ctx.fill();
}

export function draw(
  ctx: CanvasRenderingContext2D,
  v: View,
  t: Theme,
  quality: Quality,
  clock: number,
) {
  const high = quality === "high";
  ctx.save();
  ctx.fillStyle = t.bg;
  ctx.fillRect(0, 0, W, H);
  const smash = high ? v.effects.find((f) => f.kind === "hit" && f.smash && f.age < 0.18) : null;
  if (smash) ctx.translate(Math.sin(clock * 0.15) * 2.5, Math.cos(clock * 0.19) * 2);
  advanceSpin(v, clock);
  drawTable(ctx, v, t, high);
  drawMarker(ctx, v, t);
  // Back to front: the far bat and a ball on the far side, then the net, then the near ball and bat.
  const far = v.ball.y < TABLE.netY;
  if (v.mode === "practice") drawMachine(ctx, v.bats[1].x, t);
  else drawBat(ctx, v.bats[1], 1, t.p1, high);
  if (far) drawBall(ctx, v, t, high);
  drawNet(ctx, t, high);
  if (!far) drawBall(ctx, v, t, high);
  drawBat(ctx, v.bats[0], 0, t.p0, high);
  drawEffects(ctx, v, t);
  drawServePrompt(ctx, v, t);
  drawRally(ctx, v, t);
  drawCount(ctx, v, t);
  ctx.restore();
}
