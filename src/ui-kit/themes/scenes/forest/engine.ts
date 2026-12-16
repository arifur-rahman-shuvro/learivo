import { CONFIG, FOCUS_Y, SIZE, folderFor, type Bender, type Layout, type Mode } from "./config.ts";
import {
  FRAG_GLOW,
  FRAG_LAYER,
  FRAG_RAYS,
  FRAG_SPECK,
  FRAG_SPRITE,
  FRAG_WATER,
  VERT,
  VERT_SPECK,
  VERT_SPRITE,
  tune,
} from "./shaders.ts";
import { Spring, turbulence, windForce, windSpeed, windTime } from "./wind.ts";

export type Level = "subtle" | "full";

export interface Engine {
  setLevel(level: Level): void;
  setQuiet(quiet: boolean): void;
  resize(): void;
  start(): void;
  stop(): void;
  destroy(): void;
}

interface Opts {
  canvas: HTMLCanvasElement;
  mode: Mode;
  /** Which set of pictures: phone (portrait), tablet (3:4 portrait) or wide (landscape). */
  layout: Layout;
  level: Level;
  quiet: boolean;
  /** Site base; the pictures are under <base>themes/forest/. */
  base: string;
  onLost: () => void;
}

/** Points across and down the mesh every layer is drawn on, per layout. */
const MESH: Record<Layout, [number, number]> = {
  phone: [24, 42],
  wide: [42, 24],
  tablet: [30, 40],
};
const MARGIN = 1.05; // layers are a little larger than the screen so parallax never shows an edge

type Prog = {
  p: WebGLProgram;
  u: Record<string, WebGLUniformLocation | null>;
};

function compile(gl: WebGLRenderingContext, vs: string, fs: string, names: string[]): Prog | null {
  const make = (type: number, src: string) => {
    const s = gl.createShader(type);
    if (!s) return null;
    gl.shaderSource(s, src);
    gl.compileShader(s);
    return gl.getShaderParameter(s, gl.COMPILE_STATUS) ? s : null;
  };
  const v = make(gl.VERTEX_SHADER, vs);
  const f = make(gl.FRAGMENT_SHADER, fs);
  const p = gl.createProgram();
  if (!v || !f || !p) return null;
  gl.attachShader(p, v);
  gl.attachShader(p, f);
  gl.linkProgram(p);
  if (!gl.getProgramParameter(p, gl.LINK_STATUS)) return null;
  const u: Prog["u"] = {};
  for (const n of names) u[n] = gl.getUniformLocation(p, n);
  return { p, u };
}

function loadImage(url: string): Promise<HTMLImageElement | null> {
  return new Promise((resolve) => {
    const img = new Image();
    img.onload = () => resolve(img);
    img.onerror = () => resolve(null);
    img.src = url;
  });
}

interface Speck {
  x: number;
  y: number;
  vx: number;
  vy: number;
  phase: number;
  rate: number;
}

/**
 * The living Forest picture, drawn with WebGL. Each layer of the picture is its own transparent
 * texture on a grid of points; branches and plants bend (a lever moved by springs pushed by the
 * shared wind), clouds and mist slide, the water ripples towards you, the waterfall runs, the sun
 * breathes, and fireflies or pollen drift on the same wind. Returns null if WebGL is missing.
 */
export async function createEngine(o: Opts): Promise<Engine | null> {
  const gl = o.canvas.getContext("webgl", {
    alpha: true,
    premultipliedAlpha: true,
    antialias: false,
    powerPreference: "default",
  });
  if (!gl) return null;
  const cfg = CONFIG[o.layout][o.mode];
  const size = SIZE[o.layout];
  const [COLS, ROWS] = MESH[o.layout];
  const T = (src: string) => tune(src, size.w / size.h);

  const layer = compile(gl, T(VERT), T(FRAG_LAYER), [
    "uT",
    "uAnchor",
    "uReach",
    "uKind",
    "uBend",
    "uBend2",
    "uTime",
    "uTex",
    "uAlpha",
    "uScroll",
    "uMirror",
    "uFlutter",
  ]);
  const water = compile(gl, T(VERT), T(FRAG_WATER), [
    "uT",
    "uAnchor",
    "uReach",
    "uKind",
    "uBend",
    "uBend2",
    "uTime",
    "uTex",
    "uAlpha",
    "uRipple",
    "uGlint",
    "uTint",
    "uFall",
  ]);
  const glow = compile(gl, T(VERT), T(FRAG_GLOW), [
    "uT",
    "uAnchor",
    "uReach",
    "uKind",
    "uBend",
    "uBend2",
    "uTime",
    "uAlpha",
    "uAt",
    "uRadius",
    "uColor",
  ]);
  const rays = compile(gl, T(VERT), T(FRAG_RAYS), [
    "uT",
    "uAnchor",
    "uReach",
    "uKind",
    "uBend",
    "uBend2",
    "uTime",
    "uTex",
    "uAlpha",
    "uOrigin",
    "uAngle",
  ]);
  const speck = compile(gl, T(VERT_SPECK), T(FRAG_SPECK), ["uT", "uSize", "uColor"]);
  const sprite = compile(gl, T(VERT_SPRITE), T(FRAG_SPRITE), [
    "uT",
    "uPos",
    "uH",
    "uAspect",
    "uRot",
    "uFlip",
    "uFrame",
    "uTex",
    "uAlpha",
  ]);
  if (!layer || !water || !glow || !rays || !speck || !sprite) return null;

  const dir = `${o.base}themes/forest/${folderFor(o.layout, o.mode)}/`;
  const names = [
    "plate",
    "clouds",
    "fog-far",
    "fog-near",
    "river",
    "rays",
    ...cfg.benders.map((b) => b.file),
  ];
  const extra = `${o.base}themes/forest/extras/`;
  const [images, birdImg, flyImg] = await Promise.all([
    Promise.all(names.map((n) => loadImage(`${dir}${n}.webp`))),
    loadImage(`${extra}birds.webp`),
    o.mode === "light" ? loadImage(`${extra}butterflies.webp`) : Promise.resolve(null),
  ]);
  if (!images[0]) return null; // no plate, nothing to draw

  gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true);
  const tex = new Map<string, WebGLTexture>();
  const all: [string, HTMLImageElement | null][] = [
    ...names.map((n, i): [string, HTMLImageElement | null] => [n, images[i] ?? null]),
    ["birds", birdImg],
    ["butterflies", flyImg],
  ];
  all.forEach(([n, img]) => {
    if (!img) return;
    const t = gl.createTexture();
    if (!t) return;
    gl.bindTexture(gl.TEXTURE_2D, t);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, img);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    tex.set(n, t);
  });

  // One grid of points over the picture, shared by every layer.
  const verts: number[] = [];
  for (let j = 0; j <= ROWS; j++) for (let i = 0; i <= COLS; i++) verts.push(i / COLS, j / ROWS);
  const idx: number[] = [];
  for (let j = 0; j < ROWS; j++) {
    for (let i = 0; i < COLS; i++) {
      const a = j * (COLS + 1) + i;
      idx.push(a, a + 1, a + COLS + 1, a + 1, a + COLS + 2, a + COLS + 1);
    }
  }
  const vbo = gl.createBuffer();
  const ibo = gl.createBuffer();
  gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(verts), gl.STATIC_DRAW);
  gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, ibo);
  gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, new Uint16Array(idx), gl.STATIC_DRAW);

  const specks: Speck[] = Array.from({ length: cfg.specks.count }, (_, i) => ({
    x: (i * 0.6180339) % 1,
    y: 0.5 + ((i * 0.7548776) % 1) * 0.42,
    vx: 0,
    vy: 0,
    phase: i * 2.399,
    rate: 0.6 + ((i * 0.3183) % 1) * 1.4,
  }));
  const speckData = new Float32Array(specks.length * 3);
  const sbo = gl.createBuffer();

  // Springs: one pair per bendable layer (main swing and a faster, smaller wobble).
  const springs = cfg.benders.map((b: Bender) => ({
    main: new Spring(b.freq, b.damping),
    wobble: new Spring(b.freq * 3.4, 0.14),
  }));

  // Creatures: birds cross the sky now and then, butterflies wander over the flowers by day.
  const cornerBuf = gl.createBuffer();
  gl.bindBuffer(gl.ARRAY_BUFFER, cornerBuf);
  gl.bufferData(
    gl.ARRAY_BUFFER,
    new Float32Array([0, 0, 1, 0, 0, 1, 1, 0, 1, 1, 0, 1]),
    gl.STATIC_DRAW,
  );
  interface Bird {
    x: number;
    y: number;
    dir: number;
    speed: number;
    phase: number;
    born: number;
  }
  const birds: Bird[] = [];
  let nextBird = windTime() + 5;
  const drawSprite = (
    name: string,
    x: number,
    y: number,
    h: number,
    frame: number,
    flip: boolean,
    rot: number,
    alpha: number,
  ) => {
    if (!tex.has(name)) return;
    gl.useProgram(sprite.p);
    const T = transform(0.5);
    gl.uniform4f(sprite.u.uT!, T[0], T[1], T[2], T[3]);
    gl.uniform2f(sprite.u.uPos!, x, y);
    gl.uniform1f(sprite.u.uH!, h);
    gl.uniform1f(sprite.u.uAspect!, 256 / 341);
    gl.uniform1f(sprite.u.uRot!, rot);
    gl.uniform1f(sprite.u.uFlip!, flip ? 1 : 0);
    gl.uniform1f(sprite.u.uFrame!, frame);
    gl.uniform1f(sprite.u.uAlpha!, alpha);
    gl.uniform1i(sprite.u.uTex!, 0);
    bindTex(name);
    gl.bindBuffer(gl.ARRAY_BUFFER, cornerBuf);
    const loc = gl.getAttribLocation(sprite.p, "aC");
    gl.enableVertexAttribArray(loc);
    gl.vertexAttribPointer(loc, 2, gl.FLOAT, false, 0, 0);
    gl.drawArrays(gl.TRIANGLES, 0, 6);
    gl.disableVertexAttribArray(loc);
  };

  let level = o.level;
  let quiet = o.quiet;
  let vw = 1;
  let vh = 1;
  let dpr = 1;
  let raf = 0;
  let running = false;
  let last = -1;
  let destroyed = false;
  // Parallax: where the phone is tilted (or the pointer is), smoothed.
  const par = { tx: 0, ty: 0, x: 0, y: 0 };

  const onTilt = (e: DeviceOrientationEvent) => {
    if (e.gamma == null || e.beta == null) return;
    par.tx = Math.max(-1, Math.min(1, e.gamma / 25));
    par.ty = Math.max(-1, Math.min(1, (e.beta - 55) / 25));
  };
  const onPointer = (e: PointerEvent) => {
    par.tx = (e.clientX / Math.max(1, vw)) * 2 - 1;
    par.ty = (e.clientY / Math.max(1, vh)) * 2 - 1;
  };
  window.addEventListener("deviceorientation", onTilt);
  window.addEventListener("pointermove", onPointer, { passive: true });

  const resize = () => {
    vw = Math.max(1, o.canvas.clientWidth);
    vh = Math.max(1, o.canvas.clientHeight);
    // Sharp enough for the 756 px (phone) and 1344 px (wide) pictures, and never more than about 0.9 million pixels to fill.
    dpr = Math.min(window.devicePixelRatio || 1, 1.5, Math.sqrt(900000 / (vw * vh)));
    o.canvas.width = Math.round(vw * dpr);
    o.canvas.height = Math.round(vh * dpr);
    gl.viewport(0, 0, o.canvas.width, o.canvas.height);
  };

  const transform = (depth: number): [number, number, number, number] => {
    const s = Math.max(vw / size.w, vh / size.h) * MARGIN;
    const w = size.w * s;
    const h = size.h * s;
    const amp = level === "full" ? 0.012 : 0;
    const ox = -par.x * depth * amp * vw;
    const oy = -par.y * depth * amp * vh * 0.6;
    const left = (vw - w) / 2 + ox;
    const top = (vh - h) * FOCUS_Y[o.mode] + oy;
    return [(w / vw) * 2, (h / vh) * 2, (left / vw) * 2 - 1, 1 - (top / vh) * 2];
  };

  const bindMesh = (p: Prog) => {
    const loc = gl.getAttribLocation(p.p, "aUv");
    gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
    gl.enableVertexAttribArray(loc);
    gl.vertexAttribPointer(loc, 2, gl.FLOAT, false, 0, 0);
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, ibo);
  };
  const common = (p: Prog, depth: number, t: number, kind = 0, b?: Bender, bend = 0, bend2 = 0) => {
    const T = transform(depth);
    gl.uniform4f(p.u.uT!, T[0], T[1], T[2], T[3]);
    gl.uniform1f(p.u.uKind!, kind);
    gl.uniform2f(p.u.uAnchor!, b?.anchor[0] ?? 0, b?.anchor[1] ?? 0);
    gl.uniform1f(p.u.uReach!, b?.reach ?? 1);
    gl.uniform1f(p.u.uBend!, bend);
    gl.uniform1f(p.u.uBend2!, bend2);
    gl.uniform1f(p.u.uTime!, t);
  };
  const bindTex = (name: string) => {
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, tex.get(name) ?? null);
  };
  const draw = () => gl.drawElements(gl.TRIANGLES, idx.length, gl.UNSIGNED_SHORT, 0);

  const drawLayer = (
    name: string,
    depth: number,
    t: number,
    alpha: number,
    opt: {
      scroll?: number;
      mirror?: boolean;
      flutter?: number;
      b?: Bender;
      bend?: number;
      bend2?: number;
    } = {},
  ) => {
    if (!tex.has(name)) return;
    gl.useProgram(layer.p);
    bindMesh(layer);
    common(
      layer,
      depth,
      t,
      opt.b ? (opt.b.kind === "branch" ? 1 : 2) : 0,
      opt.b,
      opt.bend,
      opt.bend2,
    );
    gl.uniform1i(layer.u.uTex!, 0);
    gl.uniform1f(layer.u.uAlpha!, alpha);
    gl.uniform1f(layer.u.uScroll!, opt.scroll ?? 0);
    gl.uniform1f(layer.u.uMirror!, opt.mirror ? 1 : 0);
    gl.uniform1f(layer.u.uFlutter!, opt.flutter ?? 0);
    bindTex(name);
    draw();
  };

  const frame = (now: number) => {
    if (!running || destroyed) return;
    raf = requestAnimationFrame(frame);
    const dt = last < 0 ? 0.016 : Math.min(0.05, Math.max(0, (now - last) / 1000));
    last = now;
    const t = windTime();
    const amp = (level === "full" ? 1 : 0.6) * (quiet ? 0.5 : 1);
    par.x += (par.tx - par.x) * Math.min(1, dt * 3);
    par.y += (par.ty - par.y) * Math.min(1, dt * 3);

    gl.clearColor(0, 0, 0, 0);
    gl.clear(gl.COLOR_BUFFER_BIT);
    gl.enable(gl.BLEND);
    gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);

    drawLayer("plate", 0.05, t, 1);
    drawLayer("clouds", cfg.clouds.depth, t, cfg.clouds.opacity, {
      mirror: true,
      scroll: t * cfg.clouds.speed * amp * 1.6,
    });
    drawLayer(
      "fog-far",
      cfg.fogFar.depth,
      t,
      cfg.fogFar.opacity * (0.92 + 0.08 * Math.sin(t * 0.21)),
      {
        mirror: true,
        scroll: cfg.fogFar.sway * Math.sin(t * 0.09) * amp * 1.6,
      },
    );

    // the sun's glow breathes; a gust makes it flicker through the leaves
    gl.useProgram(glow.p);
    bindMesh(glow);
    common(glow, 0.05, t);
    gl.uniform2f(glow.u.uAt!, cfg.sun.at[0], cfg.sun.at[1]);
    gl.uniform1f(glow.u.uRadius!, cfg.sun.radius);
    gl.uniform3f(glow.u.uColor!, ...cfg.sun.color);
    gl.uniform1f(
      glow.u.uAlpha!,
      cfg.sun.strength *
        (0.75 + 0.25 * Math.sin(t * 0.5) + 0.1 * turbulence(t, 9)) *
        (quiet ? 0.6 : 1),
    );
    draw();

    // birds
    if (level === "full" && !quiet) {
      if (t > nextBird && birds.length < 2 && tex.has("birds")) {
        const dir = Math.random() < 0.5 ? 1 : -1;
        const speed =
          cfg.birds.speed[0] + Math.random() * (cfg.birds.speed[1] - cfg.birds.speed[0]);
        birds.push({
          x: dir > 0 ? -0.08 : 1.08,
          y: cfg.birds.y[0] + Math.random() * (cfg.birds.y[1] - cfg.birds.y[0]),
          dir,
          speed,
          phase: Math.random() * 6,
          born: t,
        });
        nextBird = t + 14 + Math.random() * 22;
        // The sound follows the picture: a call is heard as the bird crosses.
        window.dispatchEvent(
          new CustomEvent("lv:bird", { detail: { dir, seconds: 1.16 / speed } }),
        );
      }
      for (let i = birds.length - 1; i >= 0; i--) {
        const b = birds[i]!;
        b.x += (b.dir * b.speed + 0.012 * cfg.kx * (windSpeed(t) - 0.5)) * dt;
        const bob = Math.sin((t - b.born) * 1.7 + b.phase) * 0.012;
        const flap = Math.floor(t * 7 + b.phase) % 4;
        drawSprite(
          "birds",
          b.x,
          b.y + bob,
          cfg.birds.size,
          flap,
          b.dir < 0,
          -b.dir * Math.cos((t - b.born) * 1.7 + b.phase) * 0.12,
          0.92,
        );
        if (b.x < -0.12 || b.x > 1.12) birds.splice(i, 1);
      }
    } else if (birds.length) birds.length = 0;

    if (cfg.rays && tex.has("rays")) {
      gl.useProgram(rays.p);
      bindMesh(rays);
      common(rays, 0.1, t);
      gl.uniform1i(rays.u.uTex!, 0);
      gl.uniform2f(rays.u.uOrigin!, ...cfg.rays.origin);
      gl.uniform1f(rays.u.uAngle!, 0.03 * Math.sin(t * 0.13) + 0.015 * Math.sin(t * 0.31 + 1));
      gl.uniform1f(
        rays.u.uAlpha!,
        cfg.rays.opacity * (0.7 + 0.3 * Math.sin(t * 0.37 + 2)) * (quiet ? 0.6 : 1),
      );
      bindTex("rays");
      draw();
    }

    if (tex.has("river")) {
      gl.useProgram(water.p);
      bindMesh(water);
      common(water, cfg.river.depth, t);
      gl.uniform1i(water.u.uTex!, 0);
      gl.uniform1f(water.u.uAlpha!, 1);
      gl.uniform1f(water.u.uRipple!, cfg.river.ripple * (quiet ? 0.6 : 1));
      gl.uniform1f(water.u.uGlint!, cfg.river.glint * (quiet ? 0.5 : 1));
      gl.uniform3f(water.u.uTint!, ...cfg.river.tint);
      const f = cfg.fall ?? [0, 0, 0, 0];
      gl.uniform4f(water.u.uFall!, f[0], f[1], f[2], f[3]);
      bindTex("river");
      draw();
    }

    // mist rolling in two directions over the water
    drawLayer("fog-near", cfg.fogNear.depth, t, cfg.fogNear.opacity, {
      mirror: true,
      scroll: t * cfg.fogNear.speed * amp * 1.6,
    });
    if (level === "full") {
      drawLayer("fog-near", cfg.fogNear.depth + 0.1, t, cfg.fogNear.opacity * 0.4, {
        mirror: true,
        scroll: 0.37 - t * cfg.fogNear.speed * 0.7,
      });
    }

    // butterflies (day only)
    if (level === "full" && !quiet && tex.has("butterflies")) {
      cfg.flies.forEach((f, i) => {
        const tt = t * 0.35 + i * 3.1;
        const x =
          f.c[0] +
          f.rx * Math.sin(tt * 0.7 + i) +
          0.04 * cfg.kx * Math.sin(tt * 3.1) +
          0.02 * cfg.kx * (windSpeed(t) - 0.5);
        const y = f.c[1] + f.ry * Math.sin(tt * 1.1 + 2 * i) + 0.02 * Math.sin(tt * 4.3);
        const vx = f.rx * 0.7 * Math.cos(tt * 0.7 + i);
        drawSprite(
          "butterflies",
          x,
          y,
          cfg.flySize,
          Math.floor(t * 9 + i * 2) % 4,
          vx < 0,
          0.18 * Math.sin(tt * 2.3),
          0.95,
        );
      });
    }

    // fireflies / pollen
    if (level === "full" && !quiet) {
      const wv = windSpeed(t);
      for (let i = 0; i < specks.length; i++) {
        const s = specks[i]!;
        s.vx += ((turbulence(t * 0.6, i) * 0.012 + 0.004 * wv) * cfg.kx - s.vx * 0.4) * dt * 6;
        s.vy += (turbulence(t * 0.5 + 7, i + 31) * 0.01 - s.vy * 0.4) * dt * 6;
        s.x += s.vx * dt;
        s.y += s.vy * dt;
        if (s.x > 1.05) s.x = -0.05;
        if (s.x < -0.05) s.x = 1.05;
        if (s.y < 0.42) s.vy += 0.01;
        if (s.y > 0.95) s.vy -= 0.01;
        const blink = cfg.specks.blink
          ? Math.max(0, Math.sin(t * s.rate + s.phase)) ** 3
          : 0.5 + 0.3 * Math.sin(t * s.rate + s.phase);
        speckData[i * 3] = s.x;
        speckData[i * 3 + 1] = s.y;
        speckData[i * 3 + 2] = blink;
      }
      gl.useProgram(speck.p);
      const T = transform(0.6);
      gl.uniform4f(speck.u.uT!, T[0], T[1], T[2], T[3]);
      gl.uniform1f(speck.u.uSize!, cfg.specks.size * dpr * (vw > 600 ? 1.5 : 1));
      gl.uniform3f(speck.u.uColor!, ...cfg.specks.color);
      gl.bindBuffer(gl.ARRAY_BUFFER, sbo);
      gl.bufferData(gl.ARRAY_BUFFER, speckData, gl.DYNAMIC_DRAW);
      const loc = gl.getAttribLocation(speck.p, "aP");
      gl.enableVertexAttribArray(loc);
      gl.vertexAttribPointer(loc, 3, gl.FLOAT, false, 0, 0);
      gl.drawArrays(gl.POINTS, 0, specks.length);
      gl.disableVertexAttribArray(loc);
    }

    // branches and plants: the wind pushes, springs swing
    const wv = windSpeed(t);
    cfg.benders.forEach((b, i) => {
      const sp = springs[i]!;
      const wob = windForce(t, b.freq * 3.4, b.delay, i + 20, 1) * 0.35 * turbulence(t * 1.3, i);
      sp.main.step(dt, windForce(t, b.freq, b.delay, i, 1));
      sp.wobble.step(dt, wob);
      drawLayer(b.file, b.depth, t, 1, {
        b,
        bend: sp.main.x * b.sway * amp,
        bend2: sp.wobble.x * b.sway * amp * 0.5,
        flutter: 0.0011 * wv * amp * cfg.kx,
      });
    });
  };

  resize();

  const onLost = (e: Event) => {
    e.preventDefault();
    running = false;
    cancelAnimationFrame(raf);
    o.onLost();
  };
  o.canvas.addEventListener("webglcontextlost", onLost);

  return {
    setLevel: (l) => {
      level = l;
    },
    setQuiet: (q) => {
      quiet = q;
    },
    resize,
    start: () => {
      if (running || destroyed) return;
      running = true;
      last = -1;
      raf = requestAnimationFrame(frame);
    },
    stop: () => {
      running = false;
      cancelAnimationFrame(raf);
    },
    destroy: () => {
      destroyed = true;
      running = false;
      cancelAnimationFrame(raf);
      window.removeEventListener("deviceorientation", onTilt);
      window.removeEventListener("pointermove", onPointer);
      o.canvas.removeEventListener("webglcontextlost", onLost);
      gl.getExtension("WEBGL_lose_context")?.loseContext();
    },
  };
}
