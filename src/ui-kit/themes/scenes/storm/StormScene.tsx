import { useEffect, useRef, useState } from "react";
import { useTheme } from "../../ThemeProvider.tsx";
import { useQuiet } from "../forest/useQuiet.ts";
import { FOCUS, setFor, type Layout } from "./config.ts";
import { useStorm } from "./stormSettings.ts";
import { createStorm, type Storm } from "./stormRender.ts";
import { installStormButtonFx } from "./buttonFx.ts";
import "./scene.css";

/**
 * The Thunderstorm background. A flat picture (the layers put together) is always there; once the
 * student switches Animation on, a canvas drawn by stormRender.ts fades in over it. Low effects and a
 * phone's reduced-motion setting keep it a still picture. Behind everything, never takes touches.
 */
function setNow(): Layout {
  return setFor(window.innerWidth / Math.max(1, window.innerHeight));
}

export function StormScene() {
  const { motion } = useTheme();
  const quiet = useQuiet();
  const { rain, lightning, glass } = useStorm();
  const [layout, setLayout] = useState<Layout>(setNow);
  const [failed, setFailed] = useState(false);
  const [ready, setReady] = useState(false);
  const canvas = useRef<HTMLCanvasElement>(null);
  const storm = useRef<Storm | null>(null);
  const level = motion === "full" ? "full" : "subtle";
  const lowEffects = () =>
    document.documentElement.dataset.effects === "low" ||
    window.matchMedia?.("(prefers-reduced-motion: reduce)").matches === true;
  const live = motion !== "off" && !lowEffects() && !failed;

  useEffect(() => {
    const on = () => setLayout(setNow());
    window.addEventListener("resize", on);
    return () => window.removeEventListener("resize", on);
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
    return () => {
      dead = true;
      document.removeEventListener("visibilitychange", vis);
      window.removeEventListener("resize", size);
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
  const pos = `${FOCUS.x * 100}% ${FOCUS.y * 100}%`;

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
