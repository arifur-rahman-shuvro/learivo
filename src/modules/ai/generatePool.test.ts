import { beforeEach, describe, expect, it, vi } from "vitest";

const askPool = vi.fn();
vi.mock("./pool.ts", () => ({ askPool: (...a: unknown[]) => askPool(...a) }));

import { generateMany, POOL_BATCH } from "./generate.ts";
import { DEFAULT_SPEC } from "../question-bank/domain/promptBuilder.ts";

const q = (n: number) => ({
  stem: `Question number ${n}`,
  type: "single_choice",
  options: [
    { text: "A", correct: true },
    { text: "B", correct: false },
  ],
});
const batch = (from: number, n: number) =>
  JSON.stringify({ questions: Array.from({ length: n }, (_, i) => q(from + i)) });
const reply = (text: string) => Promise.resolve({ text, provider: "p", model: "m" });

beforeEach(() => askPool.mockReset());

describe("generateMany with Learivo AI", () => {
  it("writes small batches through the pool and never uses a student key or fetch", async () => {
    const f = vi.fn();
    vi.stubGlobal("fetch", f);
    askPool
      .mockImplementationOnce(() => reply(batch(0, POOL_BATCH)))
      .mockImplementationOnce(() => reply(batch(POOL_BATCH, 5)));
    const out = await generateMany(
      { pool: true },
      { ...DEFAULT_SPEC, subject: "Anatomy", count: 15 },
    );
    expect(JSON.parse(out.text)).toHaveLength(15);
    expect(askPool).toHaveBeenCalledTimes(2);
    expect(askPool.mock.calls[0]![0]).toBe("qgen.create");
    expect((askPool.mock.calls[0]![2] as { maxTokens: number }).maxTokens).toBe(4000);
    expect(f).not.toHaveBeenCalled();
    vi.unstubAllGlobals();
  });

  it("uses the plan feature for the coverage plan", async () => {
    const plan = JSON.stringify({
      plan: [
        { point: "Heart", questions: 5 },
        { point: "Lungs", questions: 5 },
        { point: "Liver", questions: 5 },
      ],
    });
    askPool
      .mockImplementationOnce(() => reply(plan))
      .mockImplementationOnce(() => reply(batch(0, 10)))
      .mockImplementationOnce(() => reply(batch(10, 5)));
    const out = await generateMany(
      { pool: true },
      { ...DEFAULT_SPEC, subject: "Anatomy", mode: "create", autoCount: true },
    );
    expect(askPool.mock.calls.map((c) => c[0])).toEqual([
      "qgen.plan",
      "qgen.create",
      "qgen.create",
    ]);
    expect(JSON.parse(out.text)).toHaveLength(15);
  });

  it("a refusal stops the run, keeps earlier questions and does not fall back to anything else", async () => {
    const f = vi.fn();
    vi.stubGlobal("fetch", f);
    askPool
      .mockImplementationOnce(() => reply(batch(0, POOL_BATCH)))
      .mockImplementationOnce(() =>
        Promise.reject(new Error("You have used today's Learivo AI allowance.")),
      );
    const out = await generateMany(
      { pool: true },
      { ...DEFAULT_SPEC, subject: "Anatomy", count: 30 },
    );
    expect(JSON.parse(out.text)).toHaveLength(POOL_BATCH);
    expect(out.stoppedBecause).toContain("allowance");
    expect(askPool).toHaveBeenCalledTimes(2);
    expect(f).not.toHaveBeenCalled();
    vi.unstubAllGlobals();
  });

  it("Stop ends the run before the next batch", async () => {
    const ctl = new AbortController();
    askPool.mockImplementationOnce(() => {
      ctl.abort();
      return reply(batch(0, POOL_BATCH));
    });
    const out = await generateMany(
      { pool: true },
      { ...DEFAULT_SPEC, subject: "Anatomy", count: 30 },
      { signal: ctl.signal },
    );
    expect(out.asked).toBe(POOL_BATCH);
    expect(out.stoppedBecause).toBe("Stopped.");
    expect(askPool).toHaveBeenCalledTimes(1);
  });
});
