import "fake-indexeddb/auto";
import { IDBFactory } from "fake-indexeddb";
import { describe, expect, it } from "vitest";
import { DEFAULT_STATE, type BookMeta } from "../domain/model.ts";
import { IdbPdfStore, MemoryPdfStore, type PdfStore } from "./store.ts";

const book = (id: string, openedAt: string | null = null): BookMeta => ({
  id,
  title: `Book ${id}`,
  fileName: `${id}.pdf`,
  size: 10,
  pages: 3,
  addedAt: "2026-01-01T00:00:00Z",
  openedAt,
  readSeconds: 0,
  state: { ...DEFAULT_STATE },
  bookmarks: [],
  highlights: [],
  cover: null,
});

function contract(name: string, make: () => PdfStore) {
  describe(name, () => {
    it("adds, lists newest-opened first, reads the file back", async () => {
      const s = make();
      await s.add(book("a", "2026-02-01T00:00:00Z"), new Blob(["aaa"]));
      await s.add(book("b", "2026-03-01T00:00:00Z"), new Blob(["bbbb"]));
      await s.add(book("c"), new Blob(["c"]));
      expect((await s.list()).map((b) => b.id)).toEqual(["b", "a", "c"]);
      expect(await s.data("b")).not.toBeNull();
      expect(await s.data("nope")).toBeNull();
    });
    it("merges updates and says when the book is gone", async () => {
      const s = make();
      await s.add(book("a"), new Blob(["x"]));
      const next = await s.update("a", { readSeconds: 90, state: { ...DEFAULT_STATE, page: 2 } });
      expect(next?.readSeconds).toBe(90);
      expect(next?.title).toBe("Book a");
      expect((await s.list())[0]!.state.page).toBe(2);
      expect(await s.update("zzz", { readSeconds: 1 })).toBeNull();
    });
    it("removes the book and its file", async () => {
      const s = make();
      await s.add(book("a"), new Blob(["x"]));
      await s.remove("a");
      expect(await s.list()).toEqual([]);
      expect(await s.data("a")).toBeNull();
    });
  });
}

contract("memory store", () => new MemoryPdfStore());
contract("device store (IndexedDB)", () => new IdbPdfStore("u", new IDBFactory()));

describe("device store", () => {
  it("keeps each student's books apart", async () => {
    const f = new IDBFactory();
    const a = new IdbPdfStore("alice", f);
    const b = new IdbPdfStore("bob", f);
    await a.add(book("x"), new Blob(["1"]));
    expect(await b.list()).toEqual([]);
    expect((await a.list()).length).toBe(1);
  });
  it("keeps the file as plain bytes (Safari cannot always store a Blob) and returns a PDF blob", async () => {
    const f = new IDBFactory();
    const s = new IdbPdfStore("u", f);
    await s.add(book("x"), new Blob(["%PDF-1.4 hello"]));
    const raw = await new Promise<unknown>((resolve, reject) => {
      const open = f.open("learivo-pdf-u", 1);
      open.onsuccess = () => {
        const get = open.result.transaction("files").objectStore("files").get("x");
        get.onsuccess = () => resolve(get.result);
        get.onerror = () => reject(get.error);
      };
    });
    // Plain bytes, not a Blob (checked by shape: jsdom and Node use different ArrayBuffer classes).
    expect(Object.prototype.toString.call(raw)).toBe("[object ArrayBuffer]");
    expect((raw as ArrayBuffer).byteLength).toBe("%PDF-1.4 hello".length);
    const back = await s.data("x");
    expect(back?.type).toBe("application/pdf");
    expect(back?.size).toBe("%PDF-1.4 hello".length);
  });
  it("still reads a book that an earlier version saved as a Blob", async () => {
    const f = new IDBFactory();
    const s = new IdbPdfStore("u", f);
    await s.list(); // creates the database
    await new Promise<void>((resolve, reject) => {
      const open = f.open("learivo-pdf-u", 1);
      open.onsuccess = () => {
        const tx = open.result.transaction("files", "readwrite");
        tx.objectStore("files").put(new Blob(["old copy"]), "old");
        tx.oncomplete = () => resolve();
        tx.onerror = () => reject(tx.error);
      };
    });
    expect(await s.data("old")).not.toBeNull();
  });
  it("explains itself when the browser has no storage", async () => {
    const s = new IdbPdfStore("u", null);
    await expect(s.list()).rejects.toThrow(/cannot keep files/);
  });
});
