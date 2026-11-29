import type { GameProps } from "../types.ts";
import { Gate } from "./Gate.tsx";
import { gapItems, shuffle } from "./items.ts";
import { Round } from "./Round.tsx";

const MIN = 4;
const LIMIT = 10;

export default function Gap(p: GameProps) {
  return (
    <Gate
      game="gap"
      title="Fill the gap"
      help="Finish the sentence with the missing word."
      how={`Up to ${LIMIT} sentences from your own questions and explanations, each with one key word hidden. Pick the word that fits.`}
      onExit={p.onExit}
      enough={(d) => gapItems(d.questions, d.glossary).length >= MIN}
      needs={`This needs at least ${MIN} gaps: fill in the blank questions, or explanations that use words from your Glossary (at least 3 terms). Add some, then come back.`}
    >
      {(d) => (
        <Round
          {...p}
          game="gap"
          title="Fill the gap"
          help="Finish the sentence with the missing word."
          rules={{ kind: "count", limit: LIMIT }}
          build={() => shuffle(gapItems(d.questions, d.glossary))}
          unit="right"
          verdict={(s) => `${s.right} of ${s.right + s.wrong} right`}
        />
      )}
    </Gate>
  );
}
