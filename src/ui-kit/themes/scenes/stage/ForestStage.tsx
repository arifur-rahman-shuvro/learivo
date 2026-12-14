import { useEffect, useMemo, useState, type CSSProperties } from "react";
import { useTheme, type MotionLevel } from "../../ThemeProvider.tsx";
import { useQuiet } from "../Foliage.tsx";
import { STAGE_LAYERS, type SpriteLayer } from "./layers.generated.ts";
import { REGIONS, type Box } from "./regions.ts";
import "./stage.css";

/**
 * The Forest picture, alive. A flat picture cannot move by itself, so the stage is built from
 * layers that can: the corner branches were cut out of the picture into their own transparent
 * sprites (scripts/forest-layers.py) and sway on their own; mist, clouds, water glints, waterfall
 * streaks and sun glow are soft textures that slide or breathe over the right part of the picture.
 * Everything animates only transform or opacity (compositor-only), so it stays cheap.
 *
 *   Off     the plain picture, nothing moves
 *   Subtle  branches sway, mist and clouds drift, water glints move (the default)
 *   Full    adds a second mist band, the sun's glow, gusts of wind and floating motes
 *
 * Pictures live in public/themes: forest-bg-{light,dark}[-tablet|-wide].webp (phone, tablet, wide
 * by screen shape) and stage/ for the sprites and bases.
 */
type Shape = "phone" | "tablet" | "wide";
type Mode = "light" | "dark";

const SUFFIX: Record<Shape, string> = { phone: "", tablet: "-tablet", wide: "-wide" };

function shapeNow(): Shape {
  const ratio = window.innerWidth / Math.max(1, window.innerHeight);
  if (ratio > 1.15) return "wide";
  if (ratio > 0.72) return "tablet";
  return "phone";
}

/** What the student asked for, trimmed down by what the device and its settings allow. */
export function effectiveMotion(pref: MotionLevel): MotionLevel {
  if (typeof window === "undefined") return "off";
  const root = document.documentElement;
  if (window.matchMedia?.("(prefers-reduced-motion: reduce)").matches) return "off";
  if (root.getAttribute("data-effects") === "low") return "off";
  const nav = navigator as Navigator & {
    deviceMemory?: number;
    connection?: { saveData?: boolean };
  };
  if (nav.connection?.saveData) return "off";
  const modest = (nav.deviceMemory ?? 8) <= 4 || (nav.hardwareConcurrency ?? 8) <= 4;
  if (pref === "full" && modest) return "subtle";
  return pref;
}

function load(url: string): Promise<boolean> {
  return new Promise((resolve) => {
    const img = new Image();
    img.onload = () => resolve(true);
    img.onerror = () => resolve(false);
    img.src = url;
  });
}

const pct = (n: number) => `${n}%`;
const boxStyle = (b: Box): CSSProperties => ({
  left: pct(b.x),
  top: pct(b.y),
  width: pct(b.w),
  height: pct(b.h),
});

/** A soft texture sliding sideways across a region, looping without a seam. */
function Slide({
  box,
  tex,
  seconds,
  reverse,
  className,
}: {
  box: Box;
  tex: "fog" | "cloud" | "shimmer";
  seconds: number;
  reverse?: boolean;
  className: string;
}) {
  return (
    <div className={`lv-fx lv-fx-region ${className}`} style={boxStyle(box)} aria-hidden="true">
      <div
        className={`lv-fx-slide lv-tex-${tex}`}
        style={{
          animationDuration: `${seconds}s`,
          animationDirection: reverse ? "reverse" : "normal",
        }}
      />
    </div>
  );
}

function Sprite({ id, s, corner }: { id: string; s: SpriteLayer; corner: "tl" | "tr" }) {
  const base = import.meta.env.BASE_URL;
  return (
    <div
      className="lv-gust"
      data-corner={corner}
      style={{ ...boxStyle({ x: s.x, y: s.y, w: s.w, h: s.h }) }}
    >
      <div className="lv-sway" style={{ animationDelay: corner === "tr" ? "-3.4s" : "0s" }}>
        <img
          src={`${base}themes/stage/${id}`}
          alt=""
          draggable={false}
          decoding="async"
          className="lv-sway-img"
          style={{ animationDelay: corner === "tr" ? "-1.7s" : "0s" }}
        />
      </div>
    </div>
  );
}

const MOTES = Array.from({ length: 9 }, (_, i) => ({
  x: (i * 37 + 11) % 97,
  y: 30 + ((i * 53) % 55),
  s: 2 + (i % 3),
  d: 16 + ((i * 7) % 12),
  t: -((i * 5) % 17),
}));

export function ForestStage({ mode }: { mode: Mode }) {
  const { motion } = useTheme();
  const quiet = useQuiet();
  const [shape, setShape] = useState<Shape>(shapeNow);
  const [level, setLevel] = useState<MotionLevel>(() => effectiveMotion(motion));
  const [paused, setPaused] = useState(false);
  const [ready, setReady] = useState<{ key: string; level: MotionLevel } | null>(null);

  useEffect(() => {
    const on = () => setShape(shapeNow());
    window.addEventListener("resize", on);
    return () => window.removeEventListener("resize", on);
  }, []);

  useEffect(() => {
    const update = () => setLevel(effectiveMotion(motion));
    update();
    const mq = window.matchMedia?.("(prefers-reduced-motion: reduce)");
    mq?.addEventListener("change", update);
    const mo = new MutationObserver(update);
    mo.observe(document.documentElement, { attributes: true, attributeFilter: ["data-effects"] });
    return () => {
      mq?.removeEventListener("change", update);
      mo.disconnect();
    };
  }, [motion]);

  useEffect(() => {
    const sync = () => setPaused(document.hidden);
    document.addEventListener("visibilitychange", sync);
    return () => document.removeEventListener("visibilitychange", sync);
  }, []);

  const key = `${mode}-${shape}`;
  const layers = STAGE_LAYERS[key];
  const animated = level !== "off" && layers !== undefined;
  const base = import.meta.env.BASE_URL;
  const plain = `${base}themes/forest-bg-${mode}${SUFFIX[shape]}.webp`;
  const art = animated ? `${base}themes/stage/${layers.base}` : plain;

  useEffect(() => {
    let alive = true;
    const urls = [art];
    if (animated) {
      for (const s of Object.values(layers.sprites)) {
        if (s) urls.push(`${base}themes/stage/${s.src}`);
      }
    }
    void Promise.all(urls.map(load)).then((oks) => {
      if (alive && oks[0]) setReady({ key: `${key}:${animated}`, level });
    });
    return () => {
      alive = false;
    };
  }, [art, animated, key, level, layers, base]);

  const regions = REGIONS[key];
  const sprites = useMemo(
    () =>
      layers
        ? (Object.entries(layers.sprites) as ["tl" | "tr", SpriteLayer][]).filter(([, s]) => s)
        : [],
    [layers],
  );

  if (!ready || ready.key !== `${key}:${animated}` || !layers) return null;
  const full = level === "full";

  return (
    <div
      className="lv-bg-art lv-stage"
      data-mode={mode}
      data-level={level}
      data-quiet={quiet ? "true" : "false"}
      data-paused={paused ? "true" : "false"}
      aria-hidden="true"
    >
      <div className="lv-stage-art" style={{ ["--ar" as string]: `${layers.w} / ${layers.h}` }}>
        <img className="lv-stage-img" src={art} alt="" draggable={false} decoding="async" />
        {animated && regions && (
          <div className="lv-stage-fx">
            {regions.clouds && (
              <Slide box={regions.clouds} tex="cloud" seconds={210} className="lv-cloud" />
            )}
            <Slide box={regions.fog[0]} tex="fog" seconds={150} className="lv-fog" />
            {full && (
              <Slide box={regions.fog[1]} tex="fog" seconds={105} reverse className="lv-fog" />
            )}
            <Slide box={regions.river} tex="shimmer" seconds={46} className="lv-water" />
            {regions.reflection && (
              <Slide
                box={regions.reflection}
                tex="shimmer"
                seconds={30}
                reverse
                className="lv-reflect"
              />
            )}
            {regions.fall && (
              <div
                className="lv-fx lv-fx-region lv-fall"
                style={boxStyle(regions.fall)}
                aria-hidden="true"
              >
                <div className="lv-fx-drop lv-tex-fall" />
              </div>
            )}
            {full && (
              <div
                className="lv-fx lv-sun"
                style={{ left: pct(regions.sun.x), top: pct(regions.sun.y) }}
              />
            )}
            {sprites.map(([corner, s]) => (
              <Sprite key={corner} id={s.src} s={s} corner={corner} />
            ))}
            {full &&
              MOTES.map((m, i) => (
                <span
                  key={i}
                  className="lv-mote"
                  style={{
                    left: pct(m.x),
                    top: pct(m.y),
                    width: m.s,
                    height: m.s,
                    animationDuration: `${m.d}s`,
                    animationDelay: `${m.t}s`,
                  }}
                />
              ))}
          </div>
        )}
      </div>
      <div className="lv-stage-veil" />
    </div>
  );
}
