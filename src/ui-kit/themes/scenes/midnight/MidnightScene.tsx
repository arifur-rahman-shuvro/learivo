import { useEffect, useRef, useState } from "react";
import { useTheme } from "../../ThemeProvider.tsx";
import { useQuiet } from "../forest/useQuiet.ts";
import { useMidnight } from "./midnightSettings.ts";
import { createSky, type Sky } from "./skyRender.ts";

/**
 * The Midnight background: a black sky with stars, a slow aurora and the odd shooting star, drawn on
 * one canvas (see skyRender.ts). With Animation off it is one still frame; the Low effects switch and
 * a phone's reduced-motion setting also make it still. Behind everything, never takes touches.
 */
export function MidnightScene() {
  const { motion } = useTheme();
  const quiet = useQuiet();
  const { aurora, shooting } = useMidnight();
  const canvas = useRef<HTMLCanvasElement>(null);
  const sky = useRef<Sky | null>(null);
  const [failed, setFailed] = useState(false);
  const level = motion === "full" ? "full" : "subtle";
  const lowEffects = () =>
    document.documentElement.dataset.effects === "low" ||
    window.matchMedia?.("(prefers-reduced-motion: reduce)").matches === true;
  const animate = motion !== "off" && !lowEffects();

  useEffect(() => {
    const el = canvas.current;
    if (!el) return;
    const s = createSky({ canvas: el, animate, level, quiet, aurora, shooting });
    if (!s) return setFailed(true);
    sky.current = s;
    if (!document.hidden) s.start();
    const vis = () => (document.hidden ? s.stop() : s.start());
    let queued = 0;
    const size = () => {
      cancelAnimationFrame(queued);
      queued = requestAnimationFrame(() => s.resize());
    };
    document.addEventListener("visibilitychange", vis);
    window.addEventListener("resize", size);
    return () => {
      document.removeEventListener("visibilitychange", vis);
      window.removeEventListener("resize", size);
      cancelAnimationFrame(queued);
      s.destroy();
      sky.current = null;
    };
    // Options are pushed to the running sky below; they must not rebuild it.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  useEffect(() => {
    sky.current?.update({ animate, level, quiet, aurora, shooting });
  }, [animate, level, quiet, aurora, shooting]);

  return (
    <div
      className="lv-bg-art lv-sky"
      data-quiet={quiet ? "true" : "false"}
      data-live={animate && !failed ? "true" : "false"}
      aria-hidden="true"
    >
      <canvas ref={canvas} className="lv-sky-canvas" />
    </div>
  );
}
