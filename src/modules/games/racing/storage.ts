const KEY = "learivo.racing.best";

export interface Best {
  score: number;
  runs: number;
}

/** Storage can be blocked or full: every call is safe and the game works without it. */
export function loadBest(): Best {
  try {
    const o = JSON.parse(window.localStorage.getItem(KEY) ?? "null") as Partial<Best> | null;
    const ok = (n: unknown) =>
      typeof n === "number" && Number.isFinite(n) && n >= 0 ? Math.floor(n) : 0;
    return { score: ok(o?.score), runs: ok(o?.runs) };
  } catch {
    return { score: 0, runs: 0 };
  }
}

/** Records a finished run and returns the new best. */
export function saveRun(score: number): { best: Best; record: boolean } {
  const old = loadBest();
  const best = { score: Math.max(old.score, Math.floor(score)), runs: old.runs + 1 };
  try {
    window.localStorage.setItem(KEY, JSON.stringify(best));
  } catch {
    /* ignore */
  }
  return { best, record: best.score > old.score };
}
