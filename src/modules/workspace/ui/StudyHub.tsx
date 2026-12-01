import { useEffect, useState } from "react";
import {
  BookIcon,
  BookmarkIcon,
  CardsIcon,
  ClockIcon,
  GamesIcon,
  GlossaryIcon,
  NoteIcon,
  PageHeader,
  PlusIcon,
  QuestionsIcon,
  SparkIcon,
  Tile,
  TileGrid,
} from "../../../ui-kit/index.ts";
import { sendIntent, type Intent } from "../../../core/intents.ts";
import { DEFAULT_QUERY } from "../../question-bank/data/repo.ts";
import { useBank } from "../../question-bank/ui/bank.tsx";
import { clock, duration, isRunning, remainingMs, elapsedMs } from "../../focus/domain/engine.ts";
import { totals } from "../../focus/domain/stats.ts";
import { useFocus, useNow } from "../../focus/ui/FocusProvider.tsx";
import { isDue } from "../domain/scheduler.ts";
import { useWorkspace } from "./workspace.tsx";

/**
 * The Study tab: everything for building and organising what you study, as big buttons.
 * It only links to screens that already exist, so each button is one tap away from its tool.
 */
export default function StudyHub({ onNavigate }: { onNavigate: (route: string) => void }) {
  const { repo: bank, rev: bankRev } = useBank();
  const ws = useWorkspace();
  const { state } = useFocus();
  const [total, setTotal] = useState<number | null>(null);
  const [due, setDue] = useState(0);
  const running = !!state.active && isRunning(state.active);
  const now = useNow(running);

  useEffect(() => {
    let alive = true;
    bank.list({ ...DEFAULT_QUERY, limit: 1 }).then(
      (p) => alive && setTotal(p.total),
      () => undefined,
    );
    ws.repo.cards().then(
      (cards) => alive && setDue(cards.filter((c) => isDue(c, new Date())).length),
      () => undefined,
    );
    return () => {
      alive = false;
    };
  }, [bank, bankRev, ws.repo, ws.rev]);

  const go = (route: string, intent?: Intent) => () => {
    if (intent) sendIntent(intent);
    onNavigate(route);
  };

  const t = state.active;
  const todaySec = totals(state.records, new Date()).today;
  const timerHelp = t
    ? `${t.phase === "focus" ? "Focus" : "Break"} ${
        remainingMs(t, now) === null ? clock(elapsedMs(t, now)) : clock(remainingMs(t, now)!, "up")
      }${running ? "" : " (paused)"}`
    : todaySec > 0
      ? `${duration(todaySec)} focused today`
      : "Pomodoro, stopwatch, countdown";

  return (
    <div className="flex flex-col gap-5">
      <PageHeader title="Study" help="Build your question bank, revise it and keep your focus." />
      <section aria-label="Main tools" className="flex flex-col gap-3">
        <Tile
          icon={<QuestionsIcon />}
          title="Questions"
          help="Search, filter and edit your bank"
          count={total ?? 0}
          countLabel="questions"
          onClick={go("#/questions")}
        />
        <Tile
          tone="accent"
          icon={<PlusIcon />}
          title="Add questions"
          help="Write one, paste a list, import or use AI"
          onClick={go("#/questions", { kind: "open", target: "hub" })}
        />
        <Tile
          icon={<BookIcon />}
          title="PDF reader"
          help="Read your books, highlight and make flashcards"
          onClick={go("#/pdf")}
        />
        <Tile icon={<ClockIcon />} title="Focus timer" help={timerHelp} onClick={go("#/focus")} />
      </section>
      <section aria-labelledby="study-revise" className="flex flex-col gap-2">
        <h2 id="study-revise" className="m-0 text-lg font-bold">
          Revise and remember
        </h2>
        <TileGrid cols={2}>
          <Tile
            stack
            icon={<CardsIcon />}
            title="Flashcards"
            help="Make and study cards"
            count={due}
            countLabel="due"
            onClick={go("#/review", { kind: "open", target: "flashcards" })}
          />
          <Tile
            stack
            icon={<NoteIcon />}
            title="Notes"
            help="Notes on any question"
            onClick={go("#/review", { kind: "open", target: "notes" })}
          />
          <Tile
            stack
            icon={<GlossaryIcon />}
            title="Glossary"
            help="Terms you want to remember"
            onClick={go("#/review", { kind: "open", target: "glossary" })}
          />
          <Tile
            stack
            icon={<BookmarkIcon />}
            title="Subjects"
            help="Subjects, chapters, colours"
            onClick={go("#/questions", { kind: "open", target: "subjects" })}
          />
        </TileGrid>
      </section>
      <section aria-labelledby="study-more" className="flex flex-col gap-2">
        <h2 id="study-more" className="m-0 text-lg font-bold">
          More
        </h2>
        <TileGrid cols={2}>
          <Tile
            stack
            icon={<SparkIcon />}
            title="Make AI questions"
            help="Build a prompt for your own AI"
            onClick={go("#/questions", { kind: "open", target: "prompt" })}
          />
          <Tile
            stack
            icon={<QuestionsIcon />}
            title="Import or export"
            help="Move questions in or out"
            onClick={go("#/questions", { kind: "open", target: "export" })}
          />
          <Tile
            stack
            icon={<GamesIcon />}
            title="Mini games"
            help="Train or take a break"
            onClick={go("#/games")}
          />
        </TileGrid>
      </section>
    </div>
  );
}
