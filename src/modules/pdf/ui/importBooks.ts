import {
  DEFAULT_STATE,
  looksLikePdf,
  MAX_FILE_BYTES,
  titleFromFile,
  type BookMeta,
} from "../domain/model.ts";
import type { PdfStore } from "../data/store.ts";
import { readBuffer } from "../data/readBuffer.ts";
import { OpenError, type DocHandle, type PdfEngine } from "../engine/types.ts";

/** A small JPEG of page 1 for the library, or null when it cannot be drawn. */
export async function makeCover(doc: DocHandle): Promise<string | null> {
  try {
    const page = await doc.page(1);
    const canvas = document.createElement("canvas");
    if (!canvas.getContext("2d")) return null;
    await page.draw(canvas, 180 / page.size.width, 1).done;
    const url = canvas.toDataURL("image/jpeg", 0.7);
    return typeof url === "string" && url.startsWith("data:image/jpeg") ? url : null;
  } catch {
    return null;
  }
}

export interface ImportResult {
  added: BookMeta[];
  /** One plain sentence per file that was skipped. */
  skipped: string[];
}

/** Checks each file, reads its page count and cover, and stores it on the device. */
export async function importBooks(
  files: readonly File[],
  store: PdfStore,
  engine: PdfEngine,
): Promise<ImportResult> {
  const added: BookMeta[] = [];
  const skipped: string[] = [];
  for (const file of files) {
    if (file.size === 0) {
      skipped.push(`${file.name} is empty.`);
      continue;
    }
    if (file.size > MAX_FILE_BYTES) {
      skipped.push(`${file.name} is larger than 300 MB.`);
      continue;
    }
    const head = new Uint8Array(await readBuffer(file.slice(0, 1024)));
    if (!looksLikePdf(head)) {
      skipped.push(`${file.name} is not a PDF.`);
      continue;
    }
    let pages = 0;
    let cover: string | null = null;
    try {
      const doc = await engine.open(await readBuffer(file));
      pages = doc.pages;
      cover = await makeCover(doc);
      doc.destroy();
    } catch (e) {
      // A locked book is kept; its page count is read the first time it is opened.
      if (!(e instanceof OpenError && e.reason !== "damaged")) {
        skipped.push(`${file.name} is damaged and cannot be read.`);
        continue;
      }
    }
    const now = new Date().toISOString();
    const meta: BookMeta = {
      id: crypto.randomUUID(),
      title: titleFromFile(file.name),
      fileName: file.name,
      size: file.size,
      pages,
      addedAt: now,
      openedAt: null,
      readSeconds: 0,
      state: { ...DEFAULT_STATE },
      bookmarks: [],
      highlights: [],
      cover,
    };
    try {
      await store.add(meta, file);
      added.push(meta);
    } catch (e) {
      skipped.push(
        `${file.name} could not be saved: ${e instanceof Error ? e.message : "not enough space."}`,
      );
    }
  }
  return { added, skipped };
}

/** Asks the browser to keep the books instead of clearing them when the phone is short of space. */
export function keepStorage(): void {
  try {
    void navigator.storage?.persist?.();
  } catch {
    /* not supported */
  }
}

export async function storageUse(): Promise<{ used: number; quota: number } | null> {
  try {
    const e = await navigator.storage?.estimate?.();
    return e?.usage !== undefined && e.quota ? { used: e.usage, quota: e.quota } : null;
  } catch {
    return null;
  }
}
