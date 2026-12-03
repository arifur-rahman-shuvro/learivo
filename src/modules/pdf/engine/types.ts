/**
 * The reader talks to PDFs only through these types. The real engine is pdf.js (pdfjs.ts); tests
 * use a small fake, so the screens can be checked without drawing real pages.
 */

export interface PageSize {
  /** At scale 1, in PDF points. */
  width: number;
  height: number;
}

/** Work that can be stopped, for example when the page has scrolled away. */
export interface Job {
  done: Promise<void>;
  cancel(): void;
}

export interface PageHandle {
  size: PageSize;
  /** Draws the page into the canvas at `scale` (CSS pixels per point) and device pixel ratio `dpr`. */
  /**
   * `filter` is a CSS filter list to bake into the pixels (night or sepia). `keepOld` says the canvas
   * already shows this page, so draw out of sight and swap when finished instead of going blank.
   */
  draw(
    canvas: HTMLCanvasElement,
    scale: number,
    dpr: number,
    opts?: { filter?: string; keepOld?: boolean },
  ): Job;
  /** Fills `container` with selectable (invisible) text over the page. */
  text(container: HTMLElement, scale: number): Job;
  /** The page's plain text, for search. */
  plain(): Promise<string>;
}

export interface OutlineItem {
  title: string;
  /** 1-based page, or null when the entry points outside the book. */
  page: number | null;
  children: OutlineItem[];
}

export interface DocHandle {
  pages: number;
  page(n: number): Promise<PageHandle>;
  outline(): Promise<OutlineItem[]>;
  destroy(): void;
}

export type OpenFailure = "password" | "wrong-password" | "damaged";

export class OpenError extends Error {
  constructor(readonly reason: OpenFailure) {
    super(
      reason === "password"
        ? "This PDF is locked. Enter its password."
        : reason === "wrong-password"
          ? "That password is not right."
          : "This file could not be read as a PDF.",
    );
  }
}

export interface PdfEngine {
  open(data: ArrayBuffer, password?: string): Promise<DocHandle>;
}
