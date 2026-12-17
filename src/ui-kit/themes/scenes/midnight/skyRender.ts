/**
 * Draws the Midnight sky on a 2D canvas: stars in three depths, up to three aurora ribbons and the
 * odd shooting star. Needs a real canvas, so it is not run by the unit tests (see vite.config.ts);
 * the numbers it draws from are in sky.ts, which is.
 *
 * Cost: stars are a few hundred 1 px dots; the aurora is drawn on a buffer one eighth the size and
 * stretched up, which also blurs it for free. Frames are capped (24 Calm, 40 Full), it stops when the
 * tab is hidden, and a still sky draws once.
 */
import {
  RIBBONS,
  makeStars,
  makeStreak,
  mulberry32,
  nextShootingIn,
  ribbonStrength,
  ribbonY,
  skyDim,
  starAlpha,
  starCount,
  type Star,
  type Streak,
} from "./sky.ts";

export interface SkyOptions {
  canvas: HTMLCanvasElement;
  /** false draws one still frame and stops. */
  animate: boolean;
  level: "subtle" | "full";
  quiet: boolean;
  aurora: boolean;
  shooting: boolean;
}

export interface Sky {
  start(): void;
  stop(): void;
  resize(): void;
  destroy(): void;
  update(patch: Partial<Omit<SkyOptions, "canvas">>): void;
}

const TINT = ["255,255,255", "190,215,255", "255,228,190"] as const;
const SCALE = 8;

export function createSky(initial: SkyOptions): Sky | null {
  const { canvas } = initial;
  const ctx = canvas.getContext("2d");
  if (!ctx) return null;
  const buf = document.createElement("canvas");
  const bctx = buf.getContext("2d");
  if (!bctx) return null;

  const o = { ...initial };
  let w = 1;
  let h = 1;
  let dpr = 1;
  let stars: Star[] = [];
  let raf = 0;
  let last = 0;
  let t0 = performance.now();
  let tiltX = 0;
  let tiltY = 0;
  let aimX = 0;
  let aimY = 0;
  let streak: Streak | null = null;
  const rnd = mulberry32(Date.now() & 0xffff);
  let nextStreakAt = nextShootingIn(rnd);

  function build() {
    const r = canvas.getBoundingClientRect();
    dpr = Math.min(window.devicePixelRatio || 1, 2);
    w = Math.max(1, Math.round(r.width));
    h = Math.max(1, Math.round(r.height));
    canvas.width = Math.round(w * dpr);
    canvas.height = Math.round(h * dpr);
    buf.width = Math.max(8, Math.round(w / SCALE));
    buf.height = Math.max(8, Math.round(h / SCALE));
    stars = makeStars(starCount(w, h, false));
  }

  function drawAurora(t: number, strength: number) {
    bctx!.clearRect(0, 0, buf.width, buf.height);
    if (strength <= 0.01) return;
    bctx!.globalCompositeOperation = "lighter";
    const cols = buf.width;
    for (const r of RIBBONS) {
      for (let i = 0; i < cols; i++) {
        const u = i / (cols - 1);
        const a = r.alpha * strength * ribbonStrength(r, u, t);
        if (a < 0.004) continue;
        const cy = ribbonY(r, u, t) * buf.height;
        const half = r.h * buf.height;
        const g = bctx!.createLinearGradient(0, cy - half, 0, cy + half * 0.55);
        const c = `hsla(${r.hue + 14 * Math.sin(u * 4 + t * 0.1)},80%,62%,`;
        g.addColorStop(0, c + "0)");
        g.addColorStop(0.55, c + a.toFixed(3) + ")");
        g.addColorStop(1, c + "0)");
        bctx!.fillStyle = g;
        bctx!.fillRect(i, cy - half, 1.2, half * 1.55);
      }
    }
    bctx!.globalCompositeOperation = "source-over";
  }

  function frame(now: number) {
    const t = (now - t0) / 1000;
    const dim = skyDim(o.quiet);
    ctx!.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx!.clearRect(0, 0, w, h);
    if (o.aurora) {
      drawAurora(t, dim.aurora * (o.level === "full" ? 1 : 0.7));
      ctx!.imageSmoothingEnabled = true;
      ctx!.imageSmoothingQuality = "high";
      ctx!.drawImage(buf, 0, 0, w, h);
    }
    tiltX += (aimX - tiltX) * 0.06;
    tiltY += (aimY - tiltY) * 0.06;
    const shown = Math.round(stars.length * dim.stars);
    for (let i = 0; i < shown; i++) {
      const s = stars[i]!;
      const move = o.animate && o.level === "full" ? (s.z + 1) * 5 : 0;
      const x = s.x * w + tiltX * move;
      const y = s.y * h + tiltY * move;
      const a = starAlpha(s, t, !o.animate) * dim.stars;
      ctx!.fillStyle = `rgba(${TINT[s.tint]},${a.toFixed(3)})`;
      ctx!.beginPath();
      ctx!.arc(x, y, s.r, 0, Math.PI * 2);
      ctx!.fill();
      if (s.z === 2) {
        // The brightest stars get a faint cross.
        ctx!.strokeStyle = `rgba(${TINT[s.tint]},${(a * 0.28).toFixed(3)})`;
        ctx!.lineWidth = 0.6;
        ctx!.beginPath();
        ctx!.moveTo(x - s.r * 3.2, y);
        ctx!.lineTo(x + s.r * 3.2, y);
        ctx!.moveTo(x, y - s.r * 3.2);
        ctx!.lineTo(x, y + s.r * 3.2);
        ctx!.stroke();
      }
    }
    if (o.animate && o.shooting && !o.quiet) {
      if (!streak && t > nextStreakAt) streak = makeStreak(rnd);
      if (streak) {
        const dt = Math.max(0, Math.min(0.1, (now - last) / 1000));
        streak.x += streak.dx * streak.speed * dt;
        streak.y += streak.dy * streak.speed * dt * (w / h);
        streak.life -= dt;
        const fade = Math.max(0, Math.min(1, streak.life / 0.7));
        const hx = streak.x * w;
        const hy = streak.y * h;
        const len = 0.16 * w;
        const g = ctx!.createLinearGradient(hx, hy, hx - streak.dx * len, hy - streak.dy * len);
        g.addColorStop(0, `rgba(255,255,255,${(0.9 * fade).toFixed(3)})`);
        g.addColorStop(1, "rgba(255,255,255,0)");
        ctx!.strokeStyle = g;
        ctx!.lineWidth = 1.4;
        ctx!.beginPath();
        ctx!.moveTo(hx, hy);
        ctx!.lineTo(hx - streak.dx * len, hy - streak.dy * len);
        ctx!.stroke();
        if (streak.life <= 0) {
          streak = null;
          nextStreakAt = t + nextShootingIn(rnd);
        }
      }
    }
  }

  function loop(now: number) {
    raf = requestAnimationFrame(loop);
    const gap = 1000 / (o.level === "full" ? 40 : 24);
    if (now - last < gap) return;
    frame(now);
    last = now;
  }

  const onTilt = (e: DeviceOrientationEvent) => {
    if (e.gamma == null || e.beta == null) return;
    aimX = Math.max(-1, Math.min(1, e.gamma / 25));
    aimY = Math.max(-1, Math.min(1, (e.beta - 45) / 25));
  };
  const onPointer = (e: PointerEvent) => {
    aimX = (e.clientX / Math.max(1, window.innerWidth)) * 2 - 1;
    aimY = (e.clientY / Math.max(1, window.innerHeight)) * 2 - 1;
  };

  function attach() {
    window.addEventListener("deviceorientation", onTilt);
    window.addEventListener("pointermove", onPointer, { passive: true });
  }
  function detach() {
    window.removeEventListener("deviceorientation", onTilt);
    window.removeEventListener("pointermove", onPointer);
  }

  build();
  frame(performance.now());

  return {
    start() {
      if (!o.animate || raf) return;
      last = performance.now();
      raf = requestAnimationFrame(loop);
      attach();
    },
    stop() {
      if (raf) cancelAnimationFrame(raf);
      raf = 0;
      detach();
    },
    resize() {
      build();
      frame(performance.now());
    },
    destroy() {
      this.stop();
    },
    update(patch) {
      const wasAnimating = o.animate;
      Object.assign(o, patch);
      if (!o.animate && wasAnimating) {
        this.stop();
        t0 = performance.now();
        streak = null;
      }
      if (o.animate && !wasAnimating && !document.hidden) this.start();
      if (!raf) frame(performance.now());
    },
  };
}
