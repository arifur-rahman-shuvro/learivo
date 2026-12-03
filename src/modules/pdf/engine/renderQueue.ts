import type { Job } from "./types.ts";

/**
 * Pages are drawn on the main thread, so drawing six at once makes scrolling stutter. This queue runs
 * a couple at a time and always picks the page closest to the one being read first.
 */
const LIMIT = 2;

interface Item {
  rank: () => number;
  start: () => Job;
  resolve: () => void;
  reject: (e: unknown) => void;
  state: "waiting" | "running" | "finished";
  job?: Job;
}

const waiting = new Set<Item>();
let running = 0;
/** The page the student is on; pages near it are drawn first. */
let focus = 1;
/** While the page is flying past (a fast scroll) nothing new starts: drawing then only makes it stutter. */
let paused = false;

export function setFocusPage(n: number): void {
  focus = n;
}
export function setRenderingPaused(on: boolean): void {
  if (paused === on) return;
  paused = on;
  if (!on) pump();
}
export function focusPage(): number {
  return focus;
}

function pump(): void {
  while (!paused && running < LIMIT && waiting.size > 0) {
    let best: Item | undefined;
    let bestRank = Infinity;
    for (const it of waiting) {
      const r = it.rank();
      if (r < bestRank) {
        bestRank = r;
        best = it;
      }
    }
    if (!best) return;
    waiting.delete(best);
    const item = best;
    item.state = "running";
    running += 1;
    const finish = () => {
      item.state = "finished";
      running -= 1;
      pump();
    };
    try {
      item.job = item.start();
    } catch (e) {
      finish();
      item.reject(e);
      continue;
    }
    item.job.done.then(
      () => {
        finish();
        item.resolve();
      },
      (e) => {
        finish();
        item.reject(e);
      },
    );
  }
}

/** Queues work. `rank` is asked again each time a slot frees up; the lowest rank goes first. */
export function schedule(rank: () => number, start: () => Job): Job {
  let item!: Item;
  const done = new Promise<void>((resolve, reject) => {
    item = { rank, start, resolve, reject, state: "waiting" };
  });
  waiting.add(item);
  pump();
  return {
    done,
    cancel() {
      if (item.state === "waiting") {
        waiting.delete(item);
        item.state = "finished";
        item.resolve();
      } else if (item.state === "running") item.job?.cancel();
    },
  };
}

/** Distance of a page from the one being read, as a queue rank (nearest first). */
export function rankOf(n: number, extra = 0): () => number {
  return () => Math.abs(n - focus) * 10 + extra;
}
