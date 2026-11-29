import type { GameProps } from "../types.ts";
import { Gate } from "./Gate.tsx";
import { choiceItems, shuffle } from "./items.ts";
import { Round } from "./Round.tsx";

const MIN = 3;

export default function Streak(p: GameProps) {
  return (
    <Gate
      game="streak"
      title="Streak run"
      help="Keep going until your first wrong answer."
      how="Answer questions from your own bank one after another. Every right answer adds to your streak. The first wrong answer ends the run, so read carefully."
      onExit={p.onExit}
      enough={(d) => choiceItems(d.questions).length >= MIN}
      needs={`Streak run needs at least ${MIN} single-answer questions in your bank. Add some in Questions, then come back.`}
    >
      {(d) => (
        <Round
          {...p}
          game="streak"
          title="Streak run"
          help="Keep going until your first wrong answer."
          rules={{ kind: "streak" }}
          build={() => shuffle(choiceItems(d.questions))}
          unit="in a row"
          verdict={(s) =>
            s.won
              ? `You answered all ${s.right} questions in a row!`
              : `Your streak: ${s.best} in a row`
          }
        />
      )}
    </Gate>
  );
}
