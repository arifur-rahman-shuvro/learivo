import { useState, type ReactNode } from "react";
import { Button, EmptyState, PageHeader, Spinner } from "../../../ui-kit/index.ts";
import { loadBest, type BrainGame } from "./storage.ts";
import { useBrainData, type BrainData } from "./useBrainData.ts";
import "./brain.css";

/**
 * Loads the student's content, shows loading, an error with Retry or "add more questions",
 * then a short how-to with Start, and only then the game itself.
 */
export function Gate({
  game,
  title,
  help,
  how,
  onExit,
  enough,
  needs,
  children,
}: {
  game: BrainGame;
  title: string;
  help: string;
  how: string;
  onExit: () => void;
  /** True when the data holds enough to play. */
  enough: (d: BrainData) => boolean;
  /** Said when there is not enough, in plain words. */
  needs: string;
  children: (d: BrainData) => ReactNode;
}) {
  const { data, error, retry } = useBrainData();
  const [started, setStarted] = useState(false);
  const header = <PageHeader title={title} help={help} onBack={onExit} backLabel="Brain Gym" />;

  if (error)
    return (
      <div className="bg-wrap flex flex-col gap-3">
        {header}
        <EmptyState
          title="Could not load your questions"
          description={error}
          action={<Button onClick={retry}>Try again</Button>}
        />
      </div>
    );
  if (!data)
    return (
      <div className="bg-wrap flex flex-col gap-3">
        {header}
        <div className="grid place-items-center p-8" role="status" aria-label="Loading">
          <Spinner />
        </div>
      </div>
    );
  if (!enough(data))
    return (
      <div className="bg-wrap flex flex-col gap-3">
        {header}
        <EmptyState
          title="Not enough to play yet"
          description={needs}
          action={<Button onClick={onExit}>Back to Brain Gym</Button>}
        />
      </div>
    );
  if (!started) {
    const best = loadBest(game);
    return (
      <div className="bg-wrap flex flex-col gap-3">
        {header}
        <div className="lv-card flex flex-col gap-3 p-4" data-testid="intro">
          <p className="m-0">{how}</p>
          <p className="m-0 text-sm text-muted">
            Built from your own questions. Nothing here changes your practice results or streak.
            {best.plays > 0 ? ` Best so far: ${best.score}.` : ""}
          </p>
          <Button autoFocus onClick={() => setStarted(true)}>
            Start
          </Button>
        </div>
      </div>
    );
  }
  return <>{children(data)}</>;
}
