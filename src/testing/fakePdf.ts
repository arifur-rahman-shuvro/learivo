import { OpenError, type DocHandle, type PdfEngine } from "../modules/pdf/engine/types.ts";

export interface FakeOptions {
  pages?: number;
  /** One string per page, used for the text layer and for search. */
  texts?: string[];
  password?: string;
  damaged?: boolean;
  outline?: { title: string; page: number }[];
}

/** A pretend PDF engine for tests: pages of a fixed size, no drawing, text taken from `texts`. */
export function fakeEngine(opts: FakeOptions = {}): PdfEngine & { opened: number } {
  const pages = opts.pages ?? 6;
  const texts = opts.texts ?? Array.from({ length: pages }, (_, i) => `Text of page ${i + 1}`);
  const engine = {
    opened: 0,
    async open(_data: ArrayBuffer, password?: string): Promise<DocHandle> {
      if (opts.damaged) throw new OpenError("damaged");
      if (opts.password !== undefined) {
        if (password === undefined || password === "") throw new OpenError("password");
        if (password !== opts.password) throw new OpenError("wrong-password");
      }
      engine.opened += 1;
      const done = { done: Promise.resolve(), cancel: () => undefined };
      return {
        pages,
        async page(n) {
          return {
            size: { width: 600, height: 800 },
            draw: () => done,
            text(container) {
              container.replaceChildren();
              const span = document.createElement("span");
              span.textContent = texts[n - 1] ?? "";
              container.appendChild(span);
              return done;
            },
            plain: async () => texts[n - 1] ?? "",
          };
        },
        async outline() {
          return (opts.outline ?? []).map((o) => ({ ...o, children: [] }));
        },
        destroy: () => undefined,
      };
    },
  };
  return engine;
}

/** A File that passes the "looks like a PDF" check. */
export function pdfFile(name = "Anatomy_Notes.pdf", bytes = 2048): File {
  return new File(["%PDF-1.4\n" + "x".repeat(bytes)], name, { type: "application/pdf" });
}
