/** What the PDF reader remembers about each book. Everything here is plain data. */

/** A box on a page, as fractions (0 to 1) of the page's width and height, so it survives zoom. */
export interface Rect {
  x: number;
  y: number;
  w: number;
  h: number;
}

export const HIGHLIGHT_COLORS = ["yellow", "green", "blue", "pink", "orange", "purple"] as const;
export type HighlightColor = (typeof HIGHLIGHT_COLORS)[number];

export interface Highlight {
  id: string;
  /** 1-based page number. */
  page: number;
  rects: Rect[];
  text: string;
  color: HighlightColor;
  note: string;
  createdAt: string;
}

export const PEN_COLORS = ["black", "blue", "red", "green", "purple"] as const;
export type PenColor = (typeof PEN_COLORS)[number];
/** Pen thickness as a fraction of the page width, so it scales with zoom. */
export const PEN_WIDTHS = { thin: 0.0016, medium: 0.003, thick: 0.0065 } as const;
export type PenWidth = keyof typeof PEN_WIDTHS;
export const MAX_STROKES = 5000;

/** A freehand pen line on a page. Points are fractions (0 to 1) of the page's width and height. */
export interface Stroke {
  id: string;
  page: number;
  color: PenColor;
  width: PenWidth;
  points: [number, number][];
  createdAt: string;
}

export interface Bookmark {
  id: string;
  page: number;
  label: string;
  createdAt: string;
}

export const READER_THEMES = ["light", "sepia", "night"] as const;
export type ReaderTheme = (typeof READER_THEMES)[number];

/** Where the student stopped and how they like to read this book. */
export interface ReaderState {
  /** 1-based page at the top of the screen. */
  page: number;
  /** How far down that page the top of the screen is (0 to 1). */
  offset: number;
  /** 1 means the page fills the screen width. */
  zoom: number;
  theme: ReaderTheme;
}

export interface BookMeta {
  id: string;
  title: string;
  fileName: string;
  /** Bytes. */
  size: number;
  /** 0 until the book has been opened once (a locked book cannot be read before that). */
  pages: number;
  addedAt: string;
  openedAt: string | null;
  readSeconds: number;
  state: ReaderState;
  bookmarks: Bookmark[];
  highlights: Highlight[];
  /** Pen writing and drawing; missing on books saved before the pen existed. */
  strokes?: Stroke[];
  /** A small JPEG of page 1 as a data address, or null. */
  cover: string | null;
}

export const DEFAULT_STATE: ReaderState = { page: 1, offset: 0, zoom: 1, theme: "light" };
export const ZOOM_MIN = 0.5;
export const ZOOM_MAX = 4;
export const MAX_FILE_BYTES = 300 * 1024 * 1024;
export const NOTE_LIMIT = 1000;

export function clampZoom(z: number): number {
  if (!Number.isFinite(z)) return 1;
  return Math.round(Math.max(ZOOM_MIN, Math.min(ZOOM_MAX, z)) * 100) / 100;
}

export function clampPage(page: number, pages: number): number {
  if (!Number.isFinite(page) || pages < 1) return 1;
  return Math.max(1, Math.min(pages, Math.round(page)));
}

/** "Anatomy_Vol-2.pdf" becomes "Anatomy Vol 2". */
export function titleFromFile(fileName: string): string {
  const t = fileName
    .replace(/\.pdf$/i, "")
    .replace(/[_]+/g, " ")
    .replace(/\s+/g, " ")
    .trim();
  return t === "" ? "Untitled PDF" : t.slice(0, 120);
}

export function fileSize(bytes: number): string {
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) return `${Math.round(bytes / 1024)} KB`;
  if (bytes < 1024 * 1024 * 1024)
    return `${(bytes / 1024 / 1024).toFixed(bytes < 10 * 1024 * 1024 ? 1 : 0)} MB`;
  return `${(bytes / 1024 / 1024 / 1024).toFixed(1)} GB`;
}

/** Share of the book read, 0 to 100, from the page the student is on. */
export function progressPercent(state: ReaderState, pages: number): number {
  if (pages < 1) return 0;
  const done = (clampPage(state.page, pages) - 1 + Math.max(0, Math.min(1, state.offset))) / pages;
  return state.page >= pages && state.offset > 0.6 ? 100 : Math.round(done * 100);
}

/** True when the first bytes look like a PDF (a header may follow a few junk bytes). */
export function looksLikePdf(head: Uint8Array): boolean {
  const s = new TextDecoder("latin1").decode(head.subarray(0, 1024));
  return s.includes("%PDF-");
}
