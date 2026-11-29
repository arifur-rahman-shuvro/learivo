import type { GameProps } from "../types.ts";
import { Gate } from "./Gate.tsx";
import { shuffle, statementItems } from "./items.ts";
import { Round } from "./Round.tsx";

const MIN = 6;
const LIMIT = 15;

export default function Blitz(p: GameProps) {
  return (
    <Gate
      game="blitz"
      title="True or false blitz"
      help="Tap True or False on quick statements."
      how={`Up to ${LIMIT} statements from your own questions. Tap True or False. Each one shows why straight away, and there is no timer.`}
      onExit={p.onExit}
      enough={(d) => statementItems(d.questions).length >= MIN}
      needs={`This needs at least ${MIN} statements: true or false questions, or single-answer questions, in your bank. Add some in Questions, then come back.`}
    >
      {(d) => (
        <Round
          {...p}
          game="blitz"
          title="True or false blitz"
          help="Tap True or False on quick statements."
          rules={{ kind: "count", limit: LIMIT }}
          build={() => shuffle(statementItems(d.questions))}
          unit="right"
          verdict={(s) => `${s.right} of ${s.right + s.wrong} right`}
        />
      )}
    </Gate>
  );
}
