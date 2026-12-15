import { useEffect, useRef } from "react";
import { rng } from "../geometry.ts";
import { windTime } from "../forest/wind.ts";
import { spawn, step, type Leaf } from "./physics.ts";
import { ATLAS_LEAVES, atlasSprites, loadLeafAtlas } from "./atlas.ts";
import { LEAF_COLORS, LEAF_KINDS, SPRITE_SIZE, buildSprites } from "./sprites.ts";

/** True when motion should be off: the student switched the motion or the leaves off. */
function motionOff(): boolean {
  return (
    document.documentElement.getAttribute("data-leaves") === "off" ||
    document.documentElement.getAttribute("data-motion") === "off"
  );
}

/**
 * Leaves drifting down over the app (Forest theme). A canvas that ignores touches, hidden from
 * screen readers, stopped when the tab is hidden, and off by default.
 * Few and small, so they never get in the way of reading.
 */
export function FallingLeaves({ mode }: { mode: "light" | "dark" }) {
  const ref = useRef<HTMLCanvasElement>(null);

  useEffect(() => {
    const canvas = ref.current;
    const g = canvas?.getContext("2d");
    if (!canvas || !g) return;
    // Drawn leaves at first; the owner's leaf pictures replace them as soon as they have loaded.
    let sprites = buildSprites(mode);
    let kinds = LEAF_KINDS;
    let colors: number = LEAF_COLORS[mode].length;
    let gone = false;
    const rand = rng(2024);
    let raf = 0;
    let running = false;
    let leaves: Leaf[] = [];
    let w = 0;
    let h = 0;
    let last = 0;

    const resize = () => {
      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      w = window.innerWidth;
      h = window.innerHeight;
      canvas.width = Math.round(w * dpr);
      canvas.height = Math.round(h * dpr);
      g.setTransform(dpr, 0, 0, dpr, 0, 0);
      const count = w < 560 ? 8 : 14;
      if (leaves.length !== count) {
        leaves = Array.from({ length: count }, () => spawn(rand, w, h, kinds, colors));
        // Start with leaves already part-way down, not all queued above the screen.
        leaves.forEach((l) => (l.y = rand() * h * 0.9));
      }
    };

    const frame = (now: number) => {
      raf = requestAnimationFrame(frame);
      const dt = Math.min(0.05, (now - last) / 1000 || 0.016);
      last = now;
      g.clearRect(0, 0, w, h);
      for (const l of leaves) {
        // Two small steps per frame keep the physics steady on slow devices.
        // The clock is shared with the scene, so a gust that bends a branch also carries the leaves.
        const wt = windTime();
        step(l, wt, dt / 2, rand);
        step(l, wt + dt / 2, dt / 2, rand);
        if (l.y > h + 40 || l.x > w + 80 || l.x < -80) {
          Object.assign(l, spawn(rand, w, h, kinds, colors));
          l.y = -l.size - rand() * 60;
        }
        const across = Math.abs(Math.cos(l.flip));
        const sprite = sprites[l.kind]?.[l.color];
        if (!sprite) continue;
        g.save();
        g.translate(l.x, l.y);
        g.rotate(l.turn);
        // Seen edge-on the leaf narrows; one face is a little darker than the other.
        g.scale(0.2 + 0.8 * across, 0.55 + 0.45 * Math.abs(Math.cos(l.tilt)));
        g.globalAlpha = Math.cos(l.flip) < 0 ? 0.78 : 0.92;
        const s = l.size;
        g.drawImage(sprite, -s / 2, -s / 2, s, s * (SPRITE_SIZE / SPRITE_SIZE));
        g.restore();
      }
    };

    const start = () => {
      if (running || motionOff() || document.hidden) return;
      running = true;
      last = performance.now();
      raf = requestAnimationFrame(frame);
    };
    const stop = () => {
      running = false;
      cancelAnimationFrame(raf);
      g.clearRect(0, 0, w, h);
    };
    const sync = () => (motionOff() || document.hidden ? stop() : start());

    void loadLeafAtlas(import.meta.env.BASE_URL).then((img) => {
      if (!img || gone) return;
      sprites = atlasSprites(img, mode);
      kinds = ATLAS_LEAVES;
      colors = 1;
      for (const l of leaves) {
        l.kind = Math.floor(rand() * kinds);
        l.color = 0;
      }
    });

    resize();
    window.addEventListener("resize", resize);
    document.addEventListener("visibilitychange", sync);
    const watch = new MutationObserver(sync);
    watch.observe(document.documentElement, {
      attributes: true,
      attributeFilter: ["data-leaves", "data-motion"],
    });
    sync();
    return () => {
      gone = true;
      stop();
      window.removeEventListener("resize", resize);
      document.removeEventListener("visibilitychange", sync);
      watch.disconnect();
    };
  }, [mode]);

  return <canvas ref={ref} className="lv-leaves" aria-hidden="true" />;
}
