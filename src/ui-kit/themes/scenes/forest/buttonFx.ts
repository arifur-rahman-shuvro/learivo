import { gustAt } from "./wind.ts";

/**
 * Forest buttons come alive when background motion is on: pressing a main button makes the vines
 * at its ends sprout (CSS, driven by data-bloom) and sends a few leaves flying out of the press.
 * The leaves are real physics: they are thrown, then gravity, air drag, the same wind that bends the
 * branches and a spin act on them; each path is sampled into keyframes and played by the browser.
 */
export const BURST_LEAVES = 10; // pictures in public/themes/forest/extras/burst.webp (5 x 2 of 96 px)
const SHOW = 26; // px each leaf is drawn at

interface Leaf {
  vx: number;
  vy: number;
  spin: number;
}

/** Path of one leaf: positions every `dt` seconds for `n` steps, starting at the origin. */
export function flightPath(
  leaf: Leaf,
  windAt: (t: number) => number,
  steps = 18,
  dt = 0.05,
  gravity = 700,
  drag = 3.2,
): { x: number; y: number; r: number }[] {
  const out: { x: number; y: number; r: number }[] = [];
  let x = 0;
  let y = 0;
  let vx = leaf.vx;
  let vy = leaf.vy;
  for (let i = 0; i <= steps; i++) {
    out.push({ x, y, r: leaf.spin * i * dt });
    // light things slow down fast in air and settle at a gentle fall speed
    vx += (windAt(i * dt) * 60 - drag * vx) * dt;
    vy += (gravity - drag * vy) * dt;
    x += vx * dt;
    y += vy * dt;
  }
  return out;
}

function motionOn(): boolean {
  const m = document.documentElement.getAttribute("data-motion");
  return (
    document.documentElement.getAttribute("data-theme") === "forest" && m !== null && m !== "off"
  );
}

function burst(x: number, y: number, base: string) {
  const t0 = performance.now() / 1000;
  const count = 7;
  for (let i = 0; i < count; i++) {
    const a = -Math.PI / 2 + (Math.random() - 0.5) * 2.4;
    const sp = 420 + Math.random() * 260;
    const path = flightPath(
      { vx: Math.cos(a) * sp, vy: Math.sin(a) * sp, spin: (Math.random() - 0.5) * 14 },
      (t) => 0.4 + gustAt(t0 + t) * 1.4,
    );
    const el = document.createElement("span");
    const k = Math.floor(Math.random() * BURST_LEAVES);
    Object.assign(el.style, {
      position: "fixed",
      left: `${x - SHOW / 2}px`,
      top: `${y - SHOW / 2}px`,
      width: `${SHOW}px`,
      height: `${SHOW}px`,
      pointerEvents: "none",
      zIndex: "2147483000",
      backgroundImage: `url(${base}themes/forest/extras/burst.webp)`,
      backgroundSize: `${SHOW * 5}px ${SHOW * 2}px`,
      backgroundPosition: `${-(k % 5) * SHOW}px ${-Math.floor(k / 5) * SHOW}px`,
      willChange: "transform, opacity",
    });
    el.setAttribute("aria-hidden", "true");
    document.body.appendChild(el);
    const frames = path.map((p, j) => ({
      transform: `translate(${p.x.toFixed(1)}px, ${p.y.toFixed(1)}px) rotate(${p.r.toFixed(2)}rad) scale(${(0.5 + 0.5 * Math.min(1, j / 3)).toFixed(2)})`,
      opacity:
        j < path.length * 0.6 ? 1 : Math.max(0, 1 - (j - path.length * 0.6) / (path.length * 0.4)),
    }));
    const anim = el.animate(frames, {
      duration: path.length * 50,
      easing: "linear",
      fill: "forwards",
    });
    anim.onfinish = () => el.remove();
    anim.oncancel = () => el.remove();
  }
}

/** Listens for presses on main buttons while Forest motion is on. Returns a function that stops. */
export function installButtonFx(base: string): () => void {
  const on = (e: PointerEvent) => {
    if (!motionOn()) return;
    const btn = (e.target as Element | null)?.closest?.(".lv-btn-primary") as HTMLElement | null;
    if (!btn || (btn as HTMLButtonElement).disabled) return;
    btn.setAttribute("data-bloom", "");
    window.setTimeout(() => btn.removeAttribute("data-bloom"), 1300);
    burst(e.clientX, e.clientY, base);
  };
  document.addEventListener("pointerdown", on, { passive: true });
  return () => document.removeEventListener("pointerdown", on);
}
