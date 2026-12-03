import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { Button, Dialog, Field, Segmented } from "../../../ui-kit/index.ts";
import { BackIcon, BookmarkIcon, MoreIcon, SearchIcon, Spinner } from "../../../ui-kit/index.ts";
import { showToast } from "../../../core/toast.ts";
import {
  clampPage,
  clampZoom,
  READER_THEMES,
  type BookMeta,
  type Bookmark,
  type Highlight,
  type PenColor,
  type PenWidth,
  type Stroke,
  MAX_STROKES,
  type HighlightColor,
  type ReaderState,
  type ReaderTheme,
  type Rect,
} from "../domain/model.ts";
import {
  fitScale,
  pageTops,
  pagesNear,
  positionAt,
  scrollFor,
  type Size,
} from "../domain/layout.ts";
import { hitsOnPage, squash, type Hit } from "../domain/search.ts";
import { OpenError, type DocHandle } from "../engine/types.ts";
import { readBuffer } from "../data/readBuffer.ts";
import { usePdf } from "./context.tsx";
import { setFocusPage, setRenderingPaused } from "../engine/renderQueue.ts";
import { MarkupBar, PenIcon, type Tool } from "./MarkupBar.tsx";
import { PageView } from "./PageView.tsx";
import { Bookmarks, ColorDots, Contents, Highlights, Pages } from "./ReaderPanels.tsx";
import { SaveDialog, type SaveKind } from "./SaveDialog.tsx";
import { tighten, toPageRects } from "./marks.ts";
import { useReadingTime } from "./useReadingTime.ts";
import "./pdf.css";

type Phase = "loading" | "password" | "wrong" | "error" | "ready";
type Tab = "contents" | "pages" | "bookmarks" | "highlights";

const EMPTY: readonly Highlight[] = [];
const NO_STROKES: readonly Stroke[] = [];
const THEME_LABEL: Record<ReaderTheme, string> = { light: "Light", sepia: "Sepia", night: "Night" };

function awakePref(): boolean {
  try {
    return localStorage.getItem("learivo.pdf.awake") !== "0";
  } catch {
    return true;
  }
}

/** The reading screen: continuous scroll, zoom, search, highlights, bookmarks and contents. */
export default function Reader({ book, onExit }: { book: BookMeta; onExit: () => void }) {
  const { store, engine } = usePdf();
  const [phase, setPhase] = useState<Phase>("loading");
  const [failure, setFailure] = useState("");
  const [doc, setDoc] = useState<DocHandle | null>(null);
  const [sizes, setSizes] = useState<Size[]>([]);
  const [zoom, setZoom] = useState(book.state.zoom);
  const [renderZoom, setRenderZoom] = useState(book.state.zoom);
  const [theme, setTheme] = useState<ReaderTheme>(book.state.theme);
  const [page, setPage] = useState(book.state.page);
  const [chrome, setChrome] = useState(true);
  const [view, setView] = useState({ w: 0, h: 0 });
  const [range, setRange] = useState<[number, number]>([1, 3]);
  const [panel, setPanel] = useState<Tab | null>(null);
  const [display, setDisplay] = useState(false);
  const [awake, setAwake] = useState(awakePref);
  const [bookmarks, setBookmarks] = useState<Bookmark[]>(book.bookmarks);
  const [highlights, setHighlights] = useState<Highlight[]>(book.highlights);
  const [strokes, setStrokes] = useState<Stroke[]>(book.strokes ?? []);
  /** What a tap or drag on the page does: read, mark text, write or erase. */
  const [tool, setTool] = useState<Tool>("read");
  const [marking, setMarking] = useState(false);
  const [hlColor, setHlColor] = useState<HighlightColor>("yellow");
  const [penColor, setPenColor] = useState<PenColor>("blue");
  const [penWidth, setPenWidth] = useState<PenWidth>("medium");
  const [fingerDraws, setFingerDraws] = useState(true);
  /** What Undo takes back, most recent last. */
  const undo = useRef<({ add: string } | { erased: Stroke[] })[]>([]);
  const [selection, setSelection] = useState<string | null>(null);
  const [selBoxes, setSelBoxes] = useState<Rect[]>([]);
  const [picked, setPicked] = useState<string | null>(null);
  /** Which end of the screen the floating tools sit at: away from the text being worked on. */
  const [toolsLow, setToolsLow] = useState(false);
  const [save, setSave] = useState<{ kind: SaveKind; text: string; page: number } | null>(null);
  const [failedPages, setFailedPages] = useState(0);
  /** What a screen reader is told about the page: only after scrolling settles, never on every page flip. */
  const [spoken, setSpoken] = useState("");

  const scroller = useRef<HTMLDivElement>(null);
  const column = useRef<HTMLDivElement>(null);
  /** Where to put the sideways scroll after a zoom, so the zoom stays centred. */
  const pendingLeft = useRef<number | null>(null);
  const pos = useRef({ page: book.state.page, offset: book.state.offset });
  const restored = useRef(false);
  const saveTimer = useRef<ReturnType<typeof setTimeout>>(undefined);
  const latest = useRef({ zoom, theme, bookmarks, highlights, strokes, hlColor, tool });
  latest.current = { zoom, theme, bookmarks, highlights, strokes, hlColor, tool };

  // ---- opening the file -------------------------------------------------------------------
  const openWith = useCallback(
    async (password?: string) => {
      setPhase("loading");
      try {
        const blob = await store.data(book.id);
        if (!blob) throw new Error("This file is no longer stored on this device.");
        const handle = await engine.open(await readBuffer(blob), password);
        setDoc(handle);
        setPhase("ready");
        const patch: Partial<BookMeta> = { openedAt: new Date().toISOString() };
        if (book.pages !== handle.pages) patch.pages = handle.pages;
        void store.update(book.id, patch).catch(() => undefined);
      } catch (e) {
        if (e instanceof OpenError && e.reason === "password") setPhase("password");
        else if (e instanceof OpenError && e.reason === "wrong-password") setPhase("wrong");
        else {
          setFailure(e instanceof Error ? e.message : "This file could not be opened.");
          setPhase("error");
        }
      }
    },
    [store, engine, book.id, book.pages],
  );
  useEffect(() => {
    void openWith();
  }, [openWith]);
  useEffect(() => () => doc?.destroy(), [doc]);

  // ---- page sizes -------------------------------------------------------------------------
  useEffect(() => {
    if (!doc) return;
    let stop = false;
    void (async () => {
      const first = await doc.page(1);
      const all: Size[] = Array.from({ length: doc.pages }, () => first.size);
      if (stop) return;
      setSizes(all.slice());
      let changed = false;
      for (let i = 2; i <= doc.pages && !stop; i++) {
        const s = (await doc.page(i)).size;
        const old = all[i - 1]!;
        if (s.width !== old.width || s.height !== old.height) {
          all[i - 1] = s;
          changed = true;
        }
        if (i % 30 === 0 || i === doc.pages) {
          if (changed) setSizes(all.slice());
          changed = false;
          await new Promise((r) => setTimeout(r, 0));
        }
      }
    })().catch(() => undefined);
    return () => {
      stop = true;
    };
  }, [doc]);

  // ---- layout -----------------------------------------------------------------------------
  useEffect(() => {
    const el = scroller.current;
    if (!el) return;
    const read = () => setView({ w: el.clientWidth, h: el.clientHeight });
    read();
    if (typeof ResizeObserver === "undefined") return;
    const ro = new ResizeObserver(read);
    ro.observe(el);
    return () => ro.disconnect();
  }, [phase]);

  const vw = view.w || 360;
  const vh = view.h || 640;
  const layout = useMemo(() => pageTops(sizes, vw, zoom), [sizes, vw, zoom]);

  const refreshRange = useCallback(() => {
    const el = scroller.current;
    if (!el || sizes.length === 0) return;
    const [a, b] = pagesNear(layout.tops, layout.heights, el.scrollTop, vh, vh);
    setRange((r) => (r[0] === a && r[1] === b ? r : [a, b]));
    let p = positionAt(layout.tops, layout.heights, el.scrollTop);
    // At the very bottom the last page counts, even when it is too short to reach the top of the screen.
    if (
      el.scrollHeight > el.clientHeight &&
      el.scrollTop + el.clientHeight >= el.scrollHeight - 2
    ) {
      p = {
        page: sizes.length,
        offset: Math.max(p.offset, p.page === sizes.length ? p.offset : 0),
      };
    }
    pos.current = p;
    setPage((old) => (old === p.page ? old : p.page));
  }, [layout, sizes.length, vh]);

  // After the layout changes (zoom, real page sizes, first open) put the student back where they were.
  useEffect(() => {
    const el = scroller.current;
    if (!el || sizes.length === 0) return;
    const target = restored.current
      ? pos.current
      : { page: clampPage(book.state.page, sizes.length), offset: book.state.offset };
    el.scrollTop = scrollFor(layout.tops, layout.heights, target.page, target.offset);
    if (pendingLeft.current !== null) {
      el.scrollLeft = Math.max(0, pendingLeft.current);
      pendingLeft.current = null;
    }
    restored.current = true;
    refreshRange();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [layout]);

  // The page nearest the reader is drawn first.
  useEffect(() => setFocusPage(page), [page]);

  // Draw at the new zoom a moment after the student stops pinching.
  useEffect(() => {
    const t = setTimeout(() => setRenderZoom(zoom), 80);
    return () => clearTimeout(t);
  }, [zoom]);

  // ---- saving where the student is ---------------------------------------------------------
  const flushState = useCallback(() => {
    const s: ReaderState = {
      page: pos.current.page,
      offset: Math.round(pos.current.offset * 1000) / 1000,
      zoom: latest.current.zoom,
      theme: latest.current.theme,
    };
    void store.update(book.id, { state: s }).catch(() => undefined);
  }, [store, book.id]);
  const queueSave = useCallback(() => {
    clearTimeout(saveTimer.current);
    saveTimer.current = setTimeout(flushState, 700);
  }, [flushState]);
  useEffect(
    () => () => {
      clearTimeout(saveTimer.current);
      if (restored.current) flushState();
    },
    [flushState],
  );
  useEffect(() => {
    if (restored.current) queueSave();
  }, [zoom, theme, queueSave]);

  useReadingTime(
    phase === "ready",
    book.readSeconds,
    useCallback(
      (total) => void store.update(book.id, { readSeconds: total }).catch(() => undefined),
      [store, book.id],
    ),
  );

  // A fast scroll (a fling) only shows pages flying past, so drawing waits until it slows or stops.
  const anchor = useRef({ t: 0, y: 0 });
  const settle = useRef<ReturnType<typeof setTimeout> | undefined>(undefined);
  const onScroll = useCallback(() => {
    const el = scroller.current;
    if (el) {
      // Speed over a tenth of a second, so one odd frame does not flip drawing on and off.
      const now = performance.now();
      const dt = now - anchor.current.t;
      if (dt >= 100) {
        const speed = dt < 400 ? Math.abs(el.scrollTop - anchor.current.y) / dt : 0; // px per ms
        if (speed > 1.2) setRenderingPaused(true);
        else if (speed < 0.8) setRenderingPaused(false);
        anchor.current = { t: now, y: el.scrollTop };
      }
      clearTimeout(settle.current);
      settle.current = setTimeout(() => setRenderingPaused(false), 120);
    }
    refreshRange();
    queueSave();
  }, [refreshRange, queueSave]);
  useEffect(
    () => () => {
      clearTimeout(settle.current);
      setRenderingPaused(false);
    },
    [],
  );

  // ---- pinch to zoom ------------------------------------------------------------------------
  useEffect(() => {
    const el = scroller.current;
    if (!el) return;
    let start: { dist: number; zoom: number; target: number } | null = null;
    const dist = (t: TouchList) =>
      Math.hypot(t[0]!.clientX - t[1]!.clientX, t[0]!.clientY - t[1]!.clientY);
    const down = (e: TouchEvent) => {
      if (e.touches.length === 2) {
        const z = latest.current.zoom;
        start = { dist: dist(e.touches), zoom: z, target: z };
      }
    };
    // While the fingers move, the pages are only stretched on the graphics chip (cheap and smooth);
    // the real layout and the sharp redraw happen once, when the fingers lift.
    const move = (e: TouchEvent) => {
      if (!start || e.touches.length !== 2) return;
      e.preventDefault();
      start.target = clampZoom(start.zoom * (dist(e.touches) / start.dist));
      const col = column.current;
      if (!col) return;
      col.style.transformOrigin = `${el.scrollLeft + el.clientWidth / 2 - col.offsetLeft}px ${el.scrollTop - col.offsetTop}px`;
      col.style.willChange = "transform";
      col.style.transform = `scale(${start.target / start.zoom})`;
    };
    const up = (e: TouchEvent) => {
      if (!start || e.touches.length >= 2) return;
      const s = start;
      start = null;
      const col = column.current;
      if (col) {
        col.style.transform = "";
        col.style.transformOrigin = "";
        col.style.willChange = "";
      }
      if (s.target !== s.zoom) {
        pendingLeft.current =
          (el.scrollLeft + el.clientWidth / 2) * (s.target / s.zoom) - el.clientWidth / 2;
        setZoom(s.target);
        setRenderZoom(s.target); // draw sharp straight away: the fingers have already settled it
      }
    };
    el.addEventListener("touchstart", down, { passive: true });
    el.addEventListener("touchmove", move, { passive: false });
    el.addEventListener("touchend", up, { passive: true });
    el.addEventListener("touchcancel", up, { passive: true });
    return () => {
      el.removeEventListener("touchstart", down);
      el.removeEventListener("touchmove", move);
      el.removeEventListener("touchend", up);
      el.removeEventListener("touchcancel", up);
    };
  }, [phase]);

  useEffect(() => {
    if (phase !== "ready") return;
    const t = setTimeout(() => setSpoken(`Page ${page} of ${doc?.pages ?? book.pages}`), 700);
    return () => clearTimeout(t);
  }, [page, phase, doc, book.pages]);

  // ---- keyboard ---------------------------------------------------------------------------------
  function onKeyDown(e: React.KeyboardEvent) {
    if (e.ctrlKey || e.metaKey || e.altKey) return;
    if (e.key === "+" || e.key === "=") setZoom((z) => clampZoom(z * 1.25));
    else if (e.key === "-") setZoom((z) => clampZoom(z / 1.25));
    else if (e.key === "0") setZoom(1);
    else if (e.key === "/") {
      e.preventDefault();
      setChrome(true);
      setSearching(true);
    } else if (e.key === "Home") goTo(1);
    else if (e.key === "End") goTo(sizes.length);
    else return;
    if (e.key === "Home" || e.key === "End") e.preventDefault();
  }

  // ---- keep the screen on --------------------------------------------------------------------
  useEffect(() => {
    if (!awake || phase !== "ready") return;
    type Lock = { release: () => Promise<void> };
    const nav = navigator as Navigator & { wakeLock?: { request: (t: "screen") => Promise<Lock> } };
    if (!nav.wakeLock) return;
    let lock: Lock | null = null;
    let live = true;
    const take = () => {
      if (document.visibilityState !== "visible") return;
      nav.wakeLock!.request("screen").then(
        (l) => (live ? (lock = l) : void l.release()),
        () => undefined,
      );
    };
    take();
    document.addEventListener("visibilitychange", take);
    return () => {
      live = false;
      document.removeEventListener("visibilitychange", take);
      void lock?.release().catch(() => undefined);
    };
  }, [awake, phase]);

  // ---- text selection ------------------------------------------------------------------------
  useEffect(() => {
    const onSel = () => {
      const s = document.getSelection();
      const sc = scroller.current;
      if (!s || s.isCollapsed || !sc || !s.anchorNode || !sc.contains(s.anchorNode)) {
        setSelection(null);
        setSelBoxes([]);
        return;
      }
      const text = squash(s.toString());
      setSelection(text === "" ? null : text);
      setPicked(null);
      const first = s.getRangeAt(0).getBoundingClientRect?.();
      if (first) setToolsLow(first.top < window.innerHeight / 2);
      // Our own slim selection stripes, drawn in the scroller's own coordinates so they scroll with it.
      const box = sc.getBoundingClientRect();
      const raw =
        typeof s.getRangeAt(0).getClientRects === "function"
          ? [...s.getRangeAt(0).getClientRects()]
          : [];
      setSelBoxes(
        tighten(
          raw
            .filter((r) => r.width >= 1 && r.height >= 1)
            .map((r) => ({
              x: r.left - box.left + sc.scrollLeft,
              y: r.top - box.top + sc.scrollTop,
              w: r.width,
              h: r.height,
            })),
        ),
      );
    };
    document.addEventListener("selectionchange", onSel);
    return () => document.removeEventListener("selectionchange", onSel);
  }, []);

  // In highlight mode, marking text is the whole job: once the selection settles it is highlighted.
  useEffect(() => {
    if (tool !== "highlight" || !selection) return;
    const t = setTimeout(() => {
      if (latest.current.tool === "highlight") highlightSelection(latest.current.hlColor);
    }, 450);
    return () => clearTimeout(t);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tool, selection]);

  // ---- going to a page -----------------------------------------------------------------------
  const goTo = useCallback(
    (n: number, offset = 0) => {
      const el = scroller.current;
      if (!el || sizes.length === 0) return;
      const p = clampPage(n, sizes.length);
      el.scrollTop = scrollFor(layout.tops, layout.heights, p, offset);
      refreshRange();
      queueSave();
    },
    [layout, sizes.length, refreshRange, queueSave],
  );

  // ---- bookmarks and highlights ----------------------------------------------------------------
  const persistMarks = (patch: Partial<BookMeta>) =>
    void store.update(book.id, patch).catch(() => showToast("Could not save this on the device."));
  const bookmarkHere = bookmarks.find((b) => b.page === page);
  function toggleBookmark() {
    const next = bookmarkHere
      ? bookmarks.filter((b) => b.id !== bookmarkHere.id)
      : [
          ...bookmarks,
          { id: crypto.randomUUID(), page, label: "", createdAt: new Date().toISOString() },
        ];
    setBookmarks(next);
    persistMarks({ bookmarks: next });
    showToast(bookmarkHere ? "Bookmark removed" : `Bookmarked page ${page}`);
  }
  function removeBookmark(id: string) {
    const next = bookmarks.filter((b) => b.id !== id);
    setBookmarks(next);
    persistMarks({ bookmarks: next });
  }
  function highlightSelection(color: HighlightColor) {
    const s = document.getSelection();
    if (!s || s.rangeCount === 0) return;
    const range = s.getRangeAt(0);
    const start =
      range.startContainer instanceof Element
        ? range.startContainer
        : range.startContainer.parentElement;
    const pageEl = start?.closest<HTMLElement>("[data-page]");
    if (!pageEl) return;
    const box = pageEl.getBoundingClientRect();
    const rects = toPageRects(
      [...range.getClientRects()].filter((b) => b.bottom > box.top && b.top < box.bottom),
      box,
    );
    if (rects.length === 0) return showToast("Could not mark that text. Select it again.");
    const h: Highlight = {
      id: crypto.randomUUID(),
      page: Number(pageEl.dataset.page),
      rects,
      text: squash(s.toString()).slice(0, 2000),
      color,
      note: "",
      createdAt: new Date().toISOString(),
    };
    const next = [...highlights, h];
    setHighlights(next);
    persistMarks({ highlights: next });
    s.removeAllRanges();
    showToast("Highlighted", {
      label: "Undo",
      run: () => {
        const back = latest.current.highlights.filter((x) => x.id !== h.id);
        setHighlights(back);
        persistMarks({ highlights: back });
      },
    });
  }
  /** The highlight under a tap, if any (a little slack, since marker strokes are slim). */
  function highlightAt(e: React.MouseEvent): Highlight | undefined {
    const el = (e.target as Element).closest<HTMLElement>("[data-page]");
    if (!el) return undefined;
    const box = el.getBoundingClientRect();
    if (box.width <= 0 || box.height <= 0) return undefined;
    const fx = (e.clientX - box.left) / box.width;
    const fy = (e.clientY - box.top) / box.height;
    const n = Number(el.dataset.page);
    const pad = 0.006;
    return highlights.find(
      (h) =>
        h.page === n &&
        h.rects.some(
          (r) =>
            fx >= r.x - pad && fx <= r.x + r.w + pad && fy >= r.y - pad && fy <= r.y + r.h + pad,
        ),
    );
  }
  function changeHighlight(id: string, patch: Partial<Pick<Highlight, "note" | "color">>) {
    const next = highlights.map((h) => (h.id === id ? { ...h, ...patch } : h));
    setHighlights(next);
    persistMarks({ highlights: next });
  }
  function removeHighlight(id: string) {
    const next = highlights.filter((h) => h.id !== id);
    setHighlights(next);
    persistMarks({ highlights: next });
  }
  function addStroke(st: Stroke) {
    if (latest.current.strokes.length >= MAX_STROKES)
      return showToast("This book has a lot of writing already. Erase some to add more.");
    const next = [...latest.current.strokes, st];
    setStrokes(next);
    undo.current.push({ add: st.id });
    persistMarks({ strokes: next });
  }
  function eraseStrokes(ids: string[]) {
    const gone = latest.current.strokes.filter((x) => ids.includes(x.id));
    if (gone.length === 0) return;
    const next = latest.current.strokes.filter((x) => !ids.includes(x.id));
    setStrokes(next);
    undo.current.push({ erased: gone });
    persistMarks({ strokes: next });
  }
  function undoInk() {
    const last = undo.current.pop();
    if (!last) return showToast("Nothing to undo");
    const cur = latest.current.strokes;
    const next = "add" in last ? cur.filter((x) => x.id !== last.add) : [...cur, ...last.erased];
    setStrokes(next);
    persistMarks({ strokes: next });
  }
  const act = useRef({ addStroke, eraseStrokes });
  act.current = { addStroke, eraseStrokes };
  // Steady functions, so a page is not redrawn just because the screen around it changed.
  const onStroke = useCallback((x: Stroke) => act.current.addStroke(x), []);
  const onErase = useCallback((ids: string[]) => act.current.eraseStrokes(ids), []);
  const onSize = useCallback(() => undefined, []);
  const onFail = useCallback(() => setFailedPages((c) => c + 1), []);
  const strokesByPage = useMemo(() => {
    const m = new Map<number, Stroke[]>();
    for (const x of strokes) m.set(x.page, [...(m.get(x.page) ?? []), x]);
    return m;
  }, [strokes]);
  const byPage = useMemo(() => {
    const m = new Map<number, Highlight[]>();
    for (const h of highlights) m.set(h.page, [...(m.get(h.page) ?? []), h]);
    return m;
  }, [highlights]);

  async function copySelection() {
    try {
      await navigator.clipboard.writeText(selection ?? "");
      showToast("Copied");
    } catch {
      showToast("Could not copy. Use the phone's own Copy button.");
    }
  }
  function startSave(kind: SaveKind) {
    const s = document.getSelection();
    const start = s?.rangeCount ? s.getRangeAt(0).startContainer : null;
    const el = start instanceof Element ? start : start?.parentElement;
    const n = Number(el?.closest<HTMLElement>("[data-page]")?.dataset.page ?? page);
    setSave({ kind, text: selection ?? "", page: n });
    s?.removeAllRanges();
  }

  // ---- search ------------------------------------------------------------------------------------
  const [searching, setSearching] = useState(false);
  const [query, setQuery] = useState("");
  const [asked, setAsked] = useState("");
  const [hits, setHits] = useState<Hit[]>([]);
  const [current, setCurrent] = useState(0);
  const [progress, setProgress] = useState<number | null>(null);
  const [results, setResults] = useState(false);
  const texts = useRef(new Map<number, string>());
  const run = useRef(0);

  async function search(e?: React.FormEvent) {
    e?.preventDefault();
    const q = squash(query);
    const id = ++run.current;
    setAsked(q);
    setHits([]);
    setCurrent(0);
    if (!doc || q.length < 2) return setProgress(null);
    const found: Hit[] = [];
    for (let n = 1; n <= doc.pages; n++) {
      if (run.current !== id) return;
      let t = texts.current.get(n);
      if (t === undefined) {
        t = await (await doc.page(n)).plain().catch(() => "");
        texts.current.set(n, t);
      }
      const here = hitsOnPage(n, t, q);
      if (here.length > 0) {
        found.push(...here);
        setHits(found.slice(0, 1000));
        if (found.length === here.length) goTo(n);
      }
      if (n % 10 === 0) {
        setProgress(n / doc.pages);
        await new Promise((r) => setTimeout(r, 0));
      }
      if (found.length >= 1000) break;
    }
    if (run.current === id) setProgress(null);
  }
  function stepHit(delta: number) {
    if (hits.length === 0) return;
    const i = (current + delta + hits.length) % hits.length;
    setCurrent(i);
    goTo(hits[i]!.page);
    setTimeout(
      () =>
        scroller.current?.querySelector(".pdf-mark-active")?.scrollIntoView({ block: "center" }),
      350,
    );
  }
  function closeSearch() {
    run.current++;
    setSearching(false);
    setAsked("");
    setHits([]);
    setProgress(null);
  }
  const hitHere = hits[current];

  // ---- screen -------------------------------------------------------------------------------------
  const pageNodes: React.ReactNode[] = [];
  if (phase === "ready" && doc && sizes.length > 0) {
    const [a, b] = range;
    for (let n = Math.max(1, a); n <= Math.min(sizes.length, b); n++) {
      const size = sizes[n - 1]!;
      const fit = fitScale(vw, size);
      pageNodes.push(
        <PageView
          key={n}
          doc={doc}
          n={n}
          width={size.width * fit * zoom}
          height={size.height * fit * zoom}
          scale={fit * renderZoom}
          live
          theme={theme}
          highlights={byPage.get(n) ?? EMPTY}
          strokes={strokesByPage.get(n) ?? NO_STROKES}
          tool={tool === "pen" || tool === "eraser" ? tool : null}
          penColor={penColor}
          penWidth={penWidth}
          fingerDraws={fingerDraws}
          onStroke={onStroke}
          onErase={onErase}
          query={asked}
          activeHit={hitHere?.page === n ? hitHere.nth : -1}
          onSize={onSize}
          onFail={onFail}
        />,
      );
    }
  }
  const topSpace = range[0] > 1 ? Math.max(0, (layout.tops[range[0] - 1] ?? 0) - 24) : 0;
  const lastShown = Math.min(sizes.length, range[1]);
  const bottomSpace =
    lastShown < sizes.length
      ? Math.max(
          0,
          layout.total -
            ((layout.tops[lastShown - 1] ?? 0) + (layout.heights[lastShown - 1] ?? 0)) -
            24,
        )
      : 0;
  const bar = "bg-surface-1 text-fg";
  const total = doc?.pages ?? book.pages;

  return (
    <div
      className="fixed inset-0 z-30 flex flex-col bg-surface-3 text-fg"
      style={
        theme === "night"
          ? { background: "#0e0e0e" }
          : theme === "sepia"
            ? { background: "#d9cba8" }
            : undefined
      }
      aria-label={`Reading ${book.title}`}
    >
      {chrome &&
        (searching ? (
          <form
            onSubmit={search}
            className={`flex items-center gap-1 border-b border-line px-2 py-1.5 ${bar}`}
            role="search"
          >
            <Button variant="ghost" size="sm" onClick={closeSearch} aria-label="Close search">
              <BackIcon size={20} />
            </Button>
            <input
              className="lv-input min-w-0 flex-1"
              type="search"
              aria-label="Search in this book"
              placeholder="Search in this book"
              autoFocus
              value={query}
              onChange={(e) => setQuery(e.target.value)}
            />
            <Button type="submit" size="sm" aria-label="Search">
              <SearchIcon size={18} />
            </Button>
          </form>
        ) : (
          <div className={`flex items-center gap-1 border-b border-line px-2 py-1.5 ${bar}`}>
            <Button variant="ghost" size="sm" onClick={onExit} aria-label="Back to your PDFs">
              <BackIcon size={20} />
            </Button>
            <h1 className="m-0 min-w-0 flex-1 truncate text-base font-semibold">{book.title}</h1>
            <Button
              variant="ghost"
              size="sm"
              onClick={() => setSearching(true)}
              aria-label="Search in this book"
            >
              <SearchIcon size={20} />
            </Button>
            <Button
              variant="ghost"
              size="sm"
              onClick={() => {
                setMarking((m) => !m);
                setTool("read");
              }}
              aria-pressed={marking}
              aria-label="Mark up: highlight and write"
            >
              <PenIcon size={20} />
            </Button>
            <Button
              variant="ghost"
              size="sm"
              onClick={toggleBookmark}
              aria-pressed={!!bookmarkHere}
              aria-label={bookmarkHere ? "Remove bookmark from this page" : "Bookmark this page"}
            >
              <BookmarkIcon size={20} fill={bookmarkHere ? "currentColor" : "none"} />
            </Button>
            <Button
              variant="ghost"
              size="sm"
              onClick={() => setPanel("contents")}
              aria-label="Contents, pages, bookmarks and highlights"
            >
              <MoreIcon size={20} />
            </Button>
          </div>
        ))}
      {chrome && marking && phase === "ready" && (
        <MarkupBar
          tool={tool}
          onTool={setTool}
          hlColor={hlColor}
          onHlColor={setHlColor}
          penColor={penColor}
          onPenColor={setPenColor}
          penWidth={penWidth}
          onPenWidth={setPenWidth}
          fingerDraws={fingerDraws}
          onFingerDraws={setFingerDraws}
          onUndo={undoInk}
        />
      )}
      <p role="status" className="sr-only">
        {spoken}
      </p>
      {chrome && searching && asked.length >= 2 && (
        <div
          className={`flex items-center gap-2 border-b border-line px-3 py-1 text-sm ${bar}`}
          role="status"
        >
          <span className="flex-1">
            {progress !== null
              ? `Searching… ${Math.round(progress * 100)}% — ${hits.length} found`
              : hits.length === 0
                ? "No matches. Scanned books have no text to search."
                : `Match ${current + 1} of ${hits.length}`}
          </span>
          <Button
            variant="ghost"
            size="sm"
            onClick={() => stepHit(-1)}
            disabled={hits.length === 0}
            aria-label="Previous match"
          >
            Previous
          </Button>
          <Button
            variant="ghost"
            size="sm"
            onClick={() => stepHit(1)}
            disabled={hits.length === 0}
            aria-label="Next match"
          >
            Next
          </Button>
          <Button
            variant="ghost"
            size="sm"
            onClick={() => setResults(true)}
            disabled={hits.length === 0}
          >
            List
          </Button>
        </div>
      )}

      {phase === "ready" ? (
        <div
          ref={scroller}
          role="region"
          aria-label={`Pages of ${book.title}`}
          tabIndex={0}
          onKeyDown={onKeyDown}
          className="pdf-scroller relative min-h-0 flex-1 overflow-auto"
          onScroll={onScroll}
          onClick={(e) => {
            if (tool === "pen" || tool === "eraser") return;
            if (document.getSelection()?.toString()) return;
            const hit = highlightAt(e);
            if (hit) {
              setPicked(hit.id);
              setToolsLow(e.clientY < window.innerHeight / 2);
            } else {
              setPicked(null);
              if (tool === "read") setChrome((c) => !c);
            }
          }}
        >
          {selBoxes.map((r, i) => (
            <div
              key={i}
              className="pdf-sel"
              aria-hidden
              style={{ left: r.x, top: r.y, width: r.w, height: r.h }}
            />
          ))}
          <div ref={column} className="pdf-column" style={{ gap: 12 }}>
            {topSpace > 0 && <div style={{ height: topSpace }} aria-hidden />}
            {pageNodes}
            {bottomSpace > 0 && <div style={{ height: bottomSpace }} aria-hidden />}
          </div>
          {failedPages > 0 && (
            <p role="status" className="px-4 pb-4 text-center text-sm text-muted">
              Some pages could not be drawn.
            </p>
          )}
        </div>
      ) : (
        <div className="grid min-h-0 flex-1 place-items-center overflow-auto p-6">
          {phase === "loading" && (
            <div role="status" className="flex flex-col items-center gap-3 text-muted">
              <Spinner size={28} />
              <span>Opening {book.title}…</span>
            </div>
          )}
          {(phase === "password" || phase === "wrong") && (
            <PasswordForm wrong={phase === "wrong"} onSubmit={openWith} onCancel={onExit} />
          )}
          {phase === "error" && (
            <div role="alert" className="flex max-w-sm flex-col items-center gap-3 text-center">
              <p className="font-semibold">Could not open this PDF</p>
              <p className="text-muted">{failure}</p>
              <Button onClick={onExit}>Back to your PDFs</Button>
            </div>
          )}
        </div>
      )}

      {selection && phase === "ready" && tool !== "highlight" && (
        <div
          role="toolbar"
          aria-label="Selected text"
          className="absolute inset-x-2 z-10 flex flex-wrap items-center justify-center gap-1 rounded-card border border-line bg-surface-1 p-1 shadow-lg"
          style={toolsLow ? { bottom: chrome ? 76 : 12 } : { top: chrome ? 64 : 12 }}
        >
          <ColorDots label="Highlight" onPick={highlightSelection} />
          <Button variant="secondary" size="sm" onClick={copySelection}>
            Copy
          </Button>
          <Button variant="secondary" size="sm" onClick={() => startSave("flashcard")}>
            Flashcard
          </Button>
          <Button variant="secondary" size="sm" onClick={() => startSave("term")}>
            Glossary
          </Button>
        </div>
      )}

      {picked && !selection && highlights.some((h) => h.id === picked) && (
        <div
          role="toolbar"
          aria-label="Highlight"
          className="absolute inset-x-2 z-10 flex flex-wrap items-center justify-center gap-1 rounded-card border border-line bg-surface-1 p-1 shadow-lg"
          style={toolsLow ? { bottom: chrome ? 76 : 12 } : { top: chrome ? 64 : 12 }}
        >
          <ColorDots
            label="Change colour"
            value={highlights.find((h) => h.id === picked)?.color}
            onPick={(c) => changeHighlight(picked, { color: c })}
          />
          <Button
            variant="secondary"
            size="sm"
            onClick={() => (setPicked(null), setPanel("highlights"))}
          >
            Note
          </Button>
          <Button
            variant="danger"
            size="sm"
            onClick={() => {
              removeHighlight(picked);
              setPicked(null);
              showToast("Highlight removed");
            }}
          >
            Remove highlight
          </Button>
          <Button variant="ghost" size="sm" onClick={() => setPicked(null)}>
            Close
          </Button>
        </div>
      )}

      {chrome && phase === "ready" && total > 0 && (
        <div className={`flex items-center gap-2 border-t border-line px-3 py-2 ${bar}`}>
          <span className="w-20 shrink-0 text-sm font-semibold tabular-nums">
            {page} / {total}
          </span>
          <input
            type="range"
            aria-label="Go to page"
            className="h-11 min-w-0 flex-1"
            min={1}
            max={total}
            value={Math.min(page, total)}
            onChange={(e) => goTo(Number(e.target.value))}
          />
          <Button variant="ghost" size="sm" onClick={() => setDisplay(true)}>
            Display
          </Button>
        </div>
      )}

      <Dialog open={panel !== null} title={book.title} onClose={() => setPanel(null)}>
        <div className="flex flex-col gap-3">
          <Segmented
            label="Browse"
            hideLabel
            value={panel ?? "contents"}
            options={[
              { value: "contents", label: "Contents" },
              { value: "pages", label: "Pages" },
              {
                value: "bookmarks",
                label: `Bookmarks${bookmarks.length ? ` (${bookmarks.length})` : ""}`,
              },
              {
                value: "highlights",
                label: `Highlights${highlights.length ? ` (${highlights.length})` : ""}`,
              },
            ]}
            onChange={(v) => setPanel(v as Tab)}
          />
          {doc && panel === "contents" && (
            <Contents doc={doc} onPick={(n) => (setPanel(null), goTo(n))} />
          )}
          {doc && panel === "pages" && (
            <Pages doc={doc} current={page} onPick={(n) => (setPanel(null), goTo(n))} />
          )}
          {panel === "bookmarks" && (
            <Bookmarks
              items={bookmarks}
              onPick={(n) => (setPanel(null), goTo(n))}
              onRemove={removeBookmark}
            />
          )}
          {panel === "highlights" && (
            <Highlights
              items={highlights}
              onPick={(h) => (
                setPanel(null),
                goTo(h.page, Math.max(0, (h.rects[0]?.y ?? 0) - 0.05))
              )}
              onChange={changeHighlight}
              onRemove={removeHighlight}
            />
          )}
        </div>
      </Dialog>

      <Dialog open={display} title="Display" onClose={() => setDisplay(false)} variant="modal">
        <div className="flex flex-col gap-4">
          <Segmented
            label="Page colour"
            value={theme}
            options={READER_THEMES.map((t) => ({ value: t, label: THEME_LABEL[t] }))}
            onChange={(v) => setTheme(v as ReaderTheme)}
          />
          <div className="flex flex-col gap-1.5">
            <span className="text-sm font-semibold">Zoom: {Math.round(zoom * 100)}%</span>
            <div className="flex gap-2">
              <Button
                variant="secondary"
                onClick={() => setZoom((z) => clampZoom(z / 1.25))}
                aria-label="Zoom out"
              >
                −
              </Button>
              <Button variant="secondary" onClick={() => setZoom(1)}>
                Fit width
              </Button>
              <Button
                variant="secondary"
                onClick={() => setZoom((z) => clampZoom(z * 1.25))}
                aria-label="Zoom in"
              >
                +
              </Button>
            </div>
          </div>
          <label className="flex min-h-11 items-center gap-3">
            <input
              type="checkbox"
              className="size-5"
              checked={awake}
              onChange={(e) => {
                setAwake(e.target.checked);
                try {
                  localStorage.setItem("learivo.pdf.awake", e.target.checked ? "1" : "0");
                } catch {
                  /* not saved */
                }
              }}
            />
            Keep the screen on while reading
          </label>
          <p className="text-sm text-muted">
            Tap a page to hide or show the bars. Pinch to zoom. With a keyboard: arrow keys, Page Up
            and Page Down scroll; + and − zoom, 0 fits the width, / searches, Home and End jump.
          </p>
        </div>
      </Dialog>

      <Dialog open={results} title={`${hits.length} matches`} onClose={() => setResults(false)}>
        <ul className="m-0 flex list-none flex-col gap-1 p-0">
          {hits.map((h, i) => (
            <li key={`${h.page}-${h.nth}`}>
              <button
                type="button"
                className="flex w-full flex-col gap-0.5 rounded-control p-2 text-left hover:bg-surface-2"
                onClick={() => {
                  setResults(false);
                  setCurrent(i);
                  goTo(h.page);
                }}
              >
                <span className="text-sm font-semibold text-muted">Page {h.page}</span>
                <span>{h.snippet}</span>
              </button>
            </li>
          ))}
        </ul>
      </Dialog>

      {save && (
        <SaveDialog
          kind={save.kind}
          text={save.text}
          source={`${book.title}, page ${save.page}`}
          onClose={() => setSave(null)}
        />
      )}
    </div>
  );
}

function PasswordForm({
  wrong,
  onSubmit,
  onCancel,
}: {
  wrong: boolean;
  onSubmit: (password: string) => void;
  onCancel: () => void;
}) {
  const [pw, setPw] = useState("");
  return (
    <form
      className="flex w-full max-w-sm flex-col gap-3"
      onSubmit={(e) => {
        e.preventDefault();
        onSubmit(pw);
      }}
    >
      <h2 className="m-0 text-lg font-bold">This PDF is locked</h2>
      <Field
        label="Password"
        type="password"
        autoFocus
        value={pw}
        onChange={(e) => setPw(e.target.value)}
        error={wrong ? "That password is not right." : undefined}
        hint="Used only to open this file on your phone. It is not saved."
      />
      <div className="flex gap-2">
        <Button type="submit" disabled={pw === ""}>
          Open
        </Button>
        <Button variant="ghost" onClick={onCancel}>
          Cancel
        </Button>
      </div>
    </form>
  );
}
