import { Button } from "../../../ui-kit/index.ts";
import { penCss } from "../domain/ink.ts";
import {
  PEN_COLORS,
  PEN_WIDTHS,
  type HighlightColor,
  type PenColor,
  type PenWidth,
} from "../domain/model.ts";
import { ColorDots } from "./ReaderPanels.tsx";

export type Tool = "read" | "highlight" | "pen" | "eraser";

interface Props {
  tool: Tool;
  onTool: (t: Tool) => void;
  hlColor: HighlightColor;
  onHlColor: (c: HighlightColor) => void;
  penColor: PenColor;
  onPenColor: (c: PenColor) => void;
  penWidth: PenWidth;
  onPenWidth: (w: PenWidth) => void;
  fingerDraws: boolean;
  onFingerDraws: (on: boolean) => void;
  onUndo: () => void;
}

const MODES: { id: Tool; label: string }[] = [
  { id: "read", label: "Read" },
  { id: "highlight", label: "Highlight" },
  { id: "pen", label: "Pen" },
  { id: "eraser", label: "Eraser" },
];

/** The marking-up tools: choose what a touch on the page does, then its colour and thickness. */
export function MarkupBar(p: Props) {
  return (
    <div
      role="toolbar"
      aria-label="Mark up tools"
      className="flex flex-wrap items-center gap-x-3 gap-y-1 border-b border-line bg-surface-1 px-2 py-1"
    >
      <div role="group" aria-label="Tool" className="flex items-center gap-1">
        {MODES.map((m) => (
          <Button
            key={m.id}
            size="sm"
            variant={p.tool === m.id ? "primary" : "secondary"}
            aria-pressed={p.tool === m.id}
            onClick={() => p.onTool(m.id)}
          >
            {m.label}
          </Button>
        ))}
      </div>
      {p.tool === "highlight" && (
        <ColorDots label="Highlight colour" value={p.hlColor} onPick={p.onHlColor} />
      )}
      {p.tool === "pen" && (
        <>
          <div role="group" aria-label="Pen colour" className="flex items-center gap-1">
            {PEN_COLORS.map((c) => (
              <button
                key={c}
                type="button"
                aria-label={`Pen colour: ${c}`}
                aria-pressed={p.penColor === c}
                onClick={() => p.onPenColor(c)}
                className="grid size-11 place-items-center rounded-full"
              >
                <span
                  className={`block size-7 rounded-full border-2 ${p.penColor === c ? "border-fg" : "border-line"}`}
                  style={{ background: penCss(c, "light") }}
                />
              </button>
            ))}
          </div>
          <div role="group" aria-label="Pen thickness" className="flex items-center gap-1">
            {(Object.keys(PEN_WIDTHS) as PenWidth[]).map((w) => (
              <Button
                key={w}
                size="sm"
                variant={p.penWidth === w ? "primary" : "secondary"}
                aria-pressed={p.penWidth === w}
                onClick={() => p.onPenWidth(w)}
              >
                {w === "thin" ? "Thin" : w === "medium" ? "Medium" : "Thick"}
              </Button>
            ))}
          </div>
        </>
      )}
      {(p.tool === "pen" || p.tool === "eraser") && (
        <>
          <Button size="sm" variant="secondary" onClick={p.onUndo}>
            Undo
          </Button>
          <label className="flex min-h-11 items-center gap-2 text-sm">
            <input
              type="checkbox"
              checked={p.fingerDraws}
              onChange={(e) => p.onFingerDraws(e.target.checked)}
            />
            Finger writes
          </label>
        </>
      )}
    </div>
  );
}

export function PenIcon({ size = 20 }: { size?: number }) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="2"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
    >
      <path d="M12 20h9" />
      <path d="M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4Z" />
    </svg>
  );
}
