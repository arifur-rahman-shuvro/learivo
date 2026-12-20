import { flightPath } from "../forest/buttonFx.ts";

/**
 * Snow buttons react to a press while background motion is on: a ring of frost grows out from the
 * finger, a main button also throws eight snow crystals and ice shards (real physics: thrown, then
 * gravity and air drag) and a cold glint sweeps across it (CSS, driven by data-frost). Nothing
 * flashes, and nothing runs when Animation is Off or Frost effects are off.
 *
 * The pictures are public/themes/snow/extras/burst.webp (10 sprites in a row of 64 px cells) and
 * ring.webp (6 frames of 192 px in a row). Until a picture has loaded (or if it is missing) a plain
 * soft dot and a thin ring are drawn instead.
 */
export const BURST_COUNT = 8;
export const BURST_CELLS = 10;
export const RING_FRAMES = 6;
const BURST = 26; // px a crystal is drawn at
const RING = 150; // px the frost ring is drawn at

let sprites: { burst: boolean; ring: boolean } | null = null;

/** Finds out once which pictures are really there, so a missing picture never shows as a blank. */
function probe(base: string) {
  if (sprites) return sprites;
  sprites = { burst: false, ring: false };
  if (typeof Image === "undefined") return sprites;
  for (const k of ["burst", "ring"] as const) {
    const img = new Image();
    img.onload = () => {
      if (sprites) sprites[k] = img.naturalWidth > 0;
    };
    img.src = `${base}themes/snow/extras/${k}.webp`;
  }
  return sprites;
}

/** Test hook: forget what probe() found. */
export function resetProbe() {
  sprites = null;
}

function motionOn(): boolean {
  const el = document.documentElement;
  const m = el.getAttribute("data-motion");
  return (
    el.getAttribute("data-theme") === "snow" &&
    m !== null &&
    m !== "off" &&
    el.getAttribute("data-snow-frost") !== "off"
  );
}

function layer(x: number, y: number, size: number, css: Partial<CSSStyleDeclaration>) {
  const el = document.createElement("span");
  Object.assign(el.style, {
    position: "fixed",
    left: `${x - size / 2}px`,
    top: `${y - size / 2}px`,
    width: `${size}px`,
    height: `${size}px`,
    pointerEvents: "none",
    zIndex: "2147483000",
    willChange: "transform, opacity",
    ...css,
  });
  el.setAttribute("aria-hidden", "true");
  document.body.appendChild(el);
  return el;
}

function play(el: HTMLElement, frames: Keyframe[], options: KeyframeAnimationOptions) {
  const anim = el.animate(frames, { fill: "forwards", ...options });
  anim.onfinish = () => el.remove();
  anim.oncancel = () => el.remove();
}

/** A ring of frost that grows from the finger, played frame by frame; a thin soft ring until the picture is there. */
export function frostRing(x: number, y: number, base: string, size = RING) {
  if (probe(base).ring) {
    const el = layer(x, y, size, {
      backgroundImage: `url(${base}themes/snow/extras/ring.webp)`,
      backgroundSize: `${size * RING_FRAMES}px ${size}px`,
      backgroundRepeat: "no-repeat",
      opacity: "0.9",
    });
    play(
      el,
      Array.from({ length: RING_FRAMES }, (_, i) => ({
        backgroundPosition: `${-i * size}px 0`,
        offset: i / (RING_FRAMES - 1),
      })),
      { duration: 640, easing: `steps(${RING_FRAMES}, jump-none)` },
    );
    return;
  }
  const ring = layer(x, y, size, {
    borderRadius: "50%",
    border: "1.5px solid rgb(214 228 250 / 0.8)",
    boxShadow: "0 0 10px rgb(190 214 250 / 0.4)",
  });
  play(
    ring,
    [
      { transform: "scale(0.12)", opacity: 0.9 },
      { transform: "scale(1)", opacity: 0 },
    ],
    { duration: 700, easing: "cubic-bezier(0.2, 0.7, 0.3, 1)" },
  );
}

function burst(x: number, y: number, base: string) {
  const have = probe(base);
  for (let i = 0; i < BURST_COUNT; i++) {
    const a = -Math.PI / 2 + (Math.random() - 0.5) * 3.0;
    const sp = 300 + Math.random() * 280;
    // snow is light: a little gravity and a lot of air drag
    const path = flightPath(
      { vx: Math.cos(a) * sp, vy: Math.sin(a) * sp, spin: (Math.random() - 0.5) * 7 },
      () => 0,
      14,
      0.05,
      420,
      2.4,
    );
    const k = Math.floor(Math.random() * BURST_CELLS);
    const el = layer(
      x,
      y,
      BURST,
      have.burst
        ? {
            backgroundImage: `url(${base}themes/snow/extras/burst.webp)`,
            backgroundSize: `${BURST * BURST_CELLS}px ${BURST}px`,
            backgroundPosition: `${-k * BURST}px 0`,
          }
        : {
            borderRadius: "50%",
            background:
              "radial-gradient(circle, #fff 0 20%, rgb(214 228 250 / 0.85) 40%, transparent 70%)",
          },
    );
    play(
      el,
      path.map((p, j) => ({
        transform: `translate(${p.x.toFixed(1)}px, ${p.y.toFixed(1)}px) rotate(${p.r.toFixed(2)}rad) scale(${(1 - j / (path.length * 1.8)).toFixed(2)})`,
        opacity:
          j < path.length * 0.5
            ? 1
            : Math.max(0, 1 - (j - path.length * 0.5) / (path.length * 0.5)),
      })),
      { duration: path.length * 50, easing: "linear" },
    );
  }
}

/** Listens for presses on buttons while Snow motion and Frost effects are on. Returns a function that stops. */
export function installSnowButtonFx(base: string): () => void {
  probe(base);
  const on = (e: PointerEvent) => {
    if (!motionOn()) return;
    const btn = (e.target as Element | null)?.closest?.(
      ".lv-btn-primary, .lv-btn-secondary",
    ) as HTMLElement | null;
    if (!btn || (btn as HTMLButtonElement).disabled) return;
    const reach = Math.max(110, Math.min(260, btn.getBoundingClientRect().width * 0.8));
    const primary = btn.classList.contains("lv-btn-primary");
    frostRing(e.clientX, e.clientY, base, primary ? reach * 1.2 : reach);
    if (!primary) return;
    btn.setAttribute("data-frost", "");
    window.setTimeout(() => btn.removeAttribute("data-frost"), 900);
    burst(e.clientX, e.clientY, base);
  };
  document.addEventListener("pointerdown", on, { passive: true });
  return () => document.removeEventListener("pointerdown", on);
}
