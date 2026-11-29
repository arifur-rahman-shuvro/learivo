import { LANES, ROAD, laneX, type RaceView } from "./engine.ts";

/** The canvas is drawn at this size and scaled by CSS. */
export const SIZE = { w: 360, h: 720 } as const;
const ROAD_PX = 300;
const LEFT = (SIZE.w - ROAD_PX) / 2;
const UNIT_X = ROAD_PX / LANES;
const UNIT_Y = SIZE.h / (ROAD.ahead + ROAD.behind);

export const toX = (x: number) => LEFT + x * UNIT_X;
export const toY = (y: number) => (ROAD.ahead - y) * UNIT_Y;
/** The road distance under a canvas x (for the finger). */
export const fromX = (px: number) => (px - LEFT) / UNIT_X;

const TINTS = ["#e9524a", "#f2b134", "#4aa3e9", "#9b6ae6"];

function car(c: CanvasRenderingContext2D, x: number, y: number, body: string, alpha = 1) {
  const w = 0.62 * UNIT_X;
  const l = 1.0 * UNIT_Y;
  c.save();
  c.globalAlpha = alpha;
  c.translate(x, y);
  c.fillStyle = "rgba(0,0,0,.35)";
  c.beginPath();
  c.roundRect(-w / 2 + 3, -l / 2 + 4, w, l, 8);
  c.fill();
  c.fillStyle = body;
  c.beginPath();
  c.roundRect(-w / 2, -l / 2, w, l, 8);
  c.fill();
  c.fillStyle = "rgba(20,28,46,.85)"; // windscreen and rear window
  c.beginPath();
  c.roundRect(-w / 2 + 5, -l / 2 + 12, w - 10, l * 0.2, 4);
  c.roundRect(-w / 2 + 6, l / 2 - 16, w - 12, l * 0.13, 3);
  c.fill();
  c.fillStyle = "rgba(255,255,255,.18)"; // roof sheen
  c.beginPath();
  c.roundRect(-w / 2 + 6, -l * 0.08, w - 12, l * 0.22, 4);
  c.fill();
  c.restore();
}

/** Draws one frame. `t` is the clock in seconds, used only for the boost flicker. */
export function draw(c: CanvasRenderingContext2D, v: RaceView, t: number) {
  c.clearRect(0, 0, SIZE.w, SIZE.h);
  c.fillStyle = "#1f3b2a"; // verge
  c.fillRect(0, 0, SIZE.w, SIZE.h);
  c.fillStyle = "#2b2f3a"; // tarmac
  c.fillRect(LEFT, 0, ROAD_PX, SIZE.h);
  c.fillStyle = "#e8e8ee"; // road edges
  c.fillRect(LEFT - 4, 0, 4, SIZE.h);
  c.fillRect(LEFT + ROAD_PX, 0, 4, SIZE.h);
  // lane marks scroll with the distance driven
  c.fillStyle = "rgba(255,255,255,.55)";
  const period = 1.6;
  const off = (v.scroll % period) * UNIT_Y;
  for (let l = 1; l < LANES; l++)
    for (let y = -period * UNIT_Y; y < SIZE.h; y += period * UNIT_Y)
      c.fillRect(LEFT + l * UNIT_X - 2, y + off, 4, UNIT_Y * 0.8);

  for (const b of v.bolts) {
    const x = toX(b.x);
    const y = toY(b.y);
    c.fillStyle = "#35d0ff";
    c.beginPath();
    c.arc(x, y, 15, 0, Math.PI * 2);
    c.fill();
    c.fillStyle = "#0b1b2b";
    c.beginPath();
    c.moveTo(x + 3, y - 10);
    c.lineTo(x - 7, y + 2);
    c.lineTo(x - 1, y + 2);
    c.lineTo(x - 4, y + 11);
    c.lineTo(x + 7, y - 2);
    c.lineTo(x + 1, y - 2);
    c.closePath();
    c.fill();
  }
  for (const k of v.cars) car(c, toX(k.x), toY(k.y), TINTS[k.tint % TINTS.length]!);

  const px = toX(v.x);
  const py = toY(0);
  if (v.boosting) {
    c.fillStyle = Math.floor(t * 30) % 2 ? "#ffb347" : "#ff6b3d";
    c.beginPath();
    c.moveTo(px - 9, py + 30);
    c.lineTo(px, py + 62 + (Math.floor(t * 40) % 3) * 4);
    c.lineTo(px + 9, py + 30);
    c.fill();
  }
  const blink = v.invulnerable && Math.floor(t * 10) % 2 === 0;
  car(c, px, py, "#2ec4b6", blink ? 0.35 : 1);
}

export { laneX };
