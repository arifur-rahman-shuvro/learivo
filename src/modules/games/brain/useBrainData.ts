import { useEffect, useState } from "react";
import type { QuestionRecord } from "../../question-bank/data/repo.ts";
import { errorText, useBank } from "../../question-bank/ui/bank.tsx";
import { fetchPool, usePractice } from "../../practice/ui/practice.tsx";
import { useWorkspace } from "../../workspace/ui/workspace.tsx";
import type { GlossaryTerm } from "../../workspace/domain/cards.ts";
import { byArea, type AreaStat } from "../../workspace/domain/insights.ts";

export interface BrainData {
  questions: QuestionRecord[];
  glossary: GlossaryTerm[];
  /** Accuracy per subject and chapter from finished sessions. */
  stats: AreaStat[];
}

/** The student's own questions, glossary and past results, read once when a Brain Gym game opens. */
export function useBrainData(): {
  data: BrainData | null;
  error: string | null;
  retry: () => void;
} {
  const { repo } = useBank();
  const { attempts } = usePractice();
  const ws = useWorkspace().repo;
  const [state, setState] = useState<{ data: BrainData | null; error: string | null }>({
    data: null,
    error: null,
  });
  const [tries, setTries] = useState(0);
  useEffect(() => {
    let alive = true;
    setState({ data: null, error: null });
    Promise.all([
      fetchPool(repo, { nodeId: null, tagId: null, collectionId: null }),
      ws.glossary().catch(() => [] as GlossaryTerm[]),
      attempts.facts(5000).catch(() => []),
    ]).then(
      ([questions, glossary, facts]) =>
        alive && setState({ data: { questions, glossary, stats: byArea(facts, 2) }, error: null }),
      (e) => alive && setState({ data: null, error: errorText(e) }),
    );
    return () => {
      alive = false;
    };
  }, [repo, attempts, ws, tries]);
  return { ...state, retry: () => setTries((n) => n + 1) };
}
