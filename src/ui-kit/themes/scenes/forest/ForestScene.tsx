import { useEffect, useRef, useState } from "react";
import { useTheme } from "../../ThemeProvider.tsx";
import { installButtonFx } from "./buttonFx.ts";
import { createEngine, type Engine } from "./engine.ts";
import type { Mode } from "./config.ts";
import { useQuiet } from "./useQuiet.ts";
import "./scene.css";

/**
 * The Forest background.
 *
 * Portrait screens (phones, tablets held upright) get the layered scene: a flat picture while motion
 * is Off, and, once the student switches motion on, a WebGL canvas drawing every layer on top of
 * it (see engine.ts). Landscape screens show the still pictures until their layered sets exist.
 * Motion is Off until chosen, and there are no device limits once it is.
 *
 * Pictures: public/themes/forest/<mode>/ (flat.webp and the layers, made by scripts/forest-layers.py)
 * and public/themes/forest-bg-<mode>-{tablet,wide}.webp for landscape.
 */
function portraitNow(): boolean {
  return window.innerWidth / Math.max(1, window.innerHeight) <= 1;
}
function stillFor(mode: Mode): string {
  const wide = window.innerWidth / Math.max(1, window.innerHeight) > 1.15;
  return `${import.meta.env.BASE_URL}themes/forest-bg-${mode}${wide ? "-wide" : "-tablet"}.webp`;
}

export function ForestScene({ mode }: { mode: Mode }) {
  const { motion } = useTheme();
  const quiet = useQuiet();
  const [portrait, setPortrait] = useState(portraitNow);
  const [failed, setFailed] = useState(false);
  const [ready, setReady] = useState(false);
  const canvas = useRef<HTMLCanvasElement>(null);
  const engine = useRef<Engine | null>(null);
  const live = motion !== "off" && portrait && !failed;
  const level = motion === "full" ? "full" : "subtle";

  useEffect(() => {
    const on = () => setPortrait(portraitNow());
    window.addEventListener("resize", on);
    return () => window.removeEventListener("resize", on);
  }, []);

  useEffect(() => {
    const el = canvas.current;
    if (!live || !el) return;
    let dead = false;
    setReady(false);
    void createEngine({
      canvas: el,
      mode,
      level,
      quiet,
      base: import.meta.env.BASE_URL,
      onLost: () => setFailed(true),
    }).then((e) => {
      if (dead) return e?.destroy();
      if (!e) return setFailed(true);
      engine.current = e;
      if (!document.hidden) e.start();
      setReady(true);
    });
    const vis = () => (document.hidden ? engine.current?.stop() : engine.current?.start());
    const size = () => engine.current?.resize();
    document.addEventListener("visibilitychange", vis);
    window.addEventListener("resize", size);
    return () => {
      dead = true;
      document.removeEventListener("visibilitychange", vis);
      window.removeEventListener("resize", size);
      engine.current?.destroy();
      engine.current = null;
      setReady(false);
    };
    // level and quiet are pushed to a running engine below; they must not rebuild it.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [live, mode]);

  // Buttons sprout and throw leaves while motion is on (any screen shape).
  useEffect(
    () => (motion === "off" ? undefined : installButtonFx(import.meta.env.BASE_URL)),
    [motion],
  );

  useEffect(() => engine.current?.setLevel(level), [level]);
  useEffect(() => engine.current?.setQuiet(quiet), [quiet]);

  const base = import.meta.env.BASE_URL;
  const src = portrait ? `${base}themes/forest/${mode}/flat.webp` : stillFor(mode);

  return (
    <div
      className="lv-bg-art lv-stage"
      data-mode={mode}
      data-quiet={quiet ? "true" : "false"}
      data-live={live && ready ? "true" : "false"}
      data-portrait={portrait ? "true" : "false"}
      aria-hidden="true"
    >
      <img className="lv-stage-img" src={src} alt="" draggable={false} decoding="async" />
      {live && (
        <canvas ref={canvas} className="lv-stage-canvas" data-ready={ready ? "true" : "false"} />
      )}
      <div className="lv-stage-veil" />
    </div>
  );
}
