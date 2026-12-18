import { flightPath } from "../forest/buttonFx.ts";

/**
 * Thunderstorm buttons react to a press while background motion is on: two rings spread out like a
 * raindrop landing in a puddle, a main button also throws a few sparks (real physics: thrown, then
 * gravity and air drag) and a small water crown splashes at the finger. A main button also shows an
 * electric arc at both ends for a moment (CSS, driven by data-arc). Nothing flashes faster than
 * about twice a second, and nothing runs when Animation is Off.
 *
 * The sparks and the crown use pictures from public/themes/storm/extras (sparks.webp, crown.webp)
 * once they exist; until a picture has loaded (or if it is missing) a plain glow dot is drawn instead.
 */
export const SPARK_COUNT = 8;
export const SPARKS_CELLS = 10; // sparks.webp: 10 sprites in one row
export const CROWN_FRAMES = 6; // crown.webp: 6 frames of 192 px in one row
const SPARK = 22; // px a spark is drawn at
const CROWN = 84; // px the crown is drawn at

let sprites: { sparks: boolean; crown: boolean } | null = null;

/** Finds out once which pictures are really there, so a missing picture never shows as a blank. */
function probe(base: string) {
  if (sprites) return sprites;
  sprites = { sparks: false, crown: false };
  if (typeof Image === "undefined") return sprites;
  for (const k of ["sparks", "crown"] as const) {
    const img = new Image();
    img.onload = () => {
      if (sprites) sprites[k] = img.naturalWidth > 0;
    };
    img.src = `${base}themes/storm/extras/${k}.webp`;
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
  return el.getAttribute("data-theme") === "storm" && m !== null && m !== "off";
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

/** Two thin rings that spread out and fade, a little apart in time. */
export function ripples(x: number, y: number, size = 132) {
  for (let i = 0; i < 2; i++) {
    const ring = layer(x, y, size, {
      borderRadius: "50%",
      border: "1.5px solid rgb(198 214 234 / 0.75)",
      boxShadow: "0 0 10px rgb(157 184 218 / 0.35)",
    });
    play(
      ring,
      [
        { transform: "scale(0.12)", opacity: 0.9 },
        { transform: "scale(1)", opacity: 0 },
      ],
      { duration: 700 + i * 120, delay: i * 130, easing: "cubic-bezier(0.2, 0.7, 0.3, 1)" },
    );
  }
}

function sparks(x: number, y: number, base: string) {
  const have = probe(base);
  for (let i = 0; i < SPARK_COUNT; i++) {
    const a = -Math.PI / 2 + (Math.random() - 0.5) * 3.0;
    const sp = 380 + Math.random() * 320;
    const path = flightPath(
      { vx: Math.cos(a) * sp, vy: Math.sin(a) * sp, spin: (Math.random() - 0.5) * 8 },
      () => 0,
      12,
      0.04,
      900,
      1.6,
    );
    const k = Math.floor(Math.random() * SPARKS_CELLS);
    const el = layer(
      x,
      y,
      SPARK,
      have.sparks
        ? {
            backgroundImage: `url(${base}themes/storm/extras/sparks.webp)`,
            backgroundSize: `${SPARK * SPARKS_CELLS}px ${SPARK}px`,
            backgroundPosition: `${-k * SPARK}px 0`,
          }
        : {
            borderRadius: "50%",
            background:
              "radial-gradient(circle, #fff 0 18%, rgb(198 214 234 / 0.85) 30%, transparent 70%)",
          },
    );
    play(
      el,
      path.map((p, j) => ({
        transform: `translate(${p.x.toFixed(1)}px, ${p.y.toFixed(1)}px) rotate(${p.r.toFixed(2)}rad) scale(${(1 - j / (path.length * 1.6)).toFixed(2)})`,
        opacity:
          j < path.length * 0.5
            ? 1
            : Math.max(0, 1 - (j - path.length * 0.5) / (path.length * 0.5)),
      })),
      { duration: path.length * 40, easing: "linear" },
    );
  }
}

/** A small water crown at the finger, played frame by frame. Only with the picture. */
function crown(x: number, y: number, base: string) {
  if (!probe(base).crown) return;
  const el = layer(x, y, CROWN, {
    backgroundImage: `url(${base}themes/storm/extras/crown.webp)`,
    backgroundSize: `${CROWN * CROWN_FRAMES}px ${CROWN}px`,
    backgroundRepeat: "no-repeat",
    opacity: "0.85",
  });
  play(
    el,
    Array.from({ length: CROWN_FRAMES }, (_, i) => ({
      backgroundPosition: `${-i * CROWN}px 0`,
      offset: i / (CROWN_FRAMES - 1),
    })),
    { duration: 520, easing: `steps(${CROWN_FRAMES}, jump-none)` },
  );
}

/** Listens for presses on buttons while Storm motion is on. Returns a function that stops. */
export function installStormButtonFx(base: string): () => void {
  probe(base);
  const on = (e: PointerEvent) => {
    if (!motionOn()) return;
    const btn = (e.target as Element | null)?.closest?.(
      ".lv-btn-primary, .lv-btn-secondary",
    ) as HTMLElement | null;
    if (!btn || (btn as HTMLButtonElement).disabled) return;
    // the rings grow with the button, so a wide desktop button does not get a tiny ring
    const reach = Math.max(96, Math.min(240, btn.getBoundingClientRect().width * 0.8));
    ripples(e.clientX, e.clientY, btn.classList.contains("lv-btn-primary") ? reach * 1.2 : reach);
    if (!btn.classList.contains("lv-btn-primary")) return;
    btn.setAttribute("data-arc", "");
    window.setTimeout(() => btn.removeAttribute("data-arc"), 1000);
    sparks(e.clientX, e.clientY, base);
    crown(e.clientX, e.clientY, base);
  };
  document.addEventListener("pointerdown", on, { passive: true });
  return () => document.removeEventListener("pointerdown", on);
}
