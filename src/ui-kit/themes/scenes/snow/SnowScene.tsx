import { useEffect, useRef, useState } from "react";
import { useTheme } from "../../ThemeProvider.tsx";
import { useQuiet } from "../forest/useQuiet.ts";
import { focusFor, setFor, setForStable, type Layout, type Mode } from "./config.ts";
import { FROST_MAX, frostLevel } from "./snow.ts";
import { useSnow } from "./snowSettings.ts";
import { createSnow, type Snow } from "./snowRender.ts";
import { installSnowButtonFx } from "./buttonFx.ts";
import "./scene.css";

/**
 * The Snow background. A flat picture (the layers put together) is always there; once the student
 * switches Animation on, a canvas drawn by snowRender.ts fades in over it. Low effects and a phone's
 * reduced-motion setting keep it a still picture. After a minute without a touch a little frost
 * grows in the corners (Full motion, Frost effects on); a touch melts it. Behind everything, never
 * takes touches.
 */
const ratioNow = () => window.innerWidth / Math.max(1, window.innerHeight);

/** Loads the flat picture of a set so the swap shows no blank; gives up waiting after 1.2 s. */
function preload(url: string): Promise<void> {
  return new Promise((resolve) => {
    const img = new Image();
    const done = () => resolve();
    img.onload = done;
    img.onerror = done;
    window.setTimeout(done, 1200);
    img.src = url;
  });
}

export function SnowScene({ mode }: { mode: Mode }) {
  const { motion } = useTheme();
  const quiet = useQuiet();
  const { snowfall, density, wind, frost, aurora } = useSnow();
  const [layout, setLayout] = useState<Layout>(() => setFor(ratioNow()));
  const [ratio, setRatio] = useState(ratioNow);
  const shown = useRef<Layout>(layout);
  const [failed, setFailed] = useState(false);
  const [ready, setReady] = useState(false);
  const [wipes, setWipes] = useState(0);
  const root = useRef<HTMLDivElement>(null);
  const canvas = useRef<HTMLCanvasElement>(null);
  const snow = useRef<Snow | null>(null);
  const level = motion === "full" ? "full" : "subtle";
  const lowEffects = () =>
    document.documentElement.dataset.effects === "low" ||
    window.matchMedia?.("(prefers-reduced-motion: reduce)").matches === true;
  const live = motion !== "off" && !lowEffects() && !failed;

  // Screen shape changes: keep the shape for the focus and swap to the picture set for it once loaded.
  useEffect(() => {
    let wanted: Layout = shown.current;
    const on = () => {
      setRatio(ratioNow());
      const next = setForStable(ratioNow(), shown.current);
      if (next === wanted) return;
      wanted = next;
      void preload(`${import.meta.env.BASE_URL}themes/snow/${mode}/${next}/flat.webp`).then(() => {
        if (wanted !== next) return;
        shown.current = next;
        setLayout(next);
      });
    };
    window.addEventListener("resize", on);
    window.addEventListener("orientationchange", on);
    window.visualViewport?.addEventListener("resize", on);
    return () => {
      window.removeEventListener("resize", on);
      window.removeEventListener("orientationchange", on);
      window.visualViewport?.removeEventListener("resize", on);
    };
  }, [mode]);

  // Frost effects switch: buttons read it from the page root.
  useEffect(() => {
    document.documentElement.setAttribute("data-snow-frost", frost ? "on" : "off");
    return () => document.documentElement.removeAttribute("data-snow-frost");
  }, [frost]);

  // Buttons send out a ring of frost and snow crystals on a press while motion is on.
  useEffect(
    () => (motion === "off" ? undefined : installSnowButtonFx(import.meta.env.BASE_URL)),
    [motion],
  );

  // A cold veil sweeps over the screen when Light and Dark switch (not the first time, never in Off).
  const firstMode = useRef(mode);
  useEffect(() => {
    if (firstMode.current === mode) return;
    firstMode.current = mode;
    if (motion !== "off" && !lowEffects()) setWipes((n) => n + 1);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [mode]);

  // Frost grows in the corners while nobody touches the screen; any touch melts it.
  useEffect(() => {
    const el = root.current;
    if (!el || !live || !frost || motion !== "full") {
      el?.style.setProperty("--lv-snow-frost", "0");
      return;
    }
    let lastTouch = Date.now();
    const touch = () => {
      lastTouch = Date.now();
      el.dataset.melt = "true";
      el.style.setProperty("--lv-snow-frost", "0");
    };
    const tick = window.setInterval(() => {
      if (document.hidden) return;
      const v = frostLevel((Date.now() - lastTouch) / 1000) * FROST_MAX;
      el.dataset.melt = "false";
      el.style.setProperty("--lv-snow-frost", v.toFixed(2));
    }, 2000);
    const events = ["pointerdown", "keydown", "wheel", "touchstart"] as const;
    events.forEach((e) => window.addEventListener(e, touch, { passive: true }));
    return () => {
      window.clearInterval(tick);
      events.forEach((e) => window.removeEventListener(e, touch));
      el.style.setProperty("--lv-snow-frost", "0");
    };
  }, [live, frost, motion]);

  useEffect(() => {
    const el = canvas.current;
    if (!live || !el) return;
    let dead = false;
    setReady(false);
    void createSnow({
      canvas: el,
      layout,
      mode,
      level,
      quiet,
      snowfall,
      density,
      wind,
      aurora,
      base: import.meta.env.BASE_URL,
    }).then((s) => {
      if (dead) return s?.destroy();
      if (!s) return setFailed(true);
      snow.current = s;
      if (!document.hidden) s.start();
      setReady(true);
    });
    const vis = () => (document.hidden ? snow.current?.stop() : snow.current?.start());
    let queued = 0;
    const size = () => {
      cancelAnimationFrame(queued);
      queued = requestAnimationFrame(() => snow.current?.resize());
    };
    document.addEventListener("visibilitychange", vis);
    window.addEventListener("resize", size);
    window.addEventListener("orientationchange", size);
    const watch = typeof ResizeObserver === "undefined" ? null : new ResizeObserver(size);
    watch?.observe(el);
    return () => {
      dead = true;
      document.removeEventListener("visibilitychange", vis);
      window.removeEventListener("resize", size);
      window.removeEventListener("orientationchange", size);
      watch?.disconnect();
      cancelAnimationFrame(queued);
      snow.current?.destroy();
      snow.current = null;
      setReady(false);
    };
    // Options are pushed to the running scene below; they must not rebuild it.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [live, layout, mode]);

  useEffect(() => {
    snow.current?.update({ level, quiet, snowfall, density, wind, aurora });
  }, [level, quiet, snowfall, density, wind, aurora]);

  const src = `${import.meta.env.BASE_URL}themes/snow/${mode}/${layout}/flat.webp`;
  const focus = focusFor(layout, ratio);
  const pos = `${focus.x * 100}% ${focus.y * 100}%`;
  const corner = `${import.meta.env.BASE_URL}themes/snow/extras/frost-corner.webp`;

  return (
    <div
      ref={root}
      className="lv-bg-art lv-snow"
      data-mode={mode}
      data-quiet={quiet ? "true" : "false"}
      data-live={live && ready ? "true" : "false"}
      data-set={layout}
      aria-hidden="true"
    >
      <img
        className="lv-snow-img"
        src={src}
        alt=""
        draggable={false}
        decoding="async"
        style={{ objectPosition: pos, transformOrigin: pos }}
      />
      {live && (
        <canvas ref={canvas} className="lv-snow-canvas" data-ready={ready ? "true" : "false"} />
      )}
      <div className="lv-snow-veil" />
      {frost && live && motion === "full" && (
        <div className="lv-snow-frost">
          {["tl", "tr", "bl", "br"].map((c) => (
            <img
              key={c}
              className={`lv-snow-corner lv-snow-corner-${c}`}
              src={corner}
              alt=""
              draggable={false}
            />
          ))}
        </div>
      )}
      {wipes > 0 && <div key={wipes} className="lv-snow-wipe" data-mode={mode} />}
    </div>
  );
}
