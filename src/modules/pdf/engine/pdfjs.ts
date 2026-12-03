import type { DocHandle, Job, OutlineItem, PageHandle, PdfEngine } from "./types.ts";
import { OpenError } from "./types.ts";

type Lib = typeof import("pdfjs-dist");
let lib: Promise<Lib> | null = null;

/** Loads pdf.js (and its worker, from this site only) the first time a PDF is opened. */
function load(): Promise<Lib> {
  lib ??= (async () => {
    const [pdfjs, worker] = await Promise.all([
      import("pdfjs-dist"),
      import("pdfjs-dist/build/pdf.worker.min.mjs?url"),
    ]);
    pdfjs.GlobalWorkerOptions.workerSrc = worker.default;
    return pdfjs;
  })();
  return lib;
}

const swallow = (e: unknown) => {
  // A job stopped on purpose rejects with an exception named after the library's own class.
  if (e instanceof Error && /Cancel/i.test(e.name)) return;
  throw e;
};

function job(done: Promise<unknown>, cancel: () => void): Job {
  return { done: done.then(() => undefined, swallow), cancel };
}

export const pdfjsEngine: PdfEngine = {
  async open(data, password) {
    const pdfjs = await load();
    const task = pdfjs.getDocument({
      data: new Uint8Array(data),
      password,
      // Data files come from this site only (the page's security rules allow nothing else): the
      // decoders for JPEG 2000 / JBIG2 scans, character maps and standard fonts. See vite.config.ts.
      wasmUrl: `${import.meta.env.BASE_URL}pdfjs/wasm/`,
      cMapUrl: `${import.meta.env.BASE_URL}pdfjs/cmaps/`,
      cMapPacked: true,
      standardFontDataUrl: `${import.meta.env.BASE_URL}pdfjs/standard_fonts/`,
      useSystemFonts: true,
    });
    let pdf;
    try {
      pdf = await task.promise;
    } catch (e) {
      void task.destroy();
      const name = e instanceof Error ? e.name : "";
      if (name === "PasswordException") {
        const code = (e as { code?: number }).code;
        throw new OpenError(
          code === pdfjs.PasswordResponses.INCORRECT_PASSWORD ? "wrong-password" : "password",
        );
      }
      throw new OpenError("damaged");
    }

    const handles = new Map<number, Promise<PageHandle>>();

    const makePage = async (n: number): Promise<PageHandle> => {
      const page = await pdf.getPage(n);
      const base = page.getViewport({ scale: 1 });
      return {
        size: { width: base.width, height: base.height },
        draw(canvas, scale, dpr, opts) {
          const viewport = page.getViewport({ scale });
          const w = Math.max(1, Math.floor(viewport.width * dpr));
          const h = Math.max(1, Math.floor(viewport.height * dpr));
          const transform = dpr === 1 ? undefined : ([dpr, 0, 0, dpr, 0, 0] as number[]);
          const filter = opts?.filter;
          if (!filter && !opts?.keepOld) {
            // A page not yet on screen: draw straight into it, which is the cheapest way.
            canvas.width = w;
            canvas.height = h;
            const ctx = canvas.getContext("2d", { alpha: false });
            if (!ctx) return job(Promise.resolve(), () => undefined);
            const direct = page.render({ canvas, canvasContext: ctx, viewport, transform });
            return job(direct.promise, () => direct.cancel());
          }
          // Redrawing a page that is showing (zoom, theme), or baking in a colour filter: draw out of
          // sight and copy the finished picture over in one go, so the page never goes blank.
          const off = document.createElement("canvas");
          off.width = w;
          off.height = h;
          const octx = off.getContext("2d", { alpha: false });
          if (!octx) return job(Promise.resolve(), () => undefined);
          const task = page.render({ canvas: off, canvasContext: octx, viewport, transform });
          const done = task.promise.then(() => {
            canvas.width = w;
            canvas.height = h;
            const ctx = canvas.getContext("2d", { alpha: false });
            if (ctx) {
              if (filter) ctx.filter = filter;
              ctx.drawImage(off, 0, 0);
            }
            off.width = off.height = 0; // let go of the memory at once
          });
          return job(done, () => {
            task.cancel();
            off.width = off.height = 0;
          });
        },
        text(container, scale) {
          container.replaceChildren();
          container.style.setProperty("--total-scale-factor", String(scale));
          const layer = new pdfjs.TextLayer({
            textContentSource: page.streamTextContent(),
            container,
            viewport: page.getViewport({ scale }),
          });
          return job(layer.render(), () => layer.cancel());
        },
        async plain() {
          const content = await page.getTextContent();
          return content.items
            .map((i) => ("str" in i ? i.str + (i.hasEOL ? " " : "") : ""))
            .join("");
        },
      };
    };

    const pageIndex = async (dest: unknown): Promise<number | null> => {
      try {
        const d = typeof dest === "string" ? await pdf.getDestination(dest) : dest;
        if (!Array.isArray(d) || d.length === 0) return null;
        const ref = d[0];
        if (typeof ref === "number") return ref + 1;
        return (await pdf.getPageIndex(ref)) + 1;
      } catch {
        return null;
      }
    };

    type RawItem = { title: string; dest: unknown; items?: RawItem[] };
    const convert = async (items: RawItem[], depth: number): Promise<OutlineItem[]> => {
      const out: OutlineItem[] = [];
      for (const it of items.slice(0, 400)) {
        out.push({
          title: it.title.trim() || "Untitled",
          page: await pageIndex(it.dest),
          children: depth < 5 && it.items ? await convert(it.items, depth + 1) : [],
        });
      }
      return out;
    };

    const doc: DocHandle = {
      pages: pdf.numPages,
      page(n) {
        let h = handles.get(n);
        if (!h) {
          h = makePage(n);
          handles.set(n, h);
        }
        return h;
      },
      async outline() {
        const raw = await pdf.getOutline().catch(() => null);
        return raw ? convert(raw as RawItem[], 0) : [];
      },
      destroy() {
        void task.destroy();
      },
    };
    return doc;
  },
};
