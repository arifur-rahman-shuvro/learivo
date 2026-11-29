import type { Item } from "./items.ts";

/** How a round of questions is scored and when it ends. */
export type Rules =
  | { kind: "streak" }
  | { kind: "boss"; hp: number; hearts: number }
  | { kind: "count"; limit: number };

export interface RunState {
  items: readonly Item[];
  index: number;
  right: number;
  wrong: number;
  /** Right answers in a row now. */
  streak: number;
  best: number;
  hp: number;
  hearts: number;
  /** The option chosen for the current item, until Next. */
  picked: number | null;
  over: boolean;
  /** Only for the boss: it was beaten. For the others: every item was answered right (streak) or it is just over. */
  won: boolean;
}

export const BOSS = { hp: 10, hearts: 3, comboAt: 3 } as const;

/** A boss fight needs enough items to finish even if the pool is small, so a small pool repeats. */
export function bossItems(
  pool: readonly Item[],
  hp: number = BOSS.hp,
  hearts: number = BOSS.hearts,
) {
  const need = hp + hearts - 1;
  const out: Item[] = [];
  for (let i = 0; out.length < need && pool.length > 0; i++) {
    const it = pool[i % pool.length]!;
    out.push({ ...it, key: `${it.key}#${i}` });
  }
  return out;
}

export function start(items: readonly Item[], rules: Rules): RunState {
  return {
    items,
    index: 0,
    right: 0,
    wrong: 0,
    streak: 0,
    best: 0,
    hp: rules.kind === "boss" ? rules.hp : 0,
    hearts: rules.kind === "boss" ? rules.hearts : 0,
    picked: null,
    over: items.length === 0,
    won: false,
  };
}

export const current = (s: RunState): Item | undefined => s.items[s.index];

/** The most items a round will ask. */
export const total = (s: RunState, rules: Rules): number =>
  rules.kind === "count" ? Math.min(rules.limit, s.items.length) : s.items.length;

/** Answers the current item. Does nothing if it is already answered or the round is over. */
export function pick(s: RunState, choice: number, rules: Rules): RunState {
  const item = current(s);
  if (!item || s.picked !== null || s.over || choice < 0 || choice >= item.options.length) return s;
  const ok = choice === item.correct;
  const n: RunState = { ...s, picked: choice };
  if (ok) {
    n.right++;
    n.streak++;
    n.best = Math.max(n.best, n.streak);
    if (rules.kind === "boss") {
      // three right in a row and every hit after that does double damage
      n.hp = Math.max(0, n.hp - (n.streak > BOSS.comboAt ? 2 : 1));
    }
  } else {
    n.wrong++;
    n.streak = 0;
    if (rules.kind === "boss") n.hearts = Math.max(0, n.hearts - 1);
  }
  const last = s.index + 1 >= total(s, rules);
  if (rules.kind === "streak") n.over = !ok || last;
  else if (rules.kind === "boss") n.over = n.hp === 0 || n.hearts === 0 || last;
  else n.over = last;
  n.won = rules.kind === "boss" ? n.hp === 0 : rules.kind === "streak" ? ok && last : false;
  return n;
}

/** Moves to the next item. Stays on the last one once the round is over. */
export function advance(s: RunState): RunState {
  if (s.picked === null || s.over) return s;
  return { ...s, index: s.index + 1, picked: null };
}

/** What a round scored, for the result line and for saving the best. */
export function score(s: RunState, rules: Rules): number {
  return rules.kind === "boss" ? s.right : rules.kind === "streak" ? s.best : s.right;
}
