import { useEffect, useState } from "react";
import { Button, Dialog } from "../../../ui-kit/index.ts";
import { LIMITS } from "../../workspace/domain/cards.ts";
import { showToast } from "../../../core/toast.ts";
import { useWorkspace } from "../../workspace/ui/workspace.tsx";

export type SaveKind = "flashcard" | "term";

/** Turns text picked in a book into a flashcard or a glossary term, filled in as far as it can be. */
export function SaveDialog({
  kind,
  text,
  source,
  onClose,
}: {
  kind: SaveKind;
  text: string;
  /** "Anatomy, page 12": added after the answer so the card remembers where it came from. */
  source: string;
  onClose: () => void;
}) {
  const ws = useWorkspace();
  const card = kind === "flashcard";
  const [first, setFirst] = useState(text.slice(0, card ? LIMITS.front : LIMITS.term));
  const [second, setSecond] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    console.log("[dbg] SaveDialog mounted");
    return () => console.log("[dbg] SaveDialog unmounted");
  }, []);

  async function save() {
    setBusy(true);
    setError(null);
    try {
      const answer = second.trim() === "" ? "" : `${second.trim()}\n\n(${source})`;
      if (card) await ws.repo.saveFlashcard({ id: null, front: first, back: answer });
      else await ws.repo.saveTerm({ id: null, term: first, definition: answer });
      ws.refresh();
      showToast(card ? "Flashcard saved" : "Added to your glossary");
      onClose();
    } catch (e) {
      setError(e instanceof Error ? e.message : "Could not save.");
      setBusy(false);
    }
  }

  return (
    <Dialog
      open
      title={card ? "Make a flashcard" : "Add to glossary"}
      onClose={onClose}
      variant="modal"
      footer={
        <>
          <Button variant="ghost" onClick={onClose}>
            Cancel
          </Button>
          <Button onClick={save} loading={busy}>
            {card ? "Save flashcard" : "Save term"}
          </Button>
        </>
      }
    >
      <div className="flex flex-col gap-3">
        <label className="flex flex-col gap-1.5 text-sm font-semibold">
          {card ? "Front (the question)" : "Term"}
          <textarea
            className="lv-input min-h-20 font-normal"
            value={first}
            maxLength={card ? LIMITS.front : LIMITS.term}
            onChange={(e) => setFirst(e.target.value)}
          />
        </label>
        <label className="flex flex-col gap-1.5 text-sm font-semibold">
          {card ? "Back (the answer)" : "What it means"}
          <textarea
            className="lv-input min-h-28 font-normal"
            value={second}
            maxLength={card ? LIMITS.back : LIMITS.definition}
            onChange={(e) => {
              console.log(`[dbg] back onChange ${e.target.value}`);
              setSecond(e.target.value);
            }}
          />
        </label>
        <p className="text-sm text-muted">The page you are on is saved with it: {source}.</p>
        {error && (
          <p role="alert" className="text-sm font-medium text-danger">
            {error}
          </p>
        )}
      </div>
    </Dialog>
  );
}
