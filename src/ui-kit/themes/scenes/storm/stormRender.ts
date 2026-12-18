import { Spring, gustAt, turbulence, windForce, windSpeed, windTime } from "../forest/wind.ts";
import {
  DEPTH,
  LAYERS,
  REST,
  SEA_TOP,
  SIZE,
  focusFor,
  type Layout,
  type LayerName,
} from "./config.ts";
import { TIERS, createGovernor, readHardware, startTier, type Tier } from "./stormQuality.ts";
import {
  FLASH_CAP,
  NEXT_PHASE,
  flashAt,
  makeBolt,
  makeDrops,
  makeStrike,
  mulberry32,
  nextStrikeIn,
  phaseDuration,
  rainCount,
  rainSlant,
  stepDrop,
  stormDim,
  strikeLength,
  type Lightning,
  type Phase,
  type RainLevel,
  type Segment,
  type Strike,
} from "./storm.ts";
import { stormBus } from "./stormBus.ts";

export type Level = "subtle" | "full";

export interface StormOptions {
  level: Level;
  quiet: boolean;
  rain: RainLevel;
  lightning: Lightning;
  glass: boolean;
}

export interface Storm {
  update(o: StormOptions): void;
  resize(): void;
  start(): void;
  stop(): void;
  destroy(): void;
}

interface Opts extends StormOptions {
  canvas: HTMLCanvasElement;
  layout: Layout;
  /** Site base; the pictures are under <base>themes/storm/. */
  base: string;
}

const MARGIN = 1.05; // the picture is a little larger than the screen so parallax never shows an edge
const PARALLAX = 0.016;

function loadImage(url: string): Promise<HTMLImageElement | null> {
  return new Promise((resolve) => {
    const img = new Image();
    img.onload = () => resolve(img);
    img.onerror = () => resolve(null);
    img.src = url;
  });
}

interface GlassDrop {
  x: number;
  y: number;
  size: number;
  cell: number;
  /** Seconds until it moves / stops again, and whether it is running. */
  until: number;
  running: boolean;
  speed: number;
}

interface Leaf {
  x: number;
  y: number;
  vx: number;
  rot: number;
  spin: number;
  size: number;
  cell: number;
  phase: number;
}

/**
 * The living Thunderstorm, drawn on one 2D canvas over the flat picture: slow clouds with parallax, mist,
 * a rippling sea, spray, a tree and grass bending in the wind, rain at three depths, and lightning that
 * lights the clouds and the ground by fading in the "lit" twins of their pictures. Storms go through
 * phases (brewing, peak, passing). Returns null when the pictures cannot be loaded or there is no 2D canvas.
 */
export async function createStorm(o: Opts): Promise<Storm | null> {
  const ctx0 = o.canvas.getContext("2d", { alpha: false });
  if (!ctx0) return null;
  const ctx: CanvasRenderingContext2D = ctx0;
  const dir = `${o.base}themes/storm/${o.layout}/`;
  const extra = `${o.base}themes/storm/extras/`;
  const [imgs, dropImg, leafImg] = await Promise.all([
    Promise.all(LAYERS.map((n) => loadImage(`${dir}${n}.webp`))),
    loadImage(`${extra}droplets.webp`),
    loadImage(`${extra}debris.webp`),
  ]);
  const pic = new Map<LayerName, HTMLImageElement>();
  LAYERS.forEach((n, i) => {
    const im = imgs[i];
    if (im) pic.set(n, im);
  });
  if (!pic.get("plate")) return null;

  const { w: iw, h: ih } = SIZE[o.layout];
  const rnd = mulberry32((Date.now() & 0xffff) + 11);
  let opts: StormOptions = { ...o };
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
  // Quality: starts by the hardware, steps down by itself when frames are missed.
  let tier: Tier = startTier(readHardware());
  let unit = 1; // sizes of streaks, drops and leaves follow the screen
  const governor = createGovernor(() => TIERS[tier]!.fps || (opts.level === "full" ? 48 : 30));

  // Storm phases.
  // Each visit starts somewhere in the storm: gathering, at its height or fading.
  const first = rnd();
  let phase: Phase = first < 0.4 ? "brewing" : first < 0.8 ? "peak" : "passing";
  const t0 = windTime();
  let phaseEnd = t0 + phaseDuration(phase, rnd) * 0.6;
  let nextAt = t0 + 3 + rnd() * 4;
  let strike: Strike | null = null;
  let strikeStart = 0;
  let bolt: Segment[] = [];
  let boltTop = { x: 0, y: 0, h: 0 };
  let flash = 0;
  let uiFlash = -1;

  // Rain.
  let drops = makeDrops(1, rnd);
  let dropCount = 0;
  const setRain = () => {
    const n = Math.max(
      8,
      Math.round(rainCount(W * H, opts.rain, phase, opts.quiet) * TIERS[tier]!.rain),
    );
    if (Math.abs(n - dropCount) > Math.max(4, dropCount * 0.1)) {
      dropCount = n;
      drops = makeDrops(n, rnd);
    }
  };

  // Things that bend in the wind (the wind blows right to left here).
  const tree = { main: new Spring(0.4, 0.16), wobble: new Spring(1.5, 0.12) };
  const grass = { main: new Spring(0.9, 0.2), wobble: new Spring(2.8, 0.14) };

  const glassDrops: GlassDrop[] = [];
  const leaves: Leaf[] = [];
  let nextLeaf = t0 + 8 + rnd() * 10;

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
    dropCount = 0;
    setRain();
  };
  resize();

  const layer = (name: LayerName, alpha: number, dx = 0, dy = 0) => {
    const im = pic.get(name);
    if (!im || alpha <= 0.003) return;
    const d = DEPTH[name] ?? 0;
    ctx.globalAlpha = Math.min(1, alpha);
    ctx.drawImage(
      im,
      bx + par.x * d * PARALLAX * dw + dx,
      by + par.y * d * PARALLAX * dh + dy,
      dw,
      dh,
    );
  };

  const full = () => opts.level === "full";

  function startStrike(t: number) {
    const mode = opts.lightning === "full" ? "full" : "soft";
    strike = makeStrike(rnd, phase, mode, opts.quiet);
    strikeStart = t;
    bolt = [];
    if (strike.bolt) {
      const top = { x: strike.x * W, y: H * (0.08 + rnd() * 0.06), h: H * (0.42 + rnd() * 0.12) };
      boltTop = top;
      bolt = makeBolt(rnd, 0, 0, (rnd() - 0.5) * 0.35, 1);
    }
    stormBus.emit({ distance: strike.dist, power: strike.power });
    nextAt = t + strikeLength(strike) + nextStrikeIn(phase, rnd, opts.quiet);
  }

  function drawBolt(alpha: number) {
    if (!bolt.length || alpha <= 0.02) return;
    const { x, y, h } = boltTop;
    ctx.save();
    ctx.globalCompositeOperation = "lighter";
    ctx.lineCap = "round";
    const pass = (width: number, color: string, a: number) => {
      ctx.strokeStyle = color;
      ctx.globalAlpha = Math.min(1, a * alpha);
      for (const s of bolt) {
        ctx.lineWidth = Math.max(0.6, width * s.w * dpr * unit);
        ctx.beginPath();
        ctx.moveTo(x + s.x1 * h, y + s.y1 * h);
        ctx.lineTo(x + s.x2 * h, y + s.y2 * h);
        ctx.stroke();
      }
    };
    pass(16, "rgb(98 127 159)", 0.2);
    pass(6, "rgb(150 172 214)", 0.4);
    pass(2.4, "rgb(236 242 255)", 1);
    ctx.restore();
  }

  const glassStep = (dt: number, t: number) => {
    const want = opts.glass ? Math.round((full() ? 12 : 8) * TIERS[tier]!.glass) : 0;
    while (glassDrops.length < want)
      glassDrops.push({
        x: rnd() * W,
        y: rnd() * H * 0.9,
        size: (16 + rnd() * 20) * dpr * unit,
        cell: Math.floor(rnd() * 6),
        until: t + rnd() * 3,
        running: false,
        speed: (30 + rnd() * 60) * dpr,
      });
    glassDrops.length = Math.min(glassDrops.length, want);
    for (const g of glassDrops) {
      if (t > g.until) {
        g.running = !g.running;
        g.until = t + (g.running ? 0.4 + rnd() * 1 : 1.5 + rnd() * 4);
      }
      if (g.running) g.y += g.speed * dt;
      if (g.y > H + g.size) {
        g.y = -g.size;
        g.x = rnd() * W;
        g.cell = Math.floor(rnd() * 6);
      }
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
      if (import.meta.env.DEV) (window as unknown as { __stormTier?: number }).__stormTier = tier;
      resize();
    }
    const t = windTime();

    // Phases and lightning.
    if (t > phaseEnd) {
      phase = NEXT_PHASE[phase];
      phaseEnd = t + phaseDuration(phase, rnd);
      dropCount = 0;
    }
    if (opts.lightning !== "off" && !strike && t >= nextAt) startStrike(t);
    flash = 0;
    if (strike) {
      const s = t - strikeStart;
      if (s > strikeLength(strike)) strike = null;
      else if (opts.lightning !== "off") {
        const cap2 = FLASH_CAP[opts.lightning === "full" ? "full" : "soft"];
        flash = flashAt(strike, s) * cap2 * stormDim(opts.quiet).flash * (1 - strike.dist * 0.3);
      }
    }
    if (opts.lightning === "off" && strike) strike = null;
    setRain();

    // Parallax follows the tilt only in Full.
    const f = full() ? 1 : 0;
    par.x += (par.tx * f - par.x) * Math.min(1, dt * 3);
    par.y += (par.ty * f - par.y) * Math.min(1, dt * 3);

    const ws = windSpeed(t);
    const slant = rainSlant(ws);
    const wind = -1;
    tree.main.step(dt, wind * windForce(t, 0.4, 0.4, 1, 0.012));
    tree.wobble.step(dt, wind * 0.25 * turbulence(t, 3) * 0.02);
    grass.main.step(dt, wind * windForce(t, 0.9, 0, 5, 0.03));
    grass.wobble.step(dt, wind * 0.3 * turbulence(t, 7) * 0.03);

    // Picture.
    ctx.globalCompositeOperation = "source-over";
    ctx.fillStyle = "#080b10";
    ctx.globalAlpha = 1;
    ctx.fillRect(0, 0, W, H);
    layer("plate", 1);
    layer("plate-lit", flash * 0.85);
    const breathe = 1 + 0.06 * Math.sin(t * 0.21);
    const farX = Math.sin(t * 0.05) * 0.006 * dw;
    layer("clouds-far", (REST["clouds-far"] ?? 1) * breathe, farX);
    layer("clouds-far-lit", flash, farX);
    layer(
      "fog-far",
      (REST["fog-far"] ?? 1) * (0.9 + 0.1 * Math.sin(t * 0.4)),
      Math.sin(t * 0.09) * 0.03 * dw,
    );
    drawBolt(Math.min(1, flash * 2.4) * (0.85 + 0.15 * Math.sin(t * 90)));
    const nearX = Math.sin(t * 0.07 + 1) * 0.011 * dw - gustAt(t) * 0.004 * dw;
    layer("clouds-near", (REST["clouds-near"] ?? 1) * breathe, nearX);
    layer("clouds-near-lit", flash, nearX);

    // Sea: strips that slide a little, the nearer ones more.
    const sea = pic.get("sea");
    if (sea) {
      const d = DEPTH.sea ?? 0;
      const px = bx + par.x * d * PARALLAX * dw;
      const py = by + par.y * d * PARALLAX * dh;
      const sy0 = Math.floor(ih * SEA_TOP);
      const strips = TIERS[tier]!.strips;
      const sh = (ih - sy0) / strips;
      ctx.globalAlpha = 1;
      ctx.drawImage(sea, 0, 0, iw, sy0, px, py, dw, (dh * sy0) / ih);
      for (let i = 0; i < strips; i++) {
        const k = 0.4 + i / strips;
        const dx = Math.sin(t * 1.15 + i * 0.7) * 0.0035 * dw * k * (0.8 + ws * 0.25);
        ctx.drawImage(
          sea,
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
    const surge = 0.5 + 0.5 * Math.sin(t * 0.9) * Math.sin(t * 0.37 + 1);
    layer("spray", (REST.spray ?? 1) * (0.7 + 0.5 * surge), 0, Math.sin(t * 0.9) * 0.002 * dh);
    layer(
      "fog-near",
      (REST["fog-near"] ?? 1) * (0.9 + 0.1 * Math.sin(t * 0.3) + gustAt(t) * 0.12),
      Math.sin(t * 0.13 + 2) * 0.05 * dw - ws * 0.01 * dw,
    );

    // Far and middle rain, behind the tree and the grass.
    const dim = stormDim(opts.quiet).rain;
    const streaks = (list: typeof drops.far, width: number, alpha: number) => {
      ctx.lineWidth = width * dpr * unit;
      ctx.strokeStyle = "rgb(176 192 214)";
      ctx.globalAlpha = alpha * dim;
      ctx.beginPath();
      const asp = H / W;
      for (const d of list) {
        stepDrop(d, dt, slant, asp, rnd);
        const x = d.x * W;
        const y = d.y * H;
        ctx.moveTo(x, y);
        ctx.lineTo(x - slant * d.len * H, y - d.len * H);
      }
      ctx.stroke();
    };
    ctx.lineCap = "round";
    streaks(drops.far, 0.8, 0.42);
    streaks(drops.mid, 1.1, 0.5);

    // Tree: swings about its trunk on the left edge.
    const tp = pic.get("tree-left");
    if (tp) {
      const d = DEPTH["tree-left"] ?? 0;
      const ang = tree.main.x + tree.wobble.x;
      const pxx = bx + par.x * d * PARALLAX * dw;
      const pyy = by + par.y * d * PARALLAX * dh;
      ctx.save();
      ctx.translate(pxx, pyy + dh * 0.62);
      ctx.rotate(ang);
      ctx.globalAlpha = 1;
      ctx.drawImage(tp, 0, -dh * 0.62, dw, dh);
      ctx.restore();
    }
    // Grass: leans over from its roots at the bottom.
    const gp = pic.get("grass-left");
    if (gp) {
      const d = DEPTH["grass-left"] ?? 0;
      const shear = grass.main.x + grass.wobble.x;
      const pxx = bx + par.x * d * PARALLAX * dw;
      const pyy = by + par.y * d * PARALLAX * dh;
      ctx.save();
      ctx.translate(pxx, pyy + dh);
      ctx.transform(1, 0, shear, 1, 0, 0);
      ctx.globalAlpha = 1;
      ctx.drawImage(gp, 0, -dh, dw, dh);
      ctx.restore();
    }
    // Blown leaves (Full).
    if (full() && TIERS[tier]!.leaves && leafImg && t > nextLeaf && leaves.length < 2) {
      nextLeaf = t + 10 + rnd() * 18;
      leaves.push({
        x: W * 1.1,
        y: H * (0.25 + rnd() * 0.5),
        vx: -(0.2 + rnd() * 0.25) * W * (0.8 + ws * 0.4),
        rot: rnd() * 6,
        spin: (rnd() - 0.5) * 5,
        size: (34 + rnd() * 30) * dpr * unit,
        cell: Math.floor(rnd() * 4),
        phase: rnd() * 6,
      });
    }
    for (let i = leaves.length - 1; i >= 0; i--) {
      const l = leaves[i]!;
      l.x += l.vx * dt;
      l.rot += l.spin * dt;
      const y = l.y + Math.sin(t * 2 + l.phase) * 0.03 * H;
      if (l.x < -l.size) {
        leaves.splice(i, 1);
        continue;
      }
      if (leafImg) {
        ctx.save();
        ctx.translate(l.x, y);
        ctx.rotate(l.rot);
        ctx.globalAlpha = 0.9;
        ctx.drawImage(leafImg, l.cell * 160, 0, 160, 160, -l.size / 2, -l.size / 2, l.size, l.size);
        ctx.restore();
      }
    }
    // Near rain, in front of everything.
    streaks(drops.near, 1.4, 0.55);

    // Drops running down the glass.
    if (dropImg && opts.glass) {
      glassStep(dt, t);
      ctx.globalAlpha = 0.5;
      for (const g of glassDrops)
        ctx.drawImage(dropImg, g.cell * 192, 0, 192, 192, g.x, g.y, g.size, g.size);
    } else glassDrops.length = 0;
    ctx.globalAlpha = 1;

    // Cards catch a little of the light: a few steps only, so the page is not restyled every frame.
    const q = Math.round(flash * 8) / 8;
    if (q !== uiFlash) {
      uiFlash = q;
      document.documentElement.style.setProperty("--lv-storm-flash", String(q));
    }
  }

  // Development only: lets the checking script start a strike on demand.
  if (import.meta.env.DEV)
    (window as unknown as { __stormStrike?: () => void }).__stormStrike = () => {
      phase = "peak";
      do startStrike(windTime());
      while (!strike?.bolt);
    };

  const api: Storm = {
    update(next) {
      const wasOff = opts.lightning === "off";
      opts = next;
      if (wasOff && opts.lightning !== "off") nextAt = windTime() + 4 + rnd() * 4;
      dropCount = 0;
      setRain();
    },
    resize,
    start() {
      if (running || destroyed) return;
      running = true;
      last = -1;
      stormBus.setLive(true);
      raf = requestAnimationFrame(frame);
    },
    stop() {
      running = false;
      cancelAnimationFrame(raf);
      stormBus.setLive(false);
    },
    destroy() {
      destroyed = true;
      api.stop();
      window.removeEventListener("deviceorientation", onTilt);
      window.removeEventListener("pointermove", onPointer);
      document.documentElement.style.removeProperty("--lv-storm-flash");
      pic.clear();
    },
  };
  return api;
}
