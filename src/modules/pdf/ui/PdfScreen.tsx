import { lazy, Suspense, useCallback, useEffect, useMemo, useState } from "react";
import { PanelSkeleton } from "../../../ui-kit/index.ts";
import { subPage, useHash } from "../../../core/hash.ts";
import { IdbPdfStore, type PdfStore } from "../data/store.ts";
import type { BookMeta } from "../domain/model.ts";
import type { PdfEngine } from "../engine/types.ts";
import { PdfContext } from "./context.tsx";
import Library from "./Library.tsx";

const Reader = lazy(() => import("./Reader.tsx"));

/** The engine is loaded only when a PDF is opened, so the rest of the app never pays for it. */
const lazyEngine: PdfEngine = {
  open: async (data, password) =>
    (await import("../engine/pdfjs.ts")).pdfjsEngine.open(data, password),
};

/** "#/pdf" is the library; "#/pdf/<id>" is the reader, so the phone's Back button works. */
export default function PdfScreen({
  userId,
  onNavigate,
  store: given,
  engine = lazyEngine,
}: {
  userId: string;
  onNavigate: (route: string) => void;
  store?: PdfStore;
  engine?: PdfEngine;
}) {
  const store = useMemo(() => given ?? new IdbPdfStore(userId), [given, userId]);
  const services = useMemo(() => ({ store, engine }), [store, engine]);
  const id = subPage(useHash(), "#/pdf");
  const [books, setBooks] = useState<BookMeta[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const refresh = useCallback(async () => {
    try {
      setBooks(await store.list());
      setError(null);
    } catch (e) {
      setError(e instanceof Error ? e.message : "Could not read your PDFs.");
    } finally {
      setLoading(false);
    }
  }, [store]);

  useEffect(() => {
    void refresh();
  }, [refresh, id]);

  const book = id ? books.find((b) => b.id === id) : undefined;
  useEffect(() => {
    if (id && !loading && !book) onNavigate("#/pdf");
  }, [id, loading, book, onNavigate]);

  return (
    <PdfContext.Provider value={services}>
      {id && book ? (
        <Suspense fallback={<PanelSkeleton />}>
          <Reader key={book.id} book={book} onExit={() => onNavigate("#/pdf")} />
        </Suspense>
      ) : (
        <Library
          books={books}
          loading={loading}
          error={error}
          onOpen={(bookId) => onNavigate(`#/pdf/${bookId}`)}
          onChanged={refresh}
          onBack={() => onNavigate("#/study")}
        />
      )}
    </PdfContext.Provider>
  );
}
