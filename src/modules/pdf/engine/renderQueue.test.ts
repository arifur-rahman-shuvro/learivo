import { describe, expect, it } from "vitest";
import { schedule, setFocusPage, setRenderingPaused, rankOf } from "./renderQueue.ts";
import type { Job } from "./types.ts";

function manual(log: string[], name: string) {
  let finish!: () => void;
  const job: Job = {
    done: new Promise<void>((r) => (finish = r)),
    cancel: () => log.push(`cancel ${name}`),
  };
  return { job, finish: () => finish() };
}
const tick = () => new Promise((r) => setTimeout(r, 0));

describe("render queue", () => {
  it("runs two at a time and starts the page nearest the reader first", async () => {
    setFocusPage(5);
    const log: string[] = [];
    const jobs = new Map<number, ReturnType<typeof manual>>();
    const add = (n: number) =>
      schedule(rankOf(n), () => {
        log.push(`start ${n}`);
        const m = manual(log, String(n));
        jobs.set(n, m);
        return m.job;
      });
    // Nothing is running yet, so the first two queued start at once.
    add(9);
    add(1);
    add(4);
    add(6);
    expect(log).toEqual(["start 9", "start 1"]);
    jobs.get(9)!.finish();
    await tick();
    expect(log.slice(2)).toEqual(["start 4"]); // 4 is nearer to 5 than 6? both 1 away: first queued wins
    jobs.get(1)!.finish();
    await tick();
    expect(log.slice(3)).toEqual(["start 6"]);
    jobs.get(4)!.finish();
    jobs.get(6)!.finish();
    await tick();
  });

  it("drops a waiting job without starting it, and cancels a running one", async () => {
    setFocusPage(1);
    const log: string[] = [];
    const first = manual(log, "a");
    const second = manual(log, "b");
    const a = schedule(rankOf(1), () => first.job);
    const b = schedule(rankOf(2), () => second.job);
    let started = false;
    const c = schedule(rankOf(3), () => {
      started = true;
      return manual(log, "c").job;
    });
    c.cancel();
    await c.done; // resolves quietly
    a.cancel();
    expect(log).toContain("cancel a");
    first.finish();
    second.finish();
    await Promise.all([a.done, b.done]);
    expect(started).toBe(false);
  });

  it("passes a failure on and keeps going", async () => {
    setFocusPage(1);
    const bad = schedule(rankOf(1), () => ({
      done: Promise.reject(new Error("boom")),
      cancel: () => undefined,
    }));
    await expect(bad.done).rejects.toThrow("boom");
    let ran = false;
    const ok = schedule(rankOf(1), () => {
      ran = true;
      return { done: Promise.resolve(), cancel: () => undefined };
    });
    await ok.done;
    expect(ran).toBe(true);
  });

  it("starts nothing while paused, then carries on", async () => {
    setFocusPage(1);
    setRenderingPaused(true);
    let started = 0;
    const job = schedule(rankOf(1), () => {
      started += 1;
      return { done: Promise.resolve(), cancel: () => undefined };
    });
    await tick();
    expect(started).toBe(0);
    setRenderingPaused(false);
    await job.done;
    expect(started).toBe(1);
  });
});
