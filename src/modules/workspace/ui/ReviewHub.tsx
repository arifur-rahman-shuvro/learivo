import {
  BookmarkIcon,
  Button,
  CardsIcon,
  CheckIcon,
  GlossaryIcon,
  MistakeIcon,
  NoteIcon,
  ReviewIcon,
  Tile,
  TileGrid,
} from "../../../ui-kit/index.ts";

export type HubTab = "due" | "mistakes" | "bookmarks" | "notes" | "flashcards" | "glossary";

export interface HubCounts {
  due: number;
  mistakes: number;
  flashcards: number;
  flashcardsDue: number;
  notes: number;
  bookmarks: number;
  terms: number;
}

const plural = (n: number, one: string) => `${n} ${one}${n === 1 ? "" : "s"}`;

/**
 * The Review landing page: what to revise today at the top, then the tools in two groups.
 * "Revise" is what comes back to you; "Your library" is what you keep.
 */
export function ReviewHub({
  counts,
  onOpen,
  onPractise,
}: {
  counts: HubCounts;
  onOpen: (tab: HubTab) => void;
  onPractise: () => void;
}) {
  const todo = counts.due + counts.flashcardsDue;
  const start: HubTab = counts.due > 0 ? "due" : "flashcards";
  return (
    <div className="flex flex-col gap-5">
      <section
        aria-labelledby="review-today"
        className="lv-card lv-card-raised flex flex-col gap-4 p-5 sm:p-6"
      >
        <div className="flex items-center gap-4">
          <span
            aria-hidden
            className={`grid size-14 shrink-0 place-items-center rounded-full ${
              todo > 0 ? "bg-accent text-on-accent" : "bg-surface-2 text-success"
            }`}
          >
            {todo > 0 ? <ReviewIcon size={28} /> : <CheckIcon size={28} />}
          </span>
          <div className="min-w-0">
            <h2 id="review-today" className="m-0 text-xl font-bold leading-tight">
              {todo > 0 ? `${plural(todo, "card")} to revise today` : "You are caught up"}
            </h2>
            <p className="m-0 mt-1 text-sm text-muted">
              {todo > 0
                ? [
                    counts.due > 0 ? `${counts.due} from questions` : "",
                    counts.flashcardsDue > 0 ? `${counts.flashcardsDue} flashcards` : "",
                  ]
                    .filter(Boolean)
                    .join(" and ")
                : "Nothing is due. Practise something new, or write a note."}
            </p>
          </div>
        </div>
        {todo > 0 ? (
          <Button onClick={() => onOpen(start)}>Start revision</Button>
        ) : (
          <Button variant="secondary" onClick={onPractise}>
            Go to Practice
          </Button>
        )}
      </section>

      <section aria-labelledby="review-revise" className="flex flex-col gap-2">
        <h2 id="review-revise" className="m-0 px-1 text-sm font-semibold text-muted">
          Revise
        </h2>
        <TileGrid>
          <Tile
            tone="accent"
            icon={<ReviewIcon />}
            title="Due now"
            help={counts.due > 0 ? "Cards ready to revise" : "Nothing due. You are caught up."}
            count={counts.due}
            countLabel="due"
            onClick={() => onOpen("due")}
          />
          <Tile
            hue="danger"
            icon={<MistakeIcon />}
            title="Mistakes"
            help="Questions you missed or skipped"
            count={counts.mistakes}
            countLabel="to review"
            onClick={() => onOpen("mistakes")}
          />
          <Tile
            hue="warning"
            icon={<CardsIcon />}
            title="Flashcards"
            help={
              counts.flashcards === 0
                ? "Write your own cards"
                : `${plural(counts.flashcards, "card")} in your deck`
            }
            count={counts.flashcardsDue}
            countLabel="due"
            onClick={() => onOpen("flashcards")}
          />
        </TileGrid>
      </section>

      <section aria-labelledby="review-library" className="flex flex-col gap-2">
        <h2 id="review-library" className="m-0 px-1 text-sm font-semibold text-muted">
          Your library
        </h2>
        <TileGrid>
          <Tile
            hue="success"
            icon={<NoteIcon />}
            title="Notes"
            help={counts.notes === 0 ? "Keep your own notes" : plural(counts.notes, "note")}
            onClick={() => onOpen("notes")}
          />
          <Tile
            hue="warning"
            icon={<BookmarkIcon />}
            title="Bookmarks"
            help={
              counts.bookmarks === 0
                ? "Save questions to come back to"
                : `${plural(counts.bookmarks, "saved question")}`
            }
            onClick={() => onOpen("bookmarks")}
          />
          <Tile
            icon={<GlossaryIcon />}
            title="Glossary"
            help={counts.terms === 0 ? "Build your own word list" : plural(counts.terms, "term")}
            onClick={() => onOpen("glossary")}
          />
        </TileGrid>
      </section>
    </div>
  );
}
