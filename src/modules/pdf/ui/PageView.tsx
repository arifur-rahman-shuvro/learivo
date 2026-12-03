import { memo, useEffect, useRef } from "react";
import type { Highlight, PenColor, PenWidth, ReaderTheme, Rect, Stroke } from "../domain/model.ts";
import { InkLayer, type InkTool } from "./InkLayer.tsx";
import type { DocHandle, Job, PageHandle } from "../engine/types.ts";
import { rankOf, schedule } from "../engine/renderQueue.ts";
import { searchRects } from "./marks.ts";

export const HIGHLIGHT_CSS: Record<Highlight["color"], string> = {
  yellow: "rgba(255, 213, 0, 0.45)",
  orange: "rgba(255, 140, 30, 0.42)",
  purple: "rgba(160, 90, 230, 0.38)",
  green: "rgba(70, 200, 90, 0.4)",
  blue: "rgba(70, 150, 255, 0.4)",
  pink: "rgba(255, 90, 160, 0.4)",
};

export const THEME_FILTER: Record<ReaderTheme, string> = {
  light: "none",
  sepia: "sepia(0.45) saturate(0.9) brightness(0.96)",
  night: "invert(0.92) hue-rotate(180deg) brightness(0.95)",
};

/** Cap on canvas pixels so a big zoom cannot run a phone out of memory (and stay quick to draw). */
const MAX_PIXELS = 8_000_000;

/** Night and sepia are baked into the picture where the browser can do it: a live filter on a big canvas slows scrolling. */
const CAN_BAKE =
  typeof CanvasRenderingContext2D !== "undefined" && "filter" in CanvasRenderingContext2D.prototype;

interface Props {
  doc: DocHandle;
  n: number;
  /** On-screen width and height in CSS pixels. */
  width: number;
  height: number;
  scale: number;
  /** True when the page is close enough to the screen to be worth drawing. */
  live: boolean;
  theme: ReaderTheme;
  highlights: readonly Highlight[];
  strokes: readonly Stroke[];
  tool: InkTool;
  penColor: PenColor;
  penWidth: PenWidth;
  fingerDraws: boolean;
  onStroke: (s: Stroke) => void;
  onErase: (ids: string[]) => void;
  query: string;
  /** Which search hit on this page is the current one, or -1. */
  activeHit: number;
  onSize: (n: number, w: number, h: number) => void;
  onFail: (n: number) => void;
}

/**
 * One page: an empty box of the right size until it is near the screen, then a canvas picture,
 * selectable text on top, and the student's highlights and search marks above that.
 */
export const PageView = memo(function PageView({
  doc,
  n,
  width,
  height,
  scale,
  live,
  theme,
  highlights,
  strokes,
  tool,
  penColor,
  penWidth,
  fingerDraws,
  onStroke,
  onErase,
  query,
  activeHit,
  onSize,
  onFail,
}: Props) {
  const box = useRef<HTMLDivElement>(null);
  const canvas = useRef<HTMLCanvasElement>(null);
  const layer = useRef<HTMLDivElement>(null);
  const marks = useRef<HTMLDivElement>(null);
  const handle = useRef<PageHandle | null>(null);
  const drawn = useRef("");
  const texted = useRef(0);
  const find = useRef({ query, activeHit });
  find.current = { query, activeHit };

  // Draw when near the screen (and again when the zoom or theme changes); let go of the picture when far away.
  useEffect(() => {
    const c = canvas.current;
    const t = layer.current;
    if (!c || !t) return;
    if (!live) {
      c.width = 0;
      c.height = 0;
      t.replaceChildren();
      drawn.current = "";
      texted.current = 0;
      return;
    }
    const key = `${scale}|${CAN_BAKE ? theme : ""}`;
    const needDraw = drawn.current !== key;
    const needText = texted.current !== scale;
    const keepOld = drawn.current !== ""; // already showing this page: swap, do not blank
    if (!needDraw && !needText) return;
    let stop = false;
    const jobs: Job[] = [];
    void doc.page(n).then(
      (p) => {
        if (stop) return;
        handle.current = p;
        onSize(n, p.size.width, p.size.height);
        if (needDraw) {
          let dpr = Math.min(window.devicePixelRatio || 1, 2.5);
          const px = p.size.width * scale * dpr * (p.size.height * scale * dpr);
          if (px > MAX_PIXELS) dpr *= Math.sqrt(MAX_PIXELS / px);
          const filter = CAN_BAKE && theme !== "light" ? THEME_FILTER[theme] : undefined;
          const draw = schedule(rankOf(n), () => p.draw(c, scale, dpr, { filter, keepOld }));
          jobs.push(draw);
          void draw.done.then(
            () => {
              if (!stop) drawn.current = key;
            },
            () => !stop && onFail(n),
          );
        }
        if (needText) {
          // The words behind the picture are only needed to select and search, so they come after it.
          const text = schedule(rankOf(n, 5), () => p.text(t, scale));
          jobs.push(text);
          void text.done.then(
            () => {
              if (stop) return;
              texted.current = scale;
              paintSearch();
            },
            () => undefined,
          );
        }
      },
      () => !stop && onFail(n),
    );
    return () => {
      stop = true;
      jobs.forEach((j) => j.cancel());
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [doc, n, live, scale, theme]);

  // Search marks: boxes over the words found on this page.
  function paintSearch() {
    const m = marks.current;
    const t = layer.current;
    const b = box.current;
    if (!m || !t || !b) return;
    m.replaceChildren();
    const { query: q, activeHit: active } = find.current;
    if (q.trim().length < 2) return;
    const all = searchRects(t, b.getBoundingClientRect(), q);
    all.forEach((rects, i) => {
      for (const r of rects) {
        const el = document.createElement("div");
        el.className = "pdf-mark" + (i === active ? " pdf-mark-active" : "");
        place(el, r);
        m.appendChild(el);
      }
    });
  }
  useEffect(paintSearch, [query, activeHit, scale, width]);

  return (
    <div
      ref={box}
      data-page={n}
      className={`pdf-page pdf-${theme}`}
      style={{ width, height }}
      role="group"
      aria-label={`Page ${n}`}
    >
      <canvas
        ref={canvas}
        className="pdf-canvas"
        style={{ filter: CAN_BAKE ? undefined : THEME_FILTER[theme] }}
        aria-hidden
      />
      {highlights.length > 0 && (
        <div className="pdf-hl" aria-hidden>
          {highlights.map((h) =>
            h.rects.map((r, i) => (
              <div
                key={`${h.id}-${i}`}
                data-highlight={h.id}
                style={{ ...pos(r), background: HIGHLIGHT_CSS[h.color] }}
              />
            )),
          )}
        </div>
      )}
      <div ref={marks} className="pdf-marks" aria-hidden />
      <div ref={layer} className="textLayer" />
      {(strokes.length > 0 || tool !== null) && (
        <InkLayer
          page={n}
          width={width}
          height={height}
          theme={theme}
          strokes={strokes}
          tool={tool}
          color={penColor}
          thickness={penWidth}
          fingerDraws={fingerDraws}
          onAdd={onStroke}
          onErase={onErase}
        />
      )}
    </div>
  );
});

function pos(r: Rect) {
  return {
    left: `${r.x * 100}%`,
    top: `${r.y * 100}%`,
    width: `${r.w * 100}%`,
    height: `${r.h * 100}%`,
  };
}
function place(el: HTMLElement, r: Rect) {
  Object.assign(el.style, pos(r));
}
