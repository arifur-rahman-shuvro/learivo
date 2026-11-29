import { useEffect, useRef, useState } from "react";
import { Button, PageHeader, ProgressBar } from "../../../ui-kit/index.ts";
import type { GameProps } from "../types.ts";
import type { Item } from "./items.ts";
import { advance, current, pick, score, start, total, type Rules, type RunState } from "./run.ts";
import { loadBest, saveRound, type BrainGame } from "./storage.ts";
import "./brain.css";

export interface RoundProps extends GameProps {
  game: BrainGame;
  title: string;
  help: string;
  rules: Rules;
  /** Builds the items for a new round (called on Play again too, so questions reshuffle). */
  build: () => Item[];
  /** What the score means, for the result line: "in a row", "right", and so on. */
  unit: string;
  /** A line for the end of the round. */
  verdict: (s: RunState) => string;
  /** Shown above the question for the boss: its name and health. */
  boss?: string;
}

/** The shared screen: one item at a time, instant feedback with the explanation, then Next. */
export function Round(p: RoundProps) {
  const { game, rules, build, onFinish } = p;
  const [s, setS] = useState<RunState>(() => start(build(), rules));
  const [best, setBest] = useState(() => loadBest(game));
  const [record, setRecord] = useState(false);
  const reported = useRef(false);
  const startedAt = useRef(Date.now());
  const item = current(s);

  // report once when the round is over (after the last answer has been shown)
  const [showResult, setShowResult] = useState(false);
  useEffect(() => {
    if (!s.over || reported.current) return;
    reported.current = true;
    const res = saveRound(game, score(s, rules));
    setBest(res.best);
    setRecord(res.record);
    onFinish({
      gameId: game,
      score: score(s, rules),
      durationSeconds: Math.round((Date.now() - startedAt.current) / 1000),
      correct: s.right,
      total: s.right + s.wrong,
      finishedAt: new Date().toISOString(),
    });
  }, [s, game, rules, onFinish]);

  const again = () => {
    reported.current = false;
    startedAt.current = Date.now();
    setShowResult(false);
    setRecord(false);
    setS(start(build(), rules));
  };

  const n = total(s, rules);
  const hud =
    rules.kind === "streak" ? (
      <>
        <span>
          Streak <b data-testid="streak">{s.streak}</b>
        </span>
        <span>
          Best <b data-testid="best">{Math.max(best.score, s.best)}</b>
        </span>
      </>
    ) : rules.kind === "boss" ? (
      <>
        <span aria-label={`${s.hearts} hearts left`} data-testid="hearts">
          {Array.from({ length: rules.hearts }, (_, i) => (i < s.hearts ? "♥" : "♡")).join(" ")}
        </span>
        <span>
          Streak <b data-testid="streak">{s.streak}</b>
        </span>
      </>
    ) : (
      <>
        <span>
          Question{" "}
          <b data-testid="count">
            {Math.min(s.index + 1, n)} / {n}
          </b>
        </span>
        <span>
          Right <b data-testid="right">{s.right}</b>
        </span>
      </>
    );

  const finished = s.over && showResult;
  const ok = item && s.picked !== null && s.picked === item.correct;

  return (
    <div className="bg-wrap flex flex-col gap-3">
      <PageHeader title={p.title} help={p.help} onBack={p.onExit} backLabel="Brain Gym" />
      {rules.kind === "boss" && (
        <div className="lv-card flex flex-col gap-1 p-3" data-testid="boss">
          <p className="m-0 font-bold">{p.boss}</p>
          <ProgressBar value={(s.hp / rules.hp) * 100} label="Boss health" />
          <p className="m-0 text-sm text-muted" data-testid="hp">
            {s.hp} of {rules.hp} health left
          </p>
        </div>
      )}
      <div className="bg-hud lv-card">{hud}</div>

      {!finished && item && (
        <div className="lv-card flex flex-col gap-3 p-4" data-testid="card">
          <p className="m-0 text-xs text-muted">{item.area}</p>
          {item.note && item.noteAbove && (
            <p className="m-0 text-sm text-muted" data-testid="note">
              {item.note}
            </p>
          )}
          <p className="bg-prompt m-0 text-lg font-semibold" data-testid="prompt">
            {item.prompt}
          </p>
          {item.note && !item.noteAbove && <p className="m-0 text-sm text-muted">{item.note}</p>}
          <div className="bg-options" role="group" aria-label="Answers">
            {item.options.map((o, i) => {
              const state =
                s.picked === null
                  ? ""
                  : i === item.correct
                    ? "right"
                    : i === s.picked
                      ? "wrong"
                      : "";
              return (
                <button
                  key={i}
                  type="button"
                  className="bg-option"
                  data-state={state}
                  aria-disabled={s.picked !== null}
                  onClick={() => setS((x) => pick(x, i, rules))}
                >
                  {o}
                  {state === "right" && <span className="sr-only"> (correct)</span>}
                  {state === "wrong" && <span className="sr-only"> (your answer, wrong)</span>}
                </button>
              );
            })}
          </div>
          {s.picked !== null && (
            <div className="flex flex-col gap-2" role="status" aria-live="polite">
              <p className="m-0 font-bold" data-testid="verdict">
                {ok ? "Right!" : `Not quite. The answer is: ${item.options[item.correct]}`}
              </p>
              {item.explanation && <p className="m-0 text-sm">{item.explanation}</p>}
              <Button
                autoFocus
                onClick={() => (s.over ? setShowResult(true) : setS((x) => advance(x)))}
              >
                {s.over ? "See result" : "Next"}
              </Button>
            </div>
          )}
        </div>
      )}

      {finished && (
        <div
          className="lv-card flex flex-col items-center gap-2 p-5 text-center"
          data-testid="result"
        >
          <p className="m-0 text-2xl font-black" data-testid="headline">
            {s.won && rules.kind === "boss"
              ? "Boss defeated!"
              : record
                ? "New best!"
                : "Round over"}
          </p>
          <p className="m-0 text-lg font-semibold">{p.verdict(s)}</p>
          <p className="m-0 text-sm text-muted tabular-nums">
            {s.right} right, {s.wrong} wrong · Best {best.score} {p.unit} · Played {best.plays}
          </p>
          <div className="flex flex-wrap justify-center gap-2 pt-2">
            <Button onClick={again}>Play again</Button>
            <Button variant="secondary" onClick={p.onExit}>
              Back to Brain Gym
            </Button>
          </div>
        </div>
      )}
    </div>
  );
}
