import type { BookMeta } from "../domain/model.ts";
import { readBuffer } from "./readBuffer.ts";

/**
 * Where books live. They stay on this device only: PDFs can be hundreds of megabytes, and the
 * private cloud database is not a file store. Each signed-in student gets their own store.
 */
export interface PdfStore {
  /** Newest opened first. */
  list(): Promise<BookMeta[]>;
  add(meta: BookMeta, data: Blob): Promise<void>;
  data(id: string): Promise<Blob | null>;
  /** Merges the fields into the book and returns it, or null when it no longer exists. */
  update(id: string, patch: Partial<Omit<BookMeta, "id">>): Promise<BookMeta | null>;
  remove(id: string): Promise<void>;
}

export function byRecent(a: BookMeta, b: BookMeta): number {
  return (b.openedAt ?? b.addedAt).localeCompare(a.openedAt ?? a.addedAt);
}

export class MemoryPdfStore implements PdfStore {
  private metas = new Map<string, BookMeta>();
  private files = new Map<string, Blob>();
  async list() {
    return [...this.metas.values()].sort(byRecent);
  }
  async add(meta: BookMeta, data: Blob) {
    this.metas.set(meta.id, meta);
    this.files.set(meta.id, data);
  }
  async data(id: string) {
    return this.files.get(id) ?? null;
  }
  async update(id: string, patch: Partial<Omit<BookMeta, "id">>) {
    const old = this.metas.get(id);
    if (!old) return null;
    const next = { ...old, ...patch };
    this.metas.set(id, next);
    return next;
  }
  async remove(id: string) {
    this.metas.delete(id);
    this.files.delete(id);
  }
}

function wrap<T>(req: IDBRequest<T>): Promise<T> {
  return new Promise((resolve, reject) => {
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error ?? new Error("Storage failed."));
  });
}

function done(tx: IDBTransaction): Promise<void> {
  return new Promise((resolve, reject) => {
    tx.oncomplete = () => resolve();
    tx.onerror = () => reject(tx.error ?? new Error("Storage failed."));
    tx.onabort = () => reject(tx.error ?? new Error("Not enough space on this device."));
  });
}

/** IndexedDB: two tables, small records (meta) and the files themselves (so listing stays fast). */
export class IdbPdfStore implements PdfStore {
  private db: Promise<IDBDatabase> | null = null;
  constructor(
    private readonly userId: string,
    private readonly factory: IDBFactory | null = typeof indexedDB === "undefined"
      ? null
      : indexedDB,
  ) {}

  private open(): Promise<IDBDatabase> {
    if (!this.factory) {
      return Promise.reject(new Error("This browser cannot keep files on the device."));
    }
    this.db ??= new Promise((resolve, reject) => {
      const req = this.factory!.open(`learivo-pdf-${this.userId}`, 1);
      req.onupgradeneeded = () => {
        req.result.createObjectStore("meta", { keyPath: "id" });
        req.result.createObjectStore("files");
      };
      req.onsuccess = () => resolve(req.result);
      req.onerror = () => {
        this.db = null;
        reject(req.error ?? new Error("Could not open the device storage."));
      };
    });
    return this.db;
  }

  async list() {
    const db = await this.open();
    const all = await wrap<BookMeta[]>(db.transaction("meta").objectStore("meta").getAll());
    return all.sort(byRecent);
  }

  async add(meta: BookMeta, data: Blob) {
    // Kept as plain bytes, not a Blob: Safari (and WebKit private windows) can refuse to store a
    // Blob in IndexedDB, which made importing fail there. Older saved copies are still Blobs.
    const bytes = await readBuffer(data);
    const db = await this.open();
    const tx = db.transaction(["meta", "files"], "readwrite");
    tx.objectStore("files").put(bytes, meta.id);
    tx.objectStore("meta").put(meta);
    await done(tx);
  }

  async data(id: string) {
    const db = await this.open();
    const stored = await wrap<Blob | ArrayBuffer | undefined>(
      db.transaction("files").objectStore("files").get(id),
    );
    if (!stored) return null;
    // Newer copies are plain bytes; older ones were saved as a Blob.
    return Object.prototype.toString.call(stored) === "[object ArrayBuffer]"
      ? new Blob([stored as ArrayBuffer], { type: "application/pdf" })
      : (stored as Blob);
  }

  async update(id: string, patch: Partial<Omit<BookMeta, "id">>) {
    const db = await this.open();
    const tx = db.transaction("meta", "readwrite");
    const store = tx.objectStore("meta");
    const old = await wrap<BookMeta | undefined>(store.get(id));
    if (!old) return null;
    const next = { ...old, ...patch };
    store.put(next);
    await done(tx);
    return next;
  }

  async remove(id: string) {
    const db = await this.open();
    const tx = db.transaction(["meta", "files"], "readwrite");
    tx.objectStore("meta").delete(id);
    tx.objectStore("files").delete(id);
    await done(tx);
  }
}
