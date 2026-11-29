import { BALL_R, BALL_VISUAL, PADDLE, PADDLE_Y, TABLE, type Theme } from "./config.ts";
import type { BatView, View } from "./game.ts";
import type { Quality } from "./storage.ts";

/*
 * Draws one frame from a `View`. It only reads the view: no rules live here. The picture is a fixed
 * 360 x 690 canvas that the page scales to fit. The camera looks straight down at the table, so height
 * cannot be seen directly; it is shown the way a top-down game shows it: the ball lifts off its shadow,
 * grows a little as it rises, and a faint line ties it to the shadow, which stays on the table.
 */
export const W = 360;
export const H = 690;
/** Pixels per metre. */
export const S = 300 / TABLE.w;
export const TX = (W - TABLE.w * S) / 2;
export const TY = (H - TABLE.l * S) / 2;
export const TW = TABLE.w * S;
export const TH = TABLE.l * S;
/** How far up the screen one metre of height lifts the ball (a low camera tilt, not a full 1:1). */
const LIFT = 0.75 * S;

const px = (x: number) => TX + x * S;
const py = (y: number) => TY + y * S;

/** Canvas position (0..W) -> table x as a fraction of the table width. Used by the touch layer. */
export const tableX = (cx: number) => (cx - TX) / TW;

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

function drawTable(ctx: CanvasRenderingContext2D, v: View, t: Theme, high: boolean) {
  const mid = py(TABLE.netY);
  ctx.save();
  if (high) {
    ctx.shadowColor = "rgba(0,0,0,0.5)";
    ctx.shadowBlur = 20;
    ctx.shadowOffsetY = 8;
  }
  roundRect(ctx, TX, TY, TW, TH, 6);
  ctx.fillStyle = t.table;
  ctx.fill();
  ctx.restore();
  ctx.save();
  roundRect(ctx, TX, TY, TW, TH, 6);
  ctx.clip();
  // The lower half is a shade darker so the two ends are easy to tell apart.
  ctx.fillStyle = t.tableAlt;
  ctx.fillRect(TX, mid, TW, TH / 2);
  if (v.phase === "point" && v.pointWinner !== null) {
    ctx.globalAlpha = Math.max(0, 0.3 - v.phaseTime * 0.22);
    ctx.fillStyle = v.pointWinner === 0 ? t.p0 : t.p1;
    if (v.pointWinner === 0) ctx.fillRect(TX, mid, TW, TH / 2);
    else ctx.fillRect(TX, TY, TW, TH / 2);
    ctx.globalAlpha = 1;
  }
  ctx.restore();

  // White edge lines and the centre line (the centre line only matters for doubles, so it is faint).
  ctx.strokeStyle = t.line;
  ctx.lineWidth = 3;
  ctx.strokeRect(TX + 1.5, TY + 1.5, TW - 3, TH - 3);
  ctx.globalAlpha = 0.5;
  ctx.lineWidth = 1.5;
  ctx.beginPath();
  ctx.moveTo(px(TABLE.w / 2), TY + 3);
  ctx.lineTo(px(TABLE.w / 2), TY + TH - 3);
  ctx.stroke();
  ctx.globalAlpha = 1;
}

function drawNet(ctx: CanvasRenderingContext2D, t: Theme, high: boolean) {
  const ny = py(TABLE.netY);
  const x0 = TX - TABLE.postOut * S;
  const x1 = TX + TW + TABLE.postOut * S;
  if (high) {
    ctx.fillStyle = "rgba(0,0,0,0.28)";
    ctx.fillRect(x0, ny + 1, x1 - x0, 7);
  }
  // The mesh seen from above: a thin band with a bright top tape.
  ctx.fillStyle = "rgba(255,255,255,0.22)";
  ctx.fillRect(x0, ny - 3, x1 - x0, 6);
  ctx.strokeStyle = "rgba(255,255,255,0.9)";
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.moveTo(x0, ny - 1);
  ctx.lineTo(x1, ny - 1);
  ctx.stroke();
  ctx.fillStyle = t.line;
  for (const x of [x0, x1]) {
    ctx.beginPath();
    ctx.arc(x, ny, 4, 0, Math.PI * 2);
    ctx.fill();
  }
}

/**
 * A real bat seen from above and behind the net side: a round blade with red rubber on one face and black
 * on the other, a wooden handle toward the player, and a rim in the player's colour. `flip` turns the
 * bat over (it goes edge-on at 0), the blade leans into a sideways sweep, and a fast stroke leaves a
 * streak behind it.
 */
function drawBat(
  ctx: CanvasRenderingContext2D,
  bat: BatView,
  p: 0 | 1,
  rim: string,
  high: boolean,
) {
  const x = px(bat.x);
  const y = py(PADDLE_Y[p] + (p === 0 ? -bat.d : bat.d));
  const away = p === 0 ? 1 : -1; // screen direction away from the net
  const rx = PADDLE.halfW * S;
  const ry = rx * 0.66;
  const turn = Math.max(0.1, Math.abs(bat.flip));
  const red = bat.flip >= 0;
  const lean = Math.max(-1, Math.min(1, bat.vx / PADDLE.maxSpeed)) * 0.4;
  const speed = Math.abs(bat.vd);

  // A streak behind a fast stroke.
  if (speed > 1.2) {
    const n = 4;
    for (let i = n; i >= 1; i--) {
      ctx.globalAlpha = (0.16 * (n - i + 1)) / n;
      ctx.fillStyle = red ? "#e63946" : "#222";
      ctx.beginPath();
      ctx.ellipse(x, y + away * i * Math.min(10, speed * 2.2), rx * turn, ry, 0, 0, Math.PI * 2);
      ctx.fill();
    }
    ctx.globalAlpha = 1;
  }

  ctx.save();
  ctx.translate(x, y);
  ctx.rotate(lean);
  if (high) {
    ctx.fillStyle = "rgba(0,0,0,0.28)";
    ctx.beginPath();
    ctx.ellipse(3, 6, rx * turn, ry, 0, 0, Math.PI * 2);
    ctx.fill();
  }
  // The handle: wood, a darker grip band, and a dot in the player's colour.
  const hy = away * (ry * 0.8);
  ctx.fillStyle = "#c79a5b";
  roundRect(ctx, -5, away > 0 ? hy : hy - 24, 10, 24, 4);
  ctx.fill();
  ctx.fillStyle = "#8a5a2b";
  roundRect(ctx, -5, away > 0 ? hy + 9 : hy - 24 + 3, 10, 12, 3);
  ctx.fill();
  ctx.fillStyle = rim;
  ctx.beginPath();
  ctx.arc(0, away > 0 ? hy + 21 : hy - 21, 2.5, 0, Math.PI * 2);
  ctx.fill();
  // The blade: wooden edge, a sponge layer, then the rubber.
  ctx.fillStyle = "#d9b27a";
  ctx.beginPath();
  ctx.ellipse(0, 0, rx * turn + 2.5, ry + 2.5, 0, 0, Math.PI * 2);
  ctx.fill();
  ctx.strokeStyle = rim;
  ctx.lineWidth = 1.6;
  ctx.stroke();
  ctx.fillStyle = red ? "#8f1d28" : "#0d0d10";
  ctx.beginPath();
  ctx.ellipse(0, 1.5, rx * turn, ry, 0, 0, Math.PI * 2);
  ctx.fill();
  const g = ctx.createRadialGradient(-rx * 0.3 * turn, -ry * 0.35, 2, 0, 0, rx);
  g.addColorStop(0, red ? "#ff6b6b" : "#4a4a55");
  g.addColorStop(1, red ? "#c1121f" : "#15151a");
  ctx.fillStyle = g;
  ctx.beginPath();
  ctx.ellipse(0, 0, rx * turn, ry, 0, 0, Math.PI * 2);
  ctx.fill();
  // The pimples of the rubber: a faint grid.
  if (turn > 0.5) {
    ctx.fillStyle = "rgba(255,255,255,0.10)";
    for (let gx = -rx * 0.7; gx <= rx * 0.7; gx += 7) {
      for (let gy = -ry * 0.7; gy <= ry * 0.7; gy += 7) {
        if ((gx / (rx * 0.75)) ** 2 + (gy / (ry * 0.75)) ** 2 < 1) {
          ctx.beginPath();
          ctx.arc(gx * turn, gy, 0.9, 0, Math.PI * 2);
          ctx.fill();
        }
      }
    }
  }
  ctx.restore();
}

function drawMachine(ctx: CanvasRenderingContext2D, x: number, t: Theme) {
  // Practice: a ball machine sits where the opponent would.
  const cx = px(x);
  const cy = py(PADDLE_Y[1]) - 6;
  ctx.fillStyle = "rgba(255,255,255,0.16)";
  roundRect(ctx, TX + 4, cy - 4, TW - 8, 12, 5);
  ctx.fill();
  ctx.fillStyle = t.p1;
  roundRect(ctx, cx - 17, cy - 12, 34, 22, 6);
  ctx.fill();
  ctx.fillStyle = "#1c1c22";
  ctx.beginPath();
  ctx.arc(cx, cy + 2, 6, 0, Math.PI * 2);
  ctx.fill();
}

function drawMarker(ctx: CanvasRenderingContext2D, v: View, t: Theme) {
  if (!v.marker) return;
  const x = px(v.marker.x);
  const y = py(v.marker.y);
  ctx.strokeStyle = t.ball;
  ctx.globalAlpha = 0.85;
  ctx.lineWidth = 2;
  ctx.setLineDash([4, 4]);
  ctx.beginPath();
  ctx.arc(x, y, 11, 0, Math.PI * 2);
  ctx.stroke();
  ctx.setLineDash([]);
  ctx.beginPath();
  ctx.moveTo(x - 5, y);
  ctx.lineTo(x + 5, y);
  ctx.moveTo(x, y - 5);
  ctx.lineTo(x, y + 5);
  ctx.stroke();
  ctx.globalAlpha = 1;
}

/** How far the ball's marking has turned, advanced by the spin each frame. */
const spin = { top: 0, side: 0, last: 0 };
function advanceSpin(v: View, clock: number) {
  const dt = Math.min(0.05, Math.max(0, (clock - spin.last) / 1000));
  spin.last = clock;
  spin.top += v.ball.top * dt * 18;
  spin.side += v.ball.side * dt * 18;
}

function drawBall(ctx: CanvasRenderingContext2D, v: View, t: Theme, high: boolean) {
  if (!v.ball.visible) return;
  const b = v.ball;
  const z = Math.max(0, b.z);
  const sx = px(b.x);
  const sy = py(b.y);
  const r = BALL_R * S * BALL_VISUAL;
  const lift = z * LIFT;
  const grow = 1 + 0.35 * Math.min(1, z / 0.5);
  const bx = sx;
  const by = sy - lift;

  // The trail follows the lifted ball.
  const n = v.trail.length;
  for (let i = 0; i < n; i++) {
    const p = v.trail[i]!;
    const k = (i + 1) / n;
    ctx.globalAlpha = k * (0.12 + 0.35 * v.speed);
    ctx.fillStyle = t.ball;
    ctx.beginPath();
    ctx.arc(px(p.x), py(p.y) - Math.max(0, p.z) * LIFT, r * (0.3 + 0.55 * k), 0, Math.PI * 2);
    ctx.fill();
  }
  ctx.globalAlpha = 1;

  // The shadow stays on the table: it gets wider and fainter the higher the ball is.
  const sr = r * (1 + z * 1.4);
  ctx.fillStyle = `rgba(0,0,0,${Math.max(0.12, 0.42 - z * 0.7)})`;
  ctx.beginPath();
  ctx.ellipse(sx + 1.5, sy + 2, sr, sr * 0.7, 0, 0, Math.PI * 2);
  ctx.fill();
  if (lift > 3) {
    ctx.strokeStyle = "rgba(255,255,255,0.16)";
    ctx.lineWidth = 1;
    ctx.beginPath();
    ctx.moveTo(sx, sy);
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
  // A highlight that sits higher as the ball does.
  ctx.fillStyle = "rgba(255,255,255,0.7)";
  ctx.beginPath();
  ctx.arc(bx - r * 0.3 * grow, by - r * 0.35 * grow, r * 0.28 * grow, 0, Math.PI * 2);
  ctx.fill();
  // The ball's own marking rolls with its spin: forward over topspin, sideways around with sidespin.
  const spun = Math.min(1, (Math.abs(b.top) + Math.abs(b.side)) * 3);
  if (spun > 0.05) {
    const rr = r * grow * 0.62;
    for (const k of [0, Math.PI]) {
      const a = spin.top + k;
      const c = spin.side + k;
      const vis = Math.max(0, Math.cos(a) * Math.cos(c));
      if (vis < 0.05) continue;
      ctx.fillStyle = `rgba(30,30,40,${(0.25 + 0.6 * vis) * spun})`;
      ctx.beginPath();
      ctx.arc(bx + Math.sin(c) * rr, by + Math.sin(a) * rr * 0.9, r * grow * 0.2, 0, Math.PI * 2);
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

function drawEffects(ctx: CanvasRenderingContext2D, v: View, t: Theme) {
  for (const f of v.effects) {
    const k = Math.min(1, f.age / 0.55);
    const x = px(f.x);
    const y = py(f.y) - Math.max(0, f.z) * LIFT;
    ctx.globalAlpha = 1 - k;
    if (f.kind === "bounce" || f.kind === "net") {
      ctx.strokeStyle = f.kind === "net" ? "#ffd23f" : t.line;
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.arc(x, y, 3 + (f.kind === "net" ? 12 : 9) * k, 0, Math.PI * 2);
      ctx.stroke();
      continue;
    }
    const color = f.player === 1 ? t.p1 : t.p0;
    ctx.strokeStyle = f.perfect ? "#ffd23f" : color;
    ctx.lineWidth = f.smash ? 4 : 3;
    ctx.beginPath();
    ctx.arc(x, y, 8 + (f.smash ? 40 : 28) * k, 0, Math.PI * 2);
    ctx.stroke();
    if (f.perfect) {
      ctx.beginPath();
      for (let i = 0; i < 8; i++) {
        const a = (i * Math.PI) / 4;
        ctx.moveTo(x + Math.cos(a) * (10 + 10 * k), y + Math.sin(a) * (10 + 10 * k));
        ctx.lineTo(x + Math.cos(a) * (18 + 22 * k), y + Math.sin(a) * (18 + 22 * k));
      }
      ctx.stroke();
    }
  }
  ctx.globalAlpha = 1;
}

function drawCount(ctx: CanvasRenderingContext2D, v: View, t: Theme) {
  if (v.phase !== "countdown" || v.count <= 0) return;
  const stepT = (v.phaseTime % 0.8) / 0.8;
  const s = 1.5 - 0.5 * Math.min(1, stepT * 3);
  ctx.save();
  ctx.translate(W / 2, TY + TH / 2);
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
  const x = px(v.ball.x);
  const y = py(v.ball.y) - v.ball.z * LIFT;
  ctx.strokeStyle = t.ball;
  ctx.globalAlpha = 0.4 + 0.5 * pulse;
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.arc(x, y, 13 + 5 * pulse, 0, Math.PI * 2);
  ctx.stroke();
  ctx.globalAlpha = 1;
  const own = v.serveWait === 0;
  const ty = own ? py(TABLE.l * 0.74) : py(TABLE.l * 0.26);
  ctx.save();
  ctx.translate(W / 2, ty);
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
    ctx.save();
    ctx.globalAlpha = 0.25;
    ctx.font = "900 84px system-ui, sans-serif";
    ctx.textAlign = "center";
    ctx.textBaseline = "middle";
    ctx.fillStyle = t.line;
    ctx.fillText(String(v.rally), W / 2, TY + TH * 0.27);
    ctx.restore();
  }
  const bh = TH * 0.4;
  const bx = TX + TW + 12;
  ctx.fillStyle = "rgba(255,255,255,0.12)";
  roundRect(ctx, bx, TY + TH / 2 - bh / 2, 4, bh, 2);
  ctx.fill();
  const fill = bh * v.speed;
  ctx.fillStyle = v.speed > 0.8 ? "#ff6b6b" : t.ball;
  roundRect(ctx, bx, TY + TH / 2 + bh / 2 - fill, 4, Math.max(2, fill), 2);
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
  // The ball passes under the net only visually; the net is drawn over the shadow, under the ball.
  const lifted = v.ball.z > TABLE.netH * 0.5;
  if (!lifted) drawNet(ctx, t, high);
  if (v.mode === "practice") drawMachine(ctx, v.paddles[1], t);
  else drawBat(ctx, v.bats[1], 1, t.p1, high);
  drawBall(ctx, v, t, high);
  if (lifted) drawNet(ctx, t, high);
  drawBat(ctx, v.bats[0], 0, t.p0, high);
  if (high) drawEffects(ctx, v, t);
  drawServePrompt(ctx, v, t);
  drawRally(ctx, v, t);
  drawCount(ctx, v, t);
  ctx.restore();
}
