import { useEffect, useRef, useState } from "react";
import { useTheme } from "../../ThemeProvider.tsx";
import { useQuiet } from "../forest/useQuiet.ts";
import { focusFor, setFor, setForStable, type Layout } from "./config.ts";
import { useStorm } from "./stormSettings.ts";
import { createStorm, type Storm } from "./stormRender.ts";
import { installStormButtonFx } from "./buttonFx.ts";
import "./scene.css";

/**
 * The Thunderstorm background. A flat picture (the layers put together) is always there; once the
 * student switches Animation on, a canvas drawn by stormRender.ts fades in over it. Low effects and a
 * phone's reduced-motion setting keep it a still picture. Behind everything, never takes touches.
 */
const ratioNow = () => window.innerWidth / Math.max(1, window.innerHeight);
function setNow(): Layout {
  return setFor(ratioNow());
}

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

export function StormScene() {
  const { motion } = useTheme();
  const quiet = useQuiet();
  const { rain, lightning, glass } = useStorm();
  const [layout, setLayout] = useState<Layout>(setNow);
  const [ratio, setRatio] = useState(ratioNow);
  const shown = useRef<Layout>(layout);
  const [failed, setFailed] = useState(false);
  const [ready, setReady] = useState(false);
  const canvas = useRef<HTMLCanvasElement>(null);
  const storm = useRef<Storm | null>(null);
  const level = motion === "full" ? "full" : "subtle";
  const lowEffects = () =>
    document.documentElement.dataset.effects === "low" ||
    window.matchMedia?.("(prefers-reduced-motion: reduce)").matches === true;
  const live = motion !== "off" && !lowEffects() && !failed;

  // Screen shape changes (rotate, fold, split screen, dragging a window): keep the shape for the focus
  // and, once the picture set for the new shape has loaded, swap to it. Near a boundary the set
  // that is showing stays, so dragging a window does not reload pictures again and again.
  useEffect(() => {
    let wanted: Layout = shown.current;
    const on = () => {
      setRatio(ratioNow());
      const next = setForStable(ratioNow(), shown.current);
      if (next === wanted) return;
      wanted = next;
      void preload(`${import.meta.env.BASE_URL}themes/storm/${next}/flat.webp`).then(() => {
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
  }, []);

  // Buttons ripple and spark on a press while motion is on (any screen shape).
  useEffect(
    () => (motion === "off" ? undefined : installStormButtonFx(import.meta.env.BASE_URL)),
    [motion],
  );

  useEffect(() => {
    const el = canvas.current;
    if (!live || !el) return;
    let dead = false;
    setReady(false);
    void createStorm({
      canvas: el,
      layout,
      level,
      quiet,
      rain,
      lightning,
      glass,
      base: import.meta.env.BASE_URL,
    }).then((s) => {
      if (dead) return s?.destroy();
      if (!s) return setFailed(true);
      storm.current = s;
      if (!document.hidden) s.start();
      setReady(true);
    });
    const vis = () => (document.hidden ? storm.current?.stop() : storm.current?.start());
    let queued = 0;
    const size = () => {
      cancelAnimationFrame(queued);
      queued = requestAnimationFrame(() => storm.current?.resize());
    };
    document.addEventListener("visibilitychange", vis);
    window.addEventListener("resize", size);
    window.addEventListener("orientationchange", size);
    // The box itself can change without a window resize (a foldable opening, the address bar on a phone).
    const watch = typeof ResizeObserver === "undefined" ? null : new ResizeObserver(size);
    watch?.observe(el);
    return () => {
      dead = true;
      document.removeEventListener("visibilitychange", vis);
      window.removeEventListener("resize", size);
      window.removeEventListener("orientationchange", size);
      watch?.disconnect();
      cancelAnimationFrame(queued);
      storm.current?.destroy();
      storm.current = null;
      setReady(false);
    };
    // Options are pushed to the running storm below; they must not rebuild it.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [live, layout]);

  useEffect(() => {
    storm.current?.update({ level, quiet, rain, lightning, glass });
  }, [level, quiet, rain, lightning, glass]);

  const src = `${import.meta.env.BASE_URL}themes/storm/${layout}/flat.webp`;
  const focus = focusFor(layout, ratio);
  const pos = `${focus.x * 100}% ${focus.y * 100}%`;

  return (
    <div
      className="lv-bg-art lv-storm"
      data-quiet={quiet ? "true" : "false"}
      data-live={live && ready ? "true" : "false"}
      data-set={layout}
      aria-hidden="true"
    >
      <img
        className="lv-storm-img"
        src={src}
        alt=""
        draggable={false}
        decoding="async"
        style={{ objectPosition: pos, transformOrigin: pos }}
      />
      {live && (
        <canvas ref={canvas} className="lv-storm-canvas" data-ready={ready ? "true" : "false"} />
      )}
      <div className="lv-storm-veil" />
    </div>
  );
}
