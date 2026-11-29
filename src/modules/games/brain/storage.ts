export type BrainGame = "streak" | "boss" | "blitz" | "gap";
export interface Best {
  score: number;
  plays: number;
}
const key = (g: BrainGame) => `learivo.brain.${g}`;

/** Storage can be blocked or full: every call is safe and the games work without it. */
export function loadBest(g: BrainGame): Best {
  try {
    const o = JSON.parse(window.localStorage.getItem(key(g)) ?? "null") as Partial<Best> | null;
    const ok = (n: unknown) =>
      typeof n === "number" && Number.isFinite(n) && n >= 0 ? Math.floor(n) : 0;
    return { score: ok(o?.score), plays: ok(o?.plays) };
  } catch {
    return { score: 0, plays: 0 };
  }
}

/** Records a finished round and returns the new best, and whether the score beat the old one. */
export function saveRound(g: BrainGame, score: number): { best: Best; record: boolean } {
  const old = loadBest(g);
  const best = { score: Math.max(old.score, Math.floor(score)), plays: old.plays + 1 };
  try {
    window.localStorage.setItem(key(g), JSON.stringify(best));
  } catch {
    /* ignore */
  }
  return { best, record: best.score > old.score && score > 0 };
}
