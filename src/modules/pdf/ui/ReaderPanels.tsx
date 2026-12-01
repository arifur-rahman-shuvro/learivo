import { useEffect, useRef, useState } from "react";
import { Button, EmptyState } from "../../../ui-kit/index.ts";
import type { Bookmark, Highlight, HighlightColor } from "../domain/model.ts";
import { HIGHLIGHT_COLORS, NOTE_LIMIT } from "../domain/model.ts";
import type { DocHandle, OutlineItem } from "../engine/types.ts";
import { HIGHLIGHT_CSS } from "./PageView.tsx";

export function Contents({ doc, onPick }: { doc: DocHandle; onPick: (page: number) => void }) {
  const [items, setItems] = useState<OutlineItem[] | null>(null);
  useEffect(() => {
    let alive = true;
    doc.outline().then(
      (o) => alive && setItems(o),
      () => alive && setItems([]),
    );
    return () => {
      alive = false;
    };
  }, [doc]);
  if (items === null) return <p className="text-muted">Loading contents…</p>;
  if (items.length === 0) {
    return (
      <EmptyState
        title="No contents list"
        description="This PDF has no chapter list. Use Pages to browse it."
      />
    );
  }
  const row = (it: OutlineItem, depth: number, key: string): React.ReactNode => (
    <li key={key}>
      <button
        type="button"
        disabled={it.page === null}
        onClick={() => it.page !== null && onPick(it.page)}
        className="flex min-h-11 w-full items-center justify-between gap-3 rounded-control py-2 pr-2 text-left hover:bg-surface-2 disabled:text-muted"
        style={{ paddingLeft: 8 + depth * 16 }}
      >
        <span className={depth === 0 ? "font-semibold" : ""}>{it.title}</span>
        {it.page !== null && <span className="shrink-0 text-sm text-muted">{it.page}</span>}
      </button>
      {it.children.length > 0 && (
        <ul className="m-0 list-none p-0">
          {it.children.map((c, i) => row(c, depth + 1, `${key}.${i}`))}
        </ul>
      )}
    </li>
  );
  return <ul className="m-0 list-none p-0">{items.map((it, i) => row(it, 0, String(i)))}</ul>;
}

/** Small pictures of the pages, drawn only when they scroll into view. */
export function Pages({
  doc,
  current,
  onPick,
}: {
  doc: DocHandle;
  current: number;
  onPick: (page: number) => void;
}) {
  return (
    <ul className="m-0 grid list-none grid-cols-3 gap-2 p-0">
      {Array.from({ length: doc.pages }, (_, i) => (
        <li key={i}>
          <Thumb doc={doc} n={i + 1} current={i + 1 === current} onPick={onPick} />
        </li>
      ))}
    </ul>
  );
}

function Thumb({
  doc,
  n,
  current,
  onPick,
}: {
  doc: DocHandle;
  n: number;
  current: boolean;
  onPick: (page: number) => void;
}) {
  const ref = useRef<HTMLButtonElement>(null);
  const canvas = useRef<HTMLCanvasElement>(null);
  const [ratio, setRatio] = useState(1.4);
  useEffect(() => {
    const el = ref.current;
    if (!el || typeof IntersectionObserver === "undefined") return;
    let cancel: (() => void) | null = null;
    let stopped = false;
    const io = new IntersectionObserver((entries) => {
      if (!entries.some((e) => e.isIntersecting) || cancel) return;
      io.disconnect();
      void doc.page(n).then((p) => {
        if (stopped || !canvas.current) return;
        setRatio(p.size.height / p.size.width);
        const job = p.draw(canvas.current, 110 / p.size.width, 1);
        cancel = () => job.cancel();
      });
    });
    io.observe(el);
    return () => {
      stopped = true;
      io.disconnect();
      cancel?.();
    };
  }, [doc, n]);
  return (
    <button
      ref={ref}
      type="button"
      aria-label={`Go to page ${n}`}
      aria-current={current ? "page" : undefined}
      onClick={() => onPick(n)}
      className={`flex w-full flex-col items-center gap-1 rounded-control border-2 p-1 ${current ? "border-accent" : "border-transparent"}`}
    >
      <span
        className="block w-full overflow-hidden bg-white"
        style={{ aspectRatio: `1 / ${ratio}` }}
      >
        <canvas ref={canvas} className="block h-full w-full" aria-hidden />
      </span>
      <span className="text-sm text-muted">{n}</span>
    </button>
  );
}

export function Bookmarks({
  items,
  onPick,
  onRemove,
}: {
  items: readonly Bookmark[];
  onPick: (page: number) => void;
  onRemove: (id: string) => void;
}) {
  if (items.length === 0) {
    return (
      <EmptyState
        title="No bookmarks yet"
        description="Tap the bookmark button at the top to mark the page you are on."
      />
    );
  }
  return (
    <ul className="m-0 flex list-none flex-col gap-2 p-0">
      {[...items]
        .sort((a, b) => a.page - b.page)
        .map((b) => (
          <li key={b.id} className="lv-card flex items-center gap-2 p-2">
            <button
              type="button"
              onClick={() => onPick(b.page)}
              className="min-h-11 flex-1 rounded-control px-2 text-left font-semibold"
            >
              Page {b.page}
            </button>
            <Button
              variant="ghost"
              size="sm"
              onClick={() => onRemove(b.id)}
              aria-label={`Remove bookmark on page ${b.page}`}
            >
              Remove
            </Button>
          </li>
        ))}
    </ul>
  );
}

export function Highlights({
  items,
  onPick,
  onChange,
  onRemove,
}: {
  items: readonly Highlight[];
  onPick: (h: Highlight) => void;
  onChange: (id: string, patch: Partial<Pick<Highlight, "note" | "color">>) => void;
  onRemove: (id: string) => void;
}) {
  if (items.length === 0) {
    return (
      <EmptyState
        title="No highlights yet"
        description="Press and hold a word on a page, drag to select, then pick a colour."
      />
    );
  }
  return (
    <ul className="m-0 flex list-none flex-col gap-3 p-0">
      {[...items]
        .sort((a, b) => a.page - b.page || a.rects[0]!.y - b.rects[0]!.y)
        .map((h) => (
          <li key={h.id} className="lv-card flex flex-col gap-2 p-3">
            <button
              type="button"
              onClick={() => onPick(h)}
              className="rounded-control p-2 text-left"
              style={{ background: HIGHLIGHT_CSS[h.color] }}
            >
              <span className="block text-sm font-semibold">Page {h.page}</span>
              <span className="block">
                {h.text.length > 240 ? `${h.text.slice(0, 240)}…` : h.text}
              </span>
            </button>
            <textarea
              aria-label={`Note for the highlight on page ${h.page}`}
              className="lv-input min-h-16"
              placeholder="Add a note"
              maxLength={NOTE_LIMIT}
              defaultValue={h.note}
              onBlur={(e) => e.target.value !== h.note && onChange(h.id, { note: e.target.value })}
            />
            <div className="flex items-center justify-between gap-2">
              <ColorDots
                value={h.color}
                onPick={(c) => onChange(h.id, { color: c })}
                label="Colour"
              />
              <Button
                variant="ghost"
                size="sm"
                onClick={() => onRemove(h.id)}
                aria-label={`Delete the highlight on page ${h.page}`}
              >
                Delete
              </Button>
            </div>
          </li>
        ))}
    </ul>
  );
}

export function ColorDots({
  value,
  onPick,
  label,
}: {
  value?: HighlightColor;
  onPick: (c: HighlightColor) => void;
  label: string;
}) {
  return (
    <div role="group" aria-label={label} className="flex items-center gap-1">
      {HIGHLIGHT_COLORS.map((c) => (
        <button
          key={c}
          type="button"
          aria-label={`${label}: ${c}`}
          aria-pressed={value === c}
          onClick={() => onPick(c)}
          className="grid size-11 place-items-center rounded-full"
        >
          <span
            className={`block size-7 rounded-full border-2 ${value === c ? "border-fg" : "border-line"}`}
            style={{ background: HIGHLIGHT_CSS[c] }}
          />
        </button>
      ))}
    </div>
  );
}
