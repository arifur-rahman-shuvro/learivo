import { useRef, useState } from "react";
import { penCss, simplify, strokePath, strokesNear } from "../domain/ink.ts";
import {
  PEN_WIDTHS,
  type PenColor,
  type PenWidth,
  type ReaderTheme,
  type Stroke,
} from "../domain/model.ts";

export type InkTool = "pen" | "eraser" | null;

interface Props {
  page: number;
  width: number;
  height: number;
  theme: ReaderTheme;
  strokes: readonly Stroke[];
  /** Null means reading: the layer only shows the writing and lets every touch through. */
  tool: InkTool;
  color: PenColor;
  thickness: PenWidth;
  /** When off, a finger scrolls and only a stylus or mouse writes. */
  fingerDraws: boolean;
  onAdd: (s: Stroke) => void;
  onErase: (ids: string[]) => void;
}

/** Pen writing on one page, drawn as vector lines over the page picture. */
export function InkLayer({
  page,
  width,
  height,
  theme,
  strokes,
  tool,
  color,
  thickness,
  fingerDraws,
  onAdd,
  onErase,
}: Props) {
  const svg = useRef<SVGSVGElement>(null);
  const drawing = useRef(false);
  const points = useRef<[number, number][]>([]);
  const erased = useRef<Set<string>>(new Set());
  const [live, setLive] = useState<[number, number][]>([]);
  const [gone, setGone] = useState<ReadonlySet<string>>(new Set());

  const at = (e: { clientX: number; clientY: number }): [number, number] | null => {
    const box = svg.current?.getBoundingClientRect();
    if (!box || box.width <= 0 || box.height <= 0) return null;
    const c = (v: number) => Math.max(0, Math.min(1, v));
    return [c((e.clientX - box.left) / box.width), c((e.clientY - box.top) / box.height)];
  };
  const allowed = (e: React.PointerEvent) => e.pointerType !== "touch" || fingerDraws;

  function touch(p: [number, number]) {
    const hit = strokesNear(strokes, page, p, 0.02, height / width);
    const fresh = hit.filter((id) => !erased.current.has(id));
    if (fresh.length === 0) return;
    fresh.forEach((id) => erased.current.add(id));
    setGone(new Set(erased.current));
  }

  function down(e: React.PointerEvent<SVGSVGElement>) {
    if (!tool || !allowed(e)) return;
    const p = at(e);
    if (!p) return;
    e.preventDefault();
    drawing.current = true;
    try {
      e.currentTarget.setPointerCapture(e.pointerId);
    } catch {
      /* not every browser allows it; drawing still works while the pointer stays on the page */
    }
    if (tool === "pen") {
      points.current = [p];
      setLive([p]);
    } else {
      erased.current = new Set();
      touch(p);
    }
  }
  function move(e: React.PointerEvent<SVGSVGElement>) {
    if (!drawing.current || !tool) return;
    // Fast strokes arrive as several samples per event; use them all for a smooth line.
    const native = e.nativeEvent as PointerEvent;
    const samples =
      typeof native.getCoalescedEvents === "function" ? native.getCoalescedEvents() : [];
    for (const s of samples.length > 0 ? samples : [e]) {
      const p = at(s);
      if (!p) continue;
      if (tool === "pen") {
        const last = points.current[points.current.length - 1];
        if (!last || Math.hypot(p[0] - last[0], p[1] - last[1]) > 0.0008) points.current.push(p);
      } else touch(p);
    }
    if (tool === "pen") setLive([...points.current]);
  }
  function up() {
    if (!drawing.current) return;
    drawing.current = false;
    if (tool === "pen" && points.current.length > 0) {
      onAdd({
        id: crypto.randomUUID(),
        page,
        color,
        width: thickness,
        points: simplify(points.current.slice(0, 4000)),
        createdAt: new Date().toISOString(),
      });
    } else if (tool === "eraser" && erased.current.size > 0) {
      onErase([...erased.current]);
    }
    points.current = [];
    erased.current = new Set();
    setLive([]);
    setGone(new Set());
  }

  const active = tool !== null;
  return (
    <svg
      ref={svg}
      className="pdf-ink"
      data-active={active || undefined}
      data-tool={tool ?? undefined}
      width={width}
      height={height}
      viewBox={`0 0 ${width} ${height}`}
      aria-hidden
      style={{ touchAction: active && fingerDraws ? "none" : undefined }}
      onPointerDown={down}
      onPointerMove={move}
      onPointerUp={up}
      onPointerCancel={up}
    >
      {strokes
        .filter((s) => !gone.has(s.id))
        .map((s) => (
          <path
            key={s.id}
            data-stroke={s.id}
            d={strokePath(s.points, width, height)}
            fill="none"
            stroke={penCss(s.color, theme)}
            strokeWidth={Math.max(1, PEN_WIDTHS[s.width] * width)}
            strokeLinecap="round"
            strokeLinejoin="round"
          />
        ))}
      {live.length > 0 && (
        <path
          d={strokePath(live, width, height)}
          fill="none"
          stroke={penCss(color, theme)}
          strokeWidth={Math.max(1, PEN_WIDTHS[thickness] * width)}
          strokeLinecap="round"
          strokeLinejoin="round"
        />
      )}
    </svg>
  );
}
