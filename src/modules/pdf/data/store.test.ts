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
  it("explains itself when the browser has no storage", async () => {
    const s = new IdbPdfStore("u", null);
    await expect(s.list()).rejects.toThrow(/cannot keep files/);
  });
});
