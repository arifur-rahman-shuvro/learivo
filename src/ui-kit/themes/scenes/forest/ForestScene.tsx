import { useEffect, useRef, useState } from "react";
import { useTheme } from "../../ThemeProvider.tsx";
import { installButtonFx } from "./buttonFx.ts";
import { createEngine, type Engine } from "./engine.ts";
import { folderFor, type Layout, type Mode } from "./config.ts";
import { useQuiet } from "./useQuiet.ts";
import "./scene.css";

/**
 * The Forest background.
 *
 * Three layered sets: tall screens (phones, up to 0.66 wide over high) use the phone set, tablets
 * held upright (0.66 to 1) use the tablet set, and wide screens (laptops, tablets held sideways)
 * use the wide set. Each shows its flat picture while motion is Off and, once the student
 * switches motion on, a WebGL canvas drawing every layer on top of it (see engine.ts). Nearly
 * square screens (1 to 1.15 wide) show a still picture.
 * Motion is Off until chosen, and there are no device limits once it is.
 *
 * Pictures: public/themes/forest/<mode>/ (phone), <mode>-tablet/ and <mode>-wide/: flat.webp and the layers,
 * made by scripts/forest-layers.py; public/themes/forest-bg-<mode>-tablet.webp for the still one.
 */
type Shape = Layout | "still";

function shapeNow(): Shape {
  const ratio = window.innerWidth / Math.max(1, window.innerHeight);
  if (ratio <= 0.66) return "phone";
  if (ratio <= 1) return "tablet";
  return ratio > 1.15 ? "wide" : "still";
}

function pictureFor(shape: Shape, mode: Mode): string {
  const base = import.meta.env.BASE_URL;
  return shape === "still"
    ? `${base}themes/forest-bg-${mode}-tablet.webp`
    : `${base}themes/forest/${folderFor(shape, mode)}/flat.webp`;
}

export function ForestScene({ mode }: { mode: Mode }) {
  const { motion } = useTheme();
  const quiet = useQuiet();
  const [shape, setShape] = useState<Shape>(shapeNow);
  const [failed, setFailed] = useState(false);
  const [ready, setReady] = useState(false);
  const canvas = useRef<HTMLCanvasElement>(null);
  const engine = useRef<Engine | null>(null);
  const live = motion !== "off" && shape !== "still" && !failed;
  const level = motion === "full" ? "full" : "subtle";

  useEffect(() => {
    const on = () => setShape(shapeNow());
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
      layout: shape as Layout,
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
  }, [live, mode, shape]);

  // Buttons sprout and throw leaves while motion is on (any screen shape).
  useEffect(
    () => (motion === "off" ? undefined : installButtonFx(import.meta.env.BASE_URL)),
    [motion],
  );

  useEffect(() => engine.current?.setLevel(level), [level]);
  useEffect(() => engine.current?.setQuiet(quiet), [quiet]);

  const src = pictureFor(shape, mode);

  return (
    <div
      className="lv-bg-art lv-stage"
      data-mode={mode}
      data-quiet={quiet ? "true" : "false"}
      data-live={live && ready ? "true" : "false"}
      data-shape={shape}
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
