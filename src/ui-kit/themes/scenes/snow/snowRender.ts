import { Spring, gustAt, turbulence, windForce, windSpeed, windTime } from "../forest/wind.ts";
import {
  CHIMNEY,
  DEPTH,
  LAKE_TOP,
  LAYERS,
  PINES_BASE,
  PINES_SPLIT,
  REST,
  SIZE,
  SKY_BOTTOM,
  focusFor,
  type Layout,
  type Mode,
} from "./config.ts";
import {
  TIERS,
  createGovernor,
  readHardware,
  startTier,
  type Tier,
} from "../storm/stormQuality.ts";
import {
  FLAKE_CELLS,
  auroraLevel,
  celestialBreath,
  flakeCounts,
  flakeWind,
  glintCount,
  glowFlicker,
  makeFlake,
  makeShooting,
  mulberry32,
  nextShootingIn,
  stepFlake,
  type Aurora,
  type Density,
  type Flake,
  type Shooting,
  type Wind,
  WIND_GAIN,
} from "./snow.ts";

export type Level = "subtle" | "full";

export interface SnowOptions {
  level: Level;
  quiet: boolean;
  snowfall: boolean;
  density: Density;
  wind: Wind;
  aurora: Aurora;
}

export interface Snow {
  update(o: SnowOptions): void;
  resize(): void;
  start(): void;
  stop(): void;
  destroy(): void;
}

interface Opts extends SnowOptions {
  canvas: HTMLCanvasElement;
  layout: Layout;
  mode: Mode;
  /** Site base; the pictures are under <base>themes/snow/. */
  base: string;
}

const MARGIN = 1.05; // the picture is a little larger than the screen so parallax never shows an edge
const PARALLAX = 0.016;
const GLINT_FRAMES = 6;
const SMOKE_CELLS = 4;
const BIRD_FRAMES = 6;

function loadImage(url: string): Promise<HTMLImageElement | null> {
  return new Promise((resolve) => {
    const img = new Image();
    img.onload = () => resolve(img);
    img.onerror = () => resolve(null);
    img.src = url;
  });
}

interface Glint {
  x: number;
  y: number;
  period: number;
  phase: number;
  size: number;
  sky: boolean;
}

interface Puff {
  age: number;
  life: number;
  cell: number;
  dx: number;
}

/**
 * The living Snow scene, drawn on one 2D canvas over the flat picture: slow clouds, drifting mist, a
 * shimmering lake, a candle flicker in the windows, chimney smoke, snow falling at three depths and
 * leaning with the wind, pines, a blossom branch and bushes that sway, snow drifting along the ground and
 * glints on the snow. Light has a breathing low sun and now and then birds; Dark has a dim aurora, a
 * glowing moon, twinkling stars and a rare shooting star. Returns null when the pictures cannot be loaded.
 */
export async function createSnow(o: Opts): Promise<Snow | null> {
  const ctx0 = o.canvas.getContext("2d", { alpha: false });
  if (!ctx0) return null;
  const ctx: CanvasRenderingContext2D = ctx0;
  const dir = `${o.base}themes/snow/${o.mode}/${o.layout}/`;
  const extra = `${o.base}themes/snow/extras/`;
  const names = LAYERS[o.mode];
  const [imgs, flakeImg, glintImg, smokeImg, birdImg, driftImg] = await Promise.all([
    Promise.all(names.map((n) => loadImage(`${dir}${n}.webp`))),
    loadImage(`${extra}flakes.webp`),
    loadImage(`${extra}glints.webp`),
    loadImage(`${extra}smoke.webp`),
    o.mode === "light" ? loadImage(`${extra}birds.webp`) : Promise.resolve(null),
    loadImage(`${extra}drift.webp`),
  ]);
  const pic = new Map<string, HTMLImageElement>();
  names.forEach((n, i) => {
    const im = imgs[i];
    if (im) pic.set(n, im);
  });
  if (!pic.get("plate")) return null;

  const { w: iw, h: ih } = SIZE[o.layout];
  const mode = o.mode;
  const rnd = mulberry32((Date.now() & 0xffff) + 31);
  let opts: SnowOptions = { ...o };
  let W = 1;
  let H = 1;
  let dpr = 1;
  let dw = 1;
  let dh = 1;
  let bx = 0;
  let by = 0;
  let raf = 0;
  let running = false;
  let last = -1;
  let destroyed = false;
  const par = { tx: 0, ty: 0, x: 0, y: 0 };
  let tier: Tier = startTier(readHardware());
  let unit = 1;
  const governor = createGovernor(() => TIERS[tier]!.fps || (opts.level === "full" ? 48 : 30));

  // Flakes in three depths.
  let flakes: Record<"far" | "mid" | "near", Flake[]> = { far: [], mid: [], near: [] };
  const setFlakes = () => {
    if (!opts.snowfall) {
      flakes = { far: [], mid: [], near: [] };
      return;
    }
    const want = flakeCounts(W * H, opts.density, opts.quiet, TIERS[tier]!.rain);
    for (const d of ["far", "mid", "near"] as const) {
      const list = flakes[d];
      while (list.length < want[d]) list.push(makeFlake(d, rnd));
      list.length = Math.min(list.length, want[d]);
    }
  };

  // Things that bend in the wind (snow and wind blow left to right).
  const pinesL = { main: new Spring(0.35, 0.18), wobble: new Spring(1.3, 0.14) };
  const pinesR = { main: new Spring(0.42, 0.18), wobble: new Spring(1.6, 0.14) };
  const branch = { main: new Spring(0.5, 0.16), wobble: new Spring(1.9, 0.12) };
  const bush = { main: new Spring(0.8, 0.2), wobble: new Spring(2.6, 0.14) };

  const glints: Glint[] = [];
  const puffs: Puff[] = [];
  let nextPuff = 0;
  let shooting: Shooting | null = null;
  let nextShoot = windTime() + 20 + rnd() * 30;
  let flock: { x: number; y: number; speed: number; t0: number } | null = null;
  let nextFlock = windTime() + 25 + rnd() * 40;
  let drift = 0;

  const onTilt = (e: DeviceOrientationEvent) => {
    if (e.gamma == null || e.beta == null) return;
    par.tx = Math.max(-1, Math.min(1, e.gamma / 25));
    par.ty = Math.max(-1, Math.min(1, (e.beta - 55) / 25));
  };
  const onPointer = (e: PointerEvent) => {
    par.tx = (e.clientX / Math.max(1, W / dpr)) * 2 - 1;
    par.ty = (e.clientY / Math.max(1, H / dpr)) * 2 - 1;
  };
  window.addEventListener("deviceorientation", onTilt);
  window.addEventListener("pointermove", onPointer, { passive: true });

  const makeGlints = () => {
    const want = Math.round(glintCount(W * H, opts.quiet, TIERS[tier]!.glass ? 1 : 0));
    const sky = mode === "dark" && !opts.quiet && TIERS[tier]!.glass > 0 ? 9 : 0;
    glints.length = 0;
    for (let i = 0; i < want + sky; i++) {
      const isSky = i >= want;
      glints.push({
        x: rnd(),
        y: isSky ? 0.03 + rnd() * SKY_BOTTOM[mode] * 0.8 : 0.72 + rnd() * 0.27,
        period: 1.6 + rnd() * 2.6,
        phase: rnd() * 6.28,
        size: isSky ? 7 + rnd() * 7 : 10 + rnd() * 14,
        sky: isSky,
      });
    }
  };

  const resize = () => {
    const vw = Math.max(1, o.canvas.clientWidth);
    const vh = Math.max(1, o.canvas.clientHeight);
    dpr =
      Math.min(window.devicePixelRatio || 1, 1.5, Math.sqrt(900000 / (vw * vh))) * TIERS[tier]!.dpr;
    unit = Math.max(0.85, Math.min(1.6, Math.min(vw, vh) / 600));
    W = o.canvas.width = Math.round(vw * dpr);
    H = o.canvas.height = Math.round(vh * dpr);
    const s = Math.max(W / iw, H / ih) * MARGIN;
    dw = iw * s;
    dh = ih * s;
    const focus = focusFor(o.layout, vw / vh);
    bx = -(dw - W) * focus.x;
    by = -(dh - H) * focus.y;
    governor.reset(performance.now());
    setFlakes();
    makeGlints();
  };
  resize();

  const full = () => opts.level === "full";
  const offX = (name: string) => bx + par.x * (DEPTH[name] ?? 0) * PARALLAX * dw;
  const offY = (name: string) => by + par.y * (DEPTH[name] ?? 0) * PARALLAX * dh;

  const layer = (name: string, alpha: number, dx = 0, dy = 0, add = false) => {
    const im = pic.get(name);
    if (!im || alpha <= 0.003) return;
    ctx.globalAlpha = Math.min(1, alpha);
    ctx.globalCompositeOperation = add ? "lighter" : "source-over";
    ctx.drawImage(im, offX(name) + dx, offY(name) + dy, dw, dh);
    ctx.globalCompositeOperation = "source-over";
  };

  const drawFlakes = (depth: "far" | "mid" | "near", dt: number, t: number, wind: number) => {
    const list = flakes[depth];
    if (!list.length || !flakeImg) return;
    const k = depth === "far" ? 0.8 : depth === "mid" ? 1 : 1.25;
    const cell = flakeImg.height; // square cells in a row
    for (const f of list) {
      stepFlake(f, dt, wind, t, rnd, depth);
      const s = f.size * dpr * unit * k * 0.8;
      const x = f.x * W;
      const y = f.y * H;
      ctx.globalAlpha = f.alpha * (opts.quiet ? 0.8 : 1);
      if (depth === "near") {
        ctx.save();
        ctx.translate(x, y);
        ctx.rotate(f.rot);
        ctx.drawImage(flakeImg, (f.cell % FLAKE_CELLS) * cell, 0, cell, cell, -s / 2, -s / 2, s, s);
        ctx.restore();
      } else
        ctx.drawImage(
          flakeImg,
          (f.cell % FLAKE_CELLS) * cell,
          0,
          cell,
          cell,
          x - s / 2,
          y - s / 2,
          s,
          s,
        );
    }
  };

  function frame(now: number) {
    if (!running || destroyed) return;
    raf = requestAnimationFrame(frame);
    const cap = 1000 / (TIERS[tier]!.fps || (full() ? 48 : 30));
    if (last >= 0 && now - last < cap - 1) return;
    const dt = last < 0 ? 0.016 : Math.min(0.1, (now - last) / 1000);
    last = now;
    if (governor.frame(now) && tier < 2) {
      tier = (tier + 1) as Tier;
      if (import.meta.env.DEV) (window as unknown as { __snowTier?: number }).__snowTier = tier;
      resize();
    }
    const t = windTime();

    const f = full() ? 1 : 0;
    par.x += (par.tx * f - par.x) * Math.min(1, dt * 3);
    par.y += (par.ty * f - par.y) * Math.min(1, dt * 3);

    const ws = windSpeed(t);
    const gain = WIND_GAIN[opts.wind];
    const wind = flakeWind(ws, opts.wind);
    const push = (force: number) => force * gain;
    pinesL.main.step(dt, push(windForce(t, 0.35, 0.3, 1, 0.01)));
    pinesL.wobble.step(dt, push(0.2 * turbulence(t, 3) * 0.012));
    pinesR.main.step(dt, push(windForce(t, 0.4, 0.5, 2, 0.012)));
    pinesR.wobble.step(dt, push(0.25 * turbulence(t, 4) * 0.014));
    branch.main.step(dt, push(windForce(t, 0.5, 0.2, 5, 0.014)));
    branch.wobble.step(dt, push(0.3 * turbulence(t, 7) * 0.014));
    bush.main.step(dt, push(windForce(t, 0.9, 0, 8, 0.02)));
    bush.wobble.step(dt, push(0.3 * turbulence(t, 9) * 0.02));

    ctx.globalCompositeOperation = "source-over";
    ctx.fillStyle = mode === "light" ? "#eaf0fb" : "#060b18";
    ctx.globalAlpha = 1;
    ctx.fillRect(0, 0, W, H);
    layer("plate", 1);

    const breathe = 1 + 0.05 * Math.sin(t * 0.21);
    layer("clouds-far", REST["clouds-far"]! * breathe, Math.sin(t * 0.05) * 0.006 * dw);
    if (mode === "dark") {
      layer(
        "aurora",
        auroraLevel(opts.aurora, t, opts.quiet),
        Math.sin(t * 0.07) * 0.01 * dw,
        0,
        true,
      );
      layer("moon-glow", REST["moon-glow"]! * celestialBreath(t), 0, 0, true);
    } else layer("sun-glow", REST["sun-glow"]! * celestialBreath(t), 0, 0, true);

    drawFlakes("far", dt, t, wind);
    layer(
      "clouds-near",
      REST["clouds-near"]! * breathe,
      Math.sin(t * 0.07 + 1) * 0.011 * dw + gustAt(t) * 0.004 * dw,
    );
    layer(
      "mist",
      REST.mist! * (0.9 + 0.1 * Math.sin(t * 0.4)),
      Math.sin(t * 0.09 + 2) * 0.03 * dw + ws * 0.006 * dw,
    );

    // Lake: strips that slide a little, the nearer ones more.
    const lake = pic.get("lake");
    if (lake) {
      const px = offX("lake");
      const py = offY("lake");
      const sy0 = Math.floor(ih * LAKE_TOP[mode]);
      const strips = TIERS[tier]!.strips;
      const sh = (ih - sy0) / strips;
      ctx.globalAlpha = 1;
      ctx.drawImage(lake, 0, 0, iw, sy0, px, py, dw, (dh * sy0) / ih);
      for (let i = 0; i < strips; i++) {
        const k = 0.4 + i / strips;
        const dx = Math.sin(t * 0.9 + i * 0.8) * 0.0028 * dw * k;
        ctx.drawImage(
          lake,
          0,
          sy0 + i * sh,
          iw,
          sh + 1,
          px + dx,
          py + ((sy0 + i * sh) / ih) * dh,
          dw,
          (sh / ih) * dh + 1,
        );
      }
    }
    layer("glow-warm", REST["glow-warm"]! * glowFlicker(t, opts.quiet), 0, 0, true);

    // Chimney smoke.
    if (smokeImg && TIERS[tier]!.leaves && !opts.quiet) {
      if (t > nextPuff && puffs.length < 7) {
        nextPuff = t + 1.1 + rnd() * 1.2;
        puffs.push({
          age: 0,
          life: 6 + rnd() * 3,
          cell: Math.floor(rnd() * SMOKE_CELLS),
          dx: (rnd() - 0.5) * 6,
        });
      }
      const cx = bx + CHIMNEY[mode].x * dw;
      const cy = by + CHIMNEY[mode].y * dh;
      const cell = smokeImg.height;
      for (let i = puffs.length - 1; i >= 0; i--) {
        const p = puffs[i]!;
        p.age += dt;
        if (p.age > p.life) {
          puffs.splice(i, 1);
          continue;
        }
        const k = p.age / p.life;
        const size = (16 + k * 46) * dpr * unit;
        const x =
          cx +
          p.dx * dpr +
          k * 70 * dpr * unit * (0.4 + ws * 0.5 * gain) +
          Math.sin(t + p.dx) * 3 * dpr;
        const y = cy - k * 120 * dpr * unit;
        ctx.globalAlpha = Math.min(1, k * 6) * (1 - k) * (mode === "light" ? 0.7 : 0.5);
        ctx.drawImage(
          smokeImg,
          p.cell * cell,
          0,
          cell,
          cell,
          x - size / 2,
          y - size / 2,
          size,
          size,
        );
      }
    } else puffs.length = 0;

    drawFlakes("mid", dt, t, wind);

    // Pines: two groups, each bends from its own foot.
    const pines = pic.get("pines");
    if (pines) {
      const base = PINES_BASE[mode];
      const split = PINES_SPLIT[mode] * iw;
      const px = offX("pines");
      const py = offY("pines") + dh * base;
      const half = (sx: number, sw: number, sp: typeof pinesL) => {
        ctx.save();
        ctx.translate(px + (sx / iw) * dw, py);
        ctx.transform(1, 0, sp.main.x + sp.wobble.x, 1, 0, 0);
        ctx.globalAlpha = 1;
        ctx.drawImage(pines, sx, 0, sw, ih, 0, -dh * base, (sw / iw) * dw, dh);
        ctx.restore();
      };
      half(0, split, pinesL);
      half(split, iw - split, pinesR);
    }
    // Branch: swings about the top-left corner.
    const br = pic.get("branch");
    if (br) {
      ctx.save();
      ctx.translate(offX("branch"), offY("branch"));
      ctx.rotate((branch.main.x + branch.wobble.x) * 0.6);
      ctx.globalAlpha = 1;
      ctx.drawImage(br, 0, 0, dw, dh);
      ctx.restore();
    }
    drawFlakes("near", dt, t, wind);

    // Snow blowing along the ground.
    if (driftImg && TIERS[tier]!.glass > 0) {
      drift =
        (drift + dt * (14 + ws * 26 * gain) * dpr * unit) %
        ((driftImg.width * (H * 0.2)) / driftImg.height);
      const h = H * 0.2;
      const w = (driftImg.width * h) / driftImg.height;
      ctx.globalAlpha = opts.quiet ? 0.18 : 0.3;
      for (let x = -drift; x < W; x += w) ctx.drawImage(driftImg, x, H - h * 1.05, w, h);
    }
    // Bushes in front: lean from the bottom.
    const bu = pic.get("bush-front");
    if (bu) {
      ctx.save();
      ctx.translate(offX("bush-front"), offY("bush-front") + dh);
      ctx.transform(1, 0, bush.main.x + bush.wobble.x, 1, 0, 0);
      ctx.globalAlpha = 1;
      ctx.drawImage(bu, 0, -dh, dw, dh);
      ctx.restore();
    }

    // Glints on the snow and (Dark) twinkling stars.
    if (glintImg && glints.length) {
      const cell = glintImg.height;
      for (const g of glints) {
        const ph = (t / g.period + g.phase) % 1;
        const a = Math.sin(ph * Math.PI);
        if (a < 0.08) continue;
        const frameIdx = Math.min(GLINT_FRAMES - 1, Math.floor((1 - a) * 2.2));
        const s = g.size * dpr * unit * (g.sky ? 1 : 1.1) * (0.6 + 0.5 * a);
        ctx.globalAlpha = a * (g.sky ? 0.8 : mode === "light" ? 0.7 : 0.9);
        ctx.globalCompositeOperation = "lighter";
        ctx.drawImage(
          glintImg,
          frameIdx * cell,
          0,
          cell,
          cell,
          g.x * W - s / 2,
          g.y * H - s / 2,
          s,
          s,
        );
      }
      ctx.globalCompositeOperation = "source-over";
    }

    // A rare shooting star across the sky.
    if (full() && TIERS[tier]!.leaves) {
      if (!shooting && t > nextShoot) {
        shooting = makeShooting(rnd, SKY_BOTTOM[mode], t);
        nextShoot = t + shooting.life + nextShootingIn(rnd, opts.quiet);
      }
      if (shooting) {
        const s = shooting;
        const k = (t - s.t0) / s.life;
        if (k > 1) shooting = null;
        else {
          const x = (s.x + s.vx * (t - s.t0)) * W;
          const y = (s.y + s.vy * (t - s.t0)) * H;
          const len = 0.11 * W;
          const dx = (s.vx / Math.hypot(s.vx, s.vy * (H / W))) * len;
          const dy = ((s.vy * (H / W)) / Math.hypot(s.vx, s.vy * (H / W))) * len;
          const g = ctx.createLinearGradient(x, y, x - dx, y - dy);
          g.addColorStop(0, "rgba(255,255,255,1)");
          g.addColorStop(1, "rgba(180,205,255,0)");
          ctx.globalCompositeOperation = "lighter";
          ctx.globalAlpha = Math.sin(k * Math.PI) * (mode === "dark" ? 0.9 : 0.45);
          ctx.strokeStyle = g;
          ctx.lineWidth = 1.6 * dpr * unit;
          ctx.lineCap = "round";
          ctx.beginPath();
          ctx.moveTo(x, y);
          ctx.lineTo(x - dx, y - dy);
          ctx.stroke();
          ctx.globalCompositeOperation = "source-over";
        }
      }
    }

    // A small flock of birds in Light, Full motion only.
    if (birdImg && full() && !opts.quiet && TIERS[tier]!.leaves) {
      if (!flock && t > nextFlock) {
        flock = { x: -0.1, y: 0.12 + rnd() * 0.22, speed: 0.035 + rnd() * 0.02, t0: t };
        nextFlock = t + 50 + rnd() * 60;
      }
      if (flock) {
        const x = flock.x + (t - flock.t0) * flock.speed;
        if (x > 1.12) flock = null;
        else {
          const cell = birdImg.height;
          const fr = Math.floor((t * 6) % BIRD_FRAMES);
          const s = 74 * dpr * unit;
          ctx.globalAlpha = 0.65;
          ctx.drawImage(
            birdImg,
            fr * cell,
            0,
            cell,
            cell,
            x * W - s / 2,
            (flock.y + Math.sin(t * 0.3) * 0.01) * H,
            s,
            s,
          );
        }
      }
    }
    ctx.globalAlpha = 1;
  }

  // Development only: lets the checking script start a shooting star on demand.
  if (import.meta.env.DEV)
    (window as unknown as { __snowShoot?: () => void }).__snowShoot = () => {
      nextShoot = windTime() - 1;
    };

  const api: Snow = {
    update(next) {
      opts = next;
      setFlakes();
      makeGlints();
    },
    resize,
    start() {
      if (running || destroyed) return;
      running = true;
      last = -1;
      raf = requestAnimationFrame(frame);
    },
    stop() {
      running = false;
      cancelAnimationFrame(raf);
    },
    destroy() {
      destroyed = true;
      api.stop();
      window.removeEventListener("deviceorientation", onTilt);
      window.removeEventListener("pointermove", onPointer);
      pic.clear();
    },
  };
  return api;
}
