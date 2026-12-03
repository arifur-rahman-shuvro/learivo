import { afterEach, describe, expect, it, vi } from "vitest";
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import { ThemeProvider } from "../../../ui-kit/themes/ThemeProvider.tsx";
import { MemoryWorkspace } from "../../workspace/data/memoryWorkspace.ts";
import { WorkspaceProvider } from "../../workspace/ui/workspace.tsx";
import { fakeEngine, pdfFile, type FakeOptions } from "../../../testing/fakePdf.ts";
import { MemoryPdfStore } from "../data/store.ts";
import { DEFAULT_STATE, type BookMeta } from "../domain/model.ts";
import PdfScreen from "./PdfScreen.tsx";

afterEach(() => {
  cleanup();
  window.location.hash = "";
});

const meta = (id: string, over: Partial<BookMeta> = {}): BookMeta => ({
  id,
  title: `Book ${id}`,
  fileName: `${id}.pdf`,
  size: 4096,
  pages: 6,
  addedAt: "2026-01-01T00:00:00Z",
  openedAt: null,
  readSeconds: 0,
  state: { ...DEFAULT_STATE },
  bookmarks: [],
  highlights: [],
  cover: null,
  ...over,
});

async function setup(opts: { books?: BookMeta[]; engine?: FakeOptions } = {}) {
  const store = new MemoryPdfStore();
  for (const b of opts.books ?? []) await store.add(b, new Blob(["%PDF-1.4 x"]));
  const ws = new MemoryWorkspace();
  const engine = fakeEngine(opts.engine);
  const go = vi.fn((route: string) => {
    window.location.hash = route;
  });
  const ui = (
    <ThemeProvider>
      <WorkspaceProvider repo={ws}>
        <PdfScreen userId="u" onNavigate={go} store={store} engine={engine} />
      </WorkspaceProvider>
    </ThemeProvider>
  );
  const view = render(ui);
  return { store, ws, engine, go, view };
}

describe("PDF library", () => {
  it("starts empty with a clear way to add a PDF and an honest note about storage", async () => {
    await setup();
    await screen.findByText("No PDFs yet");
    expect(screen.getByRole("button", { name: "Add a PDF" })).toBeTruthy();
    expect(screen.getByText(/kept on this phone only/i)).toBeTruthy();
  });

  it("adds a PDF, stores it and opens it", async () => {
    const { store, go } = await setup();
    await screen.findByText("No PDFs yet");
    fireEvent.change(screen.getByTestId("pdf-file"), {
      target: { files: [pdfFile("Anatomy_Notes.pdf")] },
    });
    await waitFor(() => expect(go).toHaveBeenCalledWith(expect.stringMatching(/^#\/pdf\/.+/)));
    const [saved] = await store.list();
    expect(saved).toMatchObject({
      title: "Anatomy Notes",
      pages: 6,
      fileName: "Anatomy_Notes.pdf",
    });
    await screen.findByRole("group", { name: "Page 1" });
  });

  it("warns when a PDF looks like a scan, and keeps it without opening it", async () => {
    const { store, go } = await setup({ engine: { texts: ["", "", "", "", "", ""] } });
    await screen.findByText("No PDFs yet");
    fireEvent.change(screen.getByTestId("pdf-file"), { target: { files: [pdfFile("Scan.pdf")] } });
    expect((await screen.findByRole("status")).textContent).toMatch(/looks like a scan/);
    expect(await store.list()).toHaveLength(1);
    expect(go).not.toHaveBeenCalled();
  });

  it("refuses files that are not PDFs, empty or damaged, and says why", async () => {
    const { store } = await setup({ engine: { damaged: true } });
    await screen.findByText("No PDFs yet");
    const notPdf = new File(["hello world"], "notes.pdf", { type: "application/pdf" });
    const empty = new File([], "empty.pdf");
    fireEvent.change(screen.getByTestId("pdf-file"), {
      target: { files: [notPdf, empty, pdfFile("bad.pdf")] },
    });
    await screen.findByText("notes.pdf is not a PDF.");
    expect(screen.getByText("empty.pdf is empty.")).toBeTruthy();
    expect(screen.getByText("bad.pdf is damaged and cannot be read.")).toBeTruthy();
    expect(await store.list()).toEqual([]);
  });

  it("lists books with progress, renames and deletes", async () => {
    const { store } = await setup({
      books: [
        meta("a", {
          openedAt: "2026-03-01T00:00:00Z",
          state: { ...DEFAULT_STATE, page: 3 },
          readSeconds: 3700,
        }),
        meta("b"),
      ],
    });
    await screen.findByText("Continue reading");
    expect(screen.getByText(/Page 3 of 6/)).toBeTruthy();
    expect(screen.getByText(/1h 01m read/)).toBeTruthy();
    expect(screen.getByText("Not opened yet")).toBeTruthy();

    fireEvent.click(screen.getByRole("button", { name: "Actions for Book b" }));
    fireEvent.click(await screen.findByRole("menuitem", { name: "Rename" }));
    const field = await screen.findByLabelText("Name");
    fireEvent.change(field, { target: { value: "Pharmacology" } });
    fireEvent.click(screen.getByRole("button", { name: "Save name" }));
    await screen.findByText("Pharmacology");

    fireEvent.click(screen.getByRole("button", { name: "Actions for Pharmacology" }));
    fireEvent.click(await screen.findByRole("menuitem", { name: "Delete" }));
    fireEvent.click(await screen.findByRole("button", { name: "Delete PDF" }));
    await waitFor(() => expect(screen.queryByText("Pharmacology")).toBeNull());
    expect((await store.list()).map((b) => b.id)).toEqual(["a"]);
  });

  it("shows a storage error instead of failing silently", async () => {
    const store = new MemoryPdfStore();
    store.list = () => Promise.reject(new Error("This browser cannot keep files on the device."));
    render(
      <ThemeProvider>
        <WorkspaceProvider repo={new MemoryWorkspace()}>
          <PdfScreen userId="u" onNavigate={() => undefined} store={store} engine={fakeEngine()} />
        </WorkspaceProvider>
      </ThemeProvider>,
    );
    expect((await screen.findByRole("alert")).textContent).toMatch(/cannot keep files/);
  });
});

describe("PDF reader", () => {
  async function openBook(over: Partial<BookMeta> = {}, engine: FakeOptions = {}) {
    window.location.hash = "#/pdf/a";
    const s = await setup({ books: [meta("a", over)], engine });
    return s;
  }

  it("opens a book at the saved page and shows the page count", async () => {
    await openBook({ state: { ...DEFAULT_STATE, page: 1 } });
    await screen.findByRole("group", { name: "Page 1" });
    expect(screen.getByText("1 / 6")).toBeTruthy();
    expect(screen.getByRole("heading", { name: "Book a" })).toBeTruthy();
  });

  it("goes to a page from the slider and remembers where you stopped", async () => {
    const { store, view } = await openBook();
    await screen.findByRole("group", { name: "Page 1" });
    const lay = screen
      .getByLabelText("Reading Book a")
      .querySelector(".pdf-scroller") as HTMLElement;
    fireEvent.change(screen.getByLabelText("Go to page"), { target: { value: "4" } });
    await screen.findByText("4 / 6", undefined, { timeout: 5000 });
    expect(lay.scrollTop).toBeGreaterThan(0);
    view.unmount();
    const saved = (await store.list())[0]!;
    expect(saved.state.page).toBe(4);
    expect(saved.openedAt).not.toBeNull();
  });

  it("toggles a bookmark and lists it", async () => {
    const { store } = await openBook();
    await screen.findByRole("group", { name: "Page 1" });
    fireEvent.click(screen.getByRole("button", { name: "Bookmark this page" }));
    await waitFor(async () =>
      expect((await store.list())[0]!.bookmarks.map((b) => b.page)).toEqual([1]),
    );
    expect(screen.getByRole("button", { name: "Remove bookmark from this page" })).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: /Contents, pages/ }));
    fireEvent.click(await screen.findByRole("radio", { name: /Bookmarks/ }));
    expect(await screen.findByText("Page 1")).toBeTruthy();
    fireEvent.click(screen.getByRole("button", { name: "Remove bookmark on page 1" }));
    await waitFor(async () => expect((await store.list())[0]!.bookmarks).toEqual([]));
  });

  it("shows the contents and jumps to a chapter", async () => {
    await openBook({}, { outline: [{ title: "Respiration", page: 5 }] });
    await screen.findByRole("group", { name: "Page 1" });
    fireEvent.click(screen.getByRole("button", { name: /Contents, pages/ }));
    fireEvent.click(await screen.findByRole("button", { name: /Respiration/ }));
    await screen.findByText("5 / 6", undefined, { timeout: 5000 });
  });

  it("says when a book has no contents list", async () => {
    await openBook();
    await screen.findByRole("group", { name: "Page 1" });
    fireEvent.click(screen.getByRole("button", { name: /Contents, pages/ }));
    await screen.findByText("No contents list");
  });

  it("searches the whole book, steps through matches and reports none", async () => {
    await openBook(
      {},
      { texts: ["alpha", "beta glucose", "gamma", "delta", "glucose and Glucose", "zeta"] },
    );
    await screen.findByRole("group", { name: "Page 1" });
    fireEvent.click(screen.getByRole("button", { name: "Search in this book" }));
    fireEvent.change(screen.getByRole("searchbox", { name: "Search in this book" }), {
      target: { value: "glucose" },
    });
    fireEvent.submit(screen.getByRole("search"));
    await screen.findByText("Match 1 of 3");
    await screen.findByText("2 / 6", undefined, { timeout: 5000 });
    fireEvent.click(screen.getByRole("button", { name: "Next match" }));
    await screen.findByText("Match 2 of 3");
    await screen.findByText("5 / 6", undefined, { timeout: 5000 });
    fireEvent.click(screen.getByRole("button", { name: "Previous match" }));
    await screen.findByText("Match 1 of 3");
    fireEvent.change(screen.getByRole("searchbox", { name: "Search in this book" }), {
      target: { value: "nothing here" },
    });
    fireEvent.submit(screen.getByRole("search"));
    await screen.findByText(/No matches/);
  });

  it("asks for a password, rejects a wrong one and opens with the right one", async () => {
    const { engine } = await openBook({}, { password: "secret" });
    await screen.findByText("This PDF is locked");
    fireEvent.change(screen.getByLabelText("Password"), { target: { value: "nope" } });
    fireEvent.click(screen.getByRole("button", { name: "Open" }));
    await screen.findByText("That password is not right.");
    fireEvent.change(screen.getByLabelText("Password"), { target: { value: "secret" } });
    fireEvent.click(screen.getByRole("button", { name: "Open" }));
    await screen.findByRole("group", { name: "Page 1" });
    expect(engine.opened).toBe(1);
  });

  it("explains a book that cannot be opened", async () => {
    await openBook({}, { damaged: true });
    expect((await screen.findByRole("alert")).textContent).toMatch(/could not be read as a PDF/);
  });

  it("leaves a book whose file is gone, back to the library", async () => {
    window.location.hash = "#/pdf/ghost";
    const { go } = await setup();
    await waitFor(() => expect(go).toHaveBeenCalledWith("#/pdf"));
  });

  it("changes the page colour and zoom from Display", async () => {
    await openBook();
    await screen.findByRole("group", { name: "Page 1" });
    fireEvent.click(screen.getByRole("button", { name: "Display" }));
    const dlg = await screen.findByRole("dialog", { name: "Display" });
    fireEvent.click(within(dlg).getByRole("radio", { name: "Night" }));
    await waitFor(() =>
      expect(
        (document.querySelector("[data-page='1'] canvas") as HTMLElement).style.filter,
      ).toContain("invert"),
    );
    fireEvent.click(within(dlg).getByRole("button", { name: "Zoom in" }));
    expect(within(dlg).getByText("Zoom: 125%")).toBeTruthy();
    fireEvent.click(within(dlg).getByRole("button", { name: "Fit width" }));
    expect(within(dlg).getByText("Zoom: 100%")).toBeTruthy();
  });

  it("makes a flashcard and a glossary term from selected text, with the source", async () => {
    const { ws } = await openBook(
      {},
      { texts: ["Mitochondria make energy", "b", "c", "d", "e", "f"] },
    );
    await screen.findByRole("group", { name: "Page 1" });
    const span = await waitFor(() => {
      const el = document.querySelector(".textLayer span");
      if (!el) throw new Error("no text yet");
      return el as HTMLElement;
    });
    const select = () => {
      const r = document.createRange();
      r.selectNodeContents(span.firstChild!);
      const s = document.getSelection()!;
      s.removeAllRanges();
      s.addRange(r);
      document.dispatchEvent(new Event("selectionchange"));
    };
    select();
    fireEvent.click(await screen.findByRole("button", { name: "Flashcard" }));
    fireEvent.change(await screen.findByLabelText(/Back \(the answer\)/), {
      target: { value: "Powerhouse" },
    });
    fireEvent.click(screen.getByRole("button", { name: "Save flashcard" }));
    await waitFor(async () => expect((await ws.flashcards()).length).toBe(1));
    const card = (await ws.flashcards())[0]!;
    expect(card.front).toBe("Mitochondria make energy");
    expect(card.back).toContain("Powerhouse");
    expect(card.back).toContain("Book a, page 1");

    select();
    fireEvent.click(await screen.findByRole("button", { name: "Glossary" }));
    fireEvent.change(await screen.findByLabelText("What it means"), {
      target: { value: "Organelle" },
    });
    fireEvent.click(screen.getByRole("button", { name: "Save term" }));
    await waitFor(async () => expect((await ws.glossary()).length).toBe(1));
  });

  it("will not save a card with an empty answer", async () => {
    await openBook({}, { texts: ["Some text", "b", "c", "d", "e", "f"] });
    await screen.findByRole("group", { name: "Page 1" });
    const span = await waitFor(() => document.querySelector(".textLayer span") as HTMLElement);
    const r = document.createRange();
    r.selectNodeContents(span.firstChild!);
    document.getSelection()!.removeAllRanges();
    document.getSelection()!.addRange(r);
    document.dispatchEvent(new Event("selectionchange"));
    fireEvent.click(await screen.findByRole("button", { name: "Flashcard" }));
    fireEvent.click(await screen.findByRole("button", { name: "Save flashcard" }));
    expect((await screen.findByRole("alert")).textContent).toMatch(/back of the card/);
  });

  it("lists highlights with a note and lets you delete one", async () => {
    const { store } = await openBook({
      highlights: [
        {
          id: "h1",
          page: 2,
          rects: [{ x: 0.1, y: 0.1, w: 0.3, h: 0.02 }],
          text: "Insulin lowers glucose",
          color: "green",
          note: "",
          createdAt: "2026-01-01T00:00:00Z",
        },
      ],
    });
    await screen.findByRole("group", { name: "Page 1" });
    fireEvent.click(screen.getByRole("button", { name: /Contents, pages/ }));
    fireEvent.click(await screen.findByRole("radio", { name: /Highlights/ }));
    const note = await screen.findByLabelText("Note for the highlight on page 2");
    fireEvent.change(note, { target: { value: "Exam favourite" } });
    fireEvent.blur(note);
    await waitFor(async () =>
      expect((await store.list())[0]!.highlights[0]!.note).toBe("Exam favourite"),
    );
    fireEvent.click(screen.getByRole("button", { name: "Delete the highlight on page 2" }));
    await waitFor(async () => expect((await store.list())[0]!.highlights).toEqual([]));
  });

  it("tapping a highlight offers to remove it", async () => {
    const { store } = await openBook({
      highlights: [
        {
          id: "h1",
          page: 1,
          rects: [{ x: 0.1, y: 0.1, w: 0.3, h: 0.02 }],
          text: "Some text",
          color: "yellow",
          note: "",
          createdAt: "2026-01-01T00:00:00Z",
        },
      ],
    });
    const page = await screen.findByRole("group", { name: "Page 1" });
    page.getBoundingClientRect = () => new DOMRect(0, 0, 1000, 1000);
    fireEvent.click(page, { clientX: 200, clientY: 110 });
    fireEvent.click(await screen.findByRole("button", { name: "Remove highlight" }));
    await waitFor(async () => expect((await store.list())[0]!.highlights).toEqual([]));
    expect(screen.getByLabelText("Go to page")).toBeTruthy();
  });

  it("a tap away from highlights still hides the bars", async () => {
    await openBook({
      highlights: [
        {
          id: "h1",
          page: 1,
          rects: [{ x: 0.1, y: 0.1, w: 0.3, h: 0.02 }],
          text: "t",
          color: "pink",
          note: "",
          createdAt: "2026-01-01T00:00:00Z",
        },
      ],
    });
    const page = await screen.findByRole("group", { name: "Page 1" });
    page.getBoundingClientRect = () => new DOMRect(0, 0, 1000, 1000);
    fireEvent.click(page, { clientX: 800, clientY: 800 });
    expect(screen.queryByLabelText("Go to page")).toBeNull();
  });

  it("tells a screen reader the page once scrolling settles, not on every flip", async () => {
    await openBook();
    await screen.findByRole("group", { name: "Page 1" });
    fireEvent.change(screen.getByLabelText("Go to page"), { target: { value: "3" } });
    fireEvent.change(screen.getByLabelText("Go to page"), { target: { value: "4" } });
    expect(document.querySelector("[aria-live]")).toBeNull();
    await waitFor(
      () =>
        expect(screen.getAllByRole("status").some((n) => n.textContent === "Page 4 of 6")).toBe(
          true,
        ),
      {
        timeout: 3000,
      },
    );
  });

  it("works from the keyboard: + and - zoom, 0 fits, / opens search, End jumps to the last page", async () => {
    await openBook();
    await screen.findByRole("group", { name: "Page 1" });
    const region = screen.getByRole("region", { name: "Pages of Book a" });
    fireEvent.keyDown(region, { key: "+" });
    fireEvent.keyDown(region, { key: "+" });
    fireEvent.click(screen.getByRole("button", { name: "Display" }));
    expect(await screen.findByText("Zoom: 156%")).toBeTruthy();
    fireEvent.keyDown(region, { key: "0" });
    expect(screen.getByText("Zoom: 100%")).toBeTruthy();
    fireEvent.keyDown(screen.getByRole("dialog", { name: "Display" }), { key: "Escape" });
    fireEvent.keyDown(region, { key: "End" });
    await screen.findByText("6 / 6", undefined, { timeout: 5000 });
    fireEvent.keyDown(region, { key: "/" });
    expect(await screen.findByRole("searchbox", { name: "Search in this book" })).toBeTruthy();
  });

  it("hides the bars when the page is tapped", async () => {
    await openBook();
    await screen.findByRole("group", { name: "Page 1" });
    const scroller = document.querySelector(".pdf-scroller") as HTMLElement;
    fireEvent.click(scroller);
    expect(screen.queryByLabelText("Go to page")).toBeNull();
    fireEvent.click(scroller);
    expect(screen.getByLabelText("Go to page")).toBeTruthy();
  });
});
