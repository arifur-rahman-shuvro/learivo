import { useEffect, useRef, useState } from "react";
import {
  ActionMenu,
  BookIcon,
  Button,
  Dialog,
  EmptyState,
  Field,
  PageHeader,
  PlusIcon,
  ProgressBar,
  Spinner,
} from "../../../ui-kit/index.ts";
import { showToast } from "../../../core/toast.ts";
import { duration } from "../../focus/domain/engine.ts";
import { fileSize, progressPercent, titleFromFile, type BookMeta } from "../domain/model.ts";
import { usePdf } from "./context.tsx";
import { importBooks, keepStorage, storageUse } from "./importBooks.ts";

/** Your PDFs: add a file, pick up where you stopped, rename or delete. */
export default function Library({
  books,
  loading,
  error,
  onOpen,
  onChanged,
  onBack,
}: {
  books: readonly BookMeta[];
  loading: boolean;
  error: string | null;
  onOpen: (id: string) => void;
  onChanged: () => Promise<void>;
  onBack: () => void;
}) {
  const { store, engine } = usePdf();
  const input = useRef<HTMLInputElement>(null);
  const [busy, setBusy] = useState(false);
  const [problems, setProblems] = useState<string[]>([]);
  const [notes, setNotes] = useState<string[]>([]);
  const [rename, setRename] = useState<BookMeta | null>(null);
  const [name, setName] = useState("");
  const [remove, setRemove] = useState<BookMeta | null>(null);
  const [filter, setFilter] = useState("");
  const [space, setSpace] = useState<{ used: number; quota: number } | null>(null);

  useEffect(() => {
    void storageUse().then(setSpace);
  }, [books]);

  async function add(files: FileList | null) {
    if (!files || files.length === 0) return;
    setBusy(true);
    setProblems([]);
    setNotes([]);
    keepStorage();
    const { added, skipped, notes: warned } = await importBooks([...files], store, engine);
    setBusy(false);
    setProblems(skipped);
    setNotes(warned);
    if (input.current) input.current.value = "";
    await onChanged();
    if (added.length === 1 && skipped.length === 0 && warned.length === 0) onOpen(added[0]!.id);
    else if (added.length > 0) showToast(`${added.length} PDFs added`);
  }

  const shown = books.filter((b) => b.title.toLowerCase().includes(filter.trim().toLowerCase()));
  const [first, ...rest] = shown;

  const card = (b: BookMeta, big: boolean) => {
    const pct = progressPercent(b.state, b.pages);
    return (
      <li key={b.id} className="lv-card flex items-stretch gap-3 p-3">
        <button
          type="button"
          onClick={() => onOpen(b.id)}
          className="flex min-w-0 flex-1 items-center gap-3 rounded-control text-left"
          aria-label={`Open ${b.title}`}
        >
          <span
            aria-hidden
            className={`grid shrink-0 place-items-center overflow-hidden rounded-control bg-surface-2 text-accent ${big ? "h-28 w-20" : "h-20 w-14"}`}
          >
            {b.cover ? (
              <img src={b.cover} alt="" className="size-full object-cover" />
            ) : (
              <BookIcon />
            )}
          </span>
          <span className="flex min-w-0 flex-1 flex-col gap-1">
            <span className="line-clamp-2 font-semibold leading-snug">{b.title}</span>
            <span className="text-sm text-muted">
              {b.pages > 0 ? `${b.pages} pages · ` : ""}
              {fileSize(b.size)}
            </span>
            {b.openedAt ? (
              <>
                <ProgressBar value={pct} label={`Read ${pct}% of ${b.title}`} />
                <span className="text-sm text-muted">
                  Page {b.state.page}
                  {b.pages > 0 ? ` of ${b.pages}` : ""}
                  {b.readSeconds >= 60 ? ` · ${duration(b.readSeconds)} read` : ""}
                  {b.highlights.length > 0
                    ? ` · ${b.highlights.length} highlight${b.highlights.length === 1 ? "" : "s"}`
                    : ""}
                </span>
              </>
            ) : (
              <span className="text-sm font-semibold text-accent">Not opened yet</span>
            )}
          </span>
        </button>
        <ActionMenu
          label={`Actions for ${b.title}`}
          items={[
            {
              label: "Rename",
              onSelect: () => {
                setRename(b);
                setName(b.title);
              },
            },
            { label: "Delete", danger: true, onSelect: () => setRemove(b) },
          ]}
        />
      </li>
    );
  };

  return (
    <div className="flex flex-col gap-4">
      <PageHeader
        title="PDF reader"
        help="Read your books and notes in the app, highlight them and turn what you read into flashcards."
        onBack={onBack}
        backLabel="Study"
      />
      <input
        ref={input}
        type="file"
        accept="application/pdf,.pdf"
        multiple
        hidden
        data-testid="pdf-file"
        onChange={(e) => void add(e.target.files)}
      />
      <Button
        size="lg"
        icon={busy ? undefined : <PlusIcon />}
        loading={busy}
        onClick={() => input.current?.click()}
      >
        {busy ? "Adding…" : "Add a PDF"}
      </Button>
      {problems.length > 0 && (
        <div role="alert" className="lv-card flex flex-col gap-1 border-danger p-3 text-sm">
          {problems.map((p) => (
            <p key={p} className="m-0">
              {p}
            </p>
          ))}
        </div>
      )}
      {notes.length > 0 && (
        <div role="status" className="lv-card flex flex-col gap-1 p-3 text-sm">
          {notes.map((p) => (
            <p key={p} className="m-0">
              {p}
            </p>
          ))}
        </div>
      )}
      {error && (
        <p role="alert" className="text-danger">
          {error}
        </p>
      )}
      {loading ? (
        <div className="grid place-items-center py-10">
          <Spinner size={28} />
        </div>
      ) : books.length === 0 ? (
        <EmptyState
          icon={<BookIcon size={36} />}
          title="No PDFs yet"
          description="Add a book or lecture notes from your phone. It opens right here and works offline."
        />
      ) : (
        <>
          {books.length >= 6 && (
            <Field
              label="Find a PDF"
              type="search"
              value={filter}
              onChange={(e) => setFilter(e.target.value)}
            />
          )}
          {first && (
            <section aria-labelledby="pdf-continue" className="flex flex-col gap-2">
              <h2 id="pdf-continue" className="m-0 text-lg font-bold">
                {filter ? "Results" : first.openedAt ? "Continue reading" : "Your PDFs"}
              </h2>
              <ul className="m-0 flex list-none flex-col gap-3 p-0">{card(first, true)}</ul>
            </section>
          )}
          {rest.length > 0 && (
            <section aria-labelledby="pdf-all" className="flex flex-col gap-2">
              <h2 id="pdf-all" className="m-0 text-lg font-bold">
                All PDFs
              </h2>
              <ul className="m-0 flex list-none flex-col gap-3 p-0">
                {rest.map((b) => card(b, false))}
              </ul>
            </section>
          )}
        </>
      )}
      <p className="text-sm text-muted">
        PDFs are kept on this phone only. They are not uploaded or synced, so they are not in your
        backup. Your reading position, highlights and bookmarks stay with the PDF.
        {space
          ? ` Phone storage used by Learivo: ${fileSize(space.used)} of ${fileSize(space.quota)}.`
          : ""}
      </p>

      <Dialog
        open={rename !== null}
        title="Rename PDF"
        variant="modal"
        onClose={() => setRename(null)}
        footer={
          <>
            <Button variant="ghost" onClick={() => setRename(null)}>
              Cancel
            </Button>
            <Button
              onClick={async () => {
                const next = titleFromFile(name);
                await store.update(rename!.id, { title: next });
                setRename(null);
                await onChanged();
              }}
            >
              Save name
            </Button>
          </>
        }
      >
        <Field
          label="Name"
          value={name}
          maxLength={120}
          onChange={(e) => setName(e.target.value)}
        />
      </Dialog>
      <Dialog
        open={remove !== null}
        title="Delete this PDF?"
        variant="modal"
        onClose={() => setRemove(null)}
        footer={
          <>
            <Button variant="ghost" onClick={() => setRemove(null)}>
              Keep it
            </Button>
            <Button
              variant="danger"
              onClick={async () => {
                await store.remove(remove!.id);
                setRemove(null);
                await onChanged();
                showToast("PDF deleted");
              }}
            >
              Delete PDF
            </Button>
          </>
        }
      >
        <p>
          “{remove?.title}” and its highlights and bookmarks will be removed from this phone.
          Flashcards you made from it stay. You can add the file again later.
        </p>
      </Dialog>
    </div>
  );
}
