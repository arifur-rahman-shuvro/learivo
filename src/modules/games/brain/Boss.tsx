import { useState } from "react";
import { Button, EmptyState, PageHeader } from "../../../ui-kit/index.ts";
import type { GameProps } from "../types.ts";
import { Gate } from "./Gate.tsx";
import { ALL_TOPICS, bossChoices, choiceItems, shuffle } from "./items.ts";
import { BOSS, bossItems } from "./run.ts";
import { Round } from "./Round.tsx";

const pct = (a: number) => `${Math.round(a * 100)}%`;

export default function Boss(p: GameProps) {
  const [area, setArea] = useState<string | null>(null);
  return (
    <Gate
      game="boss"
      title="Weak spot boss"
      help="Defeat your weakest topic in a short fight."
      how={`Your weakest topic is the boss, with ${BOSS.hp} health. Each right answer hurts it, and three right in a row make every hit after that count double. Each wrong answer costs you a heart; you have ${BOSS.hearts}.`}
      onExit={p.onExit}
      enough={(d) => bossChoices(d.questions, d.stats).length > 0}
      needs="A boss needs at least 4 single-answer questions. Add more in Questions, then come back."
    >
      {(d) => {
        const options = bossChoices(d.questions, d.stats);
        if (area === null)
          return (
            <div className="bg-wrap flex flex-col gap-3">
              <PageHeader
                title="Weak spot boss"
                help="Pick the boss to fight."
                onBack={p.onExit}
                backLabel="Brain Gym"
              />
              <div className="bg-choices" role="group" aria-label="Choose a boss">
                {options.map((o) => (
                  <Button key={o.area} variant="secondary" onClick={() => setArea(o.area)}>
                    {o.area}
                    {o.accuracy === null
                      ? ` (no results yet, ${o.questions} questions)`
                      : ` (you get ${pct(o.accuracy)} right)`}
                  </Button>
                ))}
              </div>
            </div>
          );
        const pool = choiceItems(d.questions).filter((i) => area === ALL_TOPICS || i.area === area);
        if (pool.length === 0)
          return (
            <EmptyState
              title="That topic has no questions now"
              description="Go back and pick another boss."
              action={<Button onClick={() => setArea(null)}>Choose again</Button>}
            />
          );
        return (
          <Round
            {...p}
            key={area}
            game="boss"
            title="Weak spot boss"
            help="Defeat your weakest topic in a short fight."
            rules={{ kind: "boss", hp: BOSS.hp, hearts: BOSS.hearts }}
            boss={`Boss: ${area}`}
            build={() => bossItems(shuffle(pool))}
            unit="right"
            verdict={(s) =>
              s.won
                ? `You beat ${area} with ${s.hearts} hearts left`
                : `${area} survived. Try again.`
            }
          />
        );
      }}
    </Gate>
  );
}
