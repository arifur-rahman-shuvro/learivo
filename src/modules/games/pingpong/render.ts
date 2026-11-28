import { BALL_R, BALL_VISUAL, PADDLE, PADDLE_Y, TABLE, type Theme } from "./config.ts";
import type { View } from "./game.ts";
import type { Quality } from "./storage.ts";

/*
 * Draws one frame from a `View`. It only reads the view: no rules live here. The picture is a fixed
 * 360 x 640 canvas that the page scales to fit. The camera looks straight down at the table, so height
 * cannot be seen directly; it is shown the way a top-down game shows it: the ball lifts off its shadow,
 * grows a little as it rises, and a faint line ties it to the shadow, which stays on the table.
 */
export const W = 360;
export const H = 640;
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

function drawPaddle(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  color: string,
  top: boolean,
  high: boolean,
) {
  const w = PADDLE.halfW * 2 * S;
  const h = 11;
  const cx = px(x);
  const cy = py(y);
  if (high) {
    ctx.fillStyle = "rgba(0,0,0,0.3)";
    roundRect(ctx, cx - w / 2 + 2, cy - h / 2 + 5, w, h, h / 2);
    ctx.fill();
  }
  // The handle points away from the net.
  ctx.fillStyle = "#c9a36a";
  roundRect(ctx, cx - 5, top ? cy - h / 2 - 15 : cy + h / 2 - 2, 10, 17, 4);
  ctx.fill();
  // The blade: a coloured rubber with a dark edge, like a real bat.
  ctx.fillStyle = "#1c1c22";
  roundRect(ctx, cx - w / 2 - 1.5, cy - h / 2 - 1.5, w + 3, h + 3, (h + 3) / 2);
  ctx.fill();
  ctx.fillStyle = color;
  roundRect(ctx, cx - w / 2, cy - h / 2, w, h, h / 2);
  ctx.fill();
  ctx.fillStyle = "rgba(255,255,255,0.35)";
  roundRect(ctx, cx - w / 2 + 6, cy - h / 2 + 2, w - 12, 2.5, 1.2);
  ctx.fill();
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
  drawTable(ctx, v, t, high);
  drawMarker(ctx, v, t);
  // The ball passes under the net only visually; the net is drawn over the shadow, under the ball.
  const lifted = v.ball.z > TABLE.netH * 0.5;
  if (!lifted) drawNet(ctx, t, high);
  if (v.mode === "practice") drawMachine(ctx, v.paddles[1], t);
  else drawPaddle(ctx, v.paddles[1], PADDLE_Y[1], t.p1, true, high);
  drawBall(ctx, v, t, high);
  if (lifted) drawNet(ctx, t, high);
  drawPaddle(ctx, v.paddles[0], PADDLE_Y[0], t.p0, false, high);
  if (high) drawEffects(ctx, v, t);
  drawServePrompt(ctx, v, t);
  drawRally(ctx, v, t);
  drawCount(ctx, v, t);
  ctx.restore();
}
