// @vitest-environment node
import { describe, expect, it, vi } from "vitest";

vi.mock("../../core/supabase.ts", () => ({ supabase: {} }));

import { askPool, PoolError, poolUsable, runSteps, type PoolAllowance } from "./pool.ts";

const allowance = (o: Partial<PoolAllowance>): PoolAllowance => ({
  pool_open: true,
  consented: true,
  notice_version: "x",
  timezone: "Asia/Dhaka",
  day: { requests_used: 0, requests_limit: 3, tokens_used: 0, tokens_limit: 1 },
  month: { requests_used: 0, requests_limit: 3, tokens_used: 0, tokens_limit: 1 },
  ...o,
});

describe("poolUsable", () => {
  it("needs an open pool and consent", () => {
    expect(poolUsable(null)).toBe(false);
    expect(poolUsable(allowance({}))).toBe(true);
    expect(poolUsable(allowance({ pool_open: false }))).toBe(false);
    expect(poolUsable(allowance({ consented: false }))).toBe(false);
  });
});

describe("askPool", () => {
  it("returns the text and sends a request id", async () => {
    const invoke = vi.fn(async () => ({
      data: { text: "hi", provider: "p", model: "m" },
      error: null,
    }));
    const r = await askPool("qgen.create", "go", { invoke, maxTokens: 500 });
    expect(r.text).toBe("hi");
    const body = (invoke.mock.calls[0] as unknown as [string, { body: Record<string, unknown> }])[1]
      .body;
    expect(body.feature).toBe("qgen.create");
    expect(body.max_tokens).toBe(500);
    expect(typeof body.request_id).toBe("string");
  });
  it("turns a server refusal into a PoolError that offers the own-key choice", async () => {
    const res = new Response(JSON.stringify({ error: "Used up.", reason: "daily_limit" }), {
      status: 429,
    });
    const invoke = async () => ({
      data: null,
      error: Object.assign(new Error("x"), { context: res }),
    });
    const e = await askPool("f.x", "p", { invoke }).catch((x: PoolError) => x);
    expect(e).toBeInstanceOf(PoolError);
    expect((e as PoolError).reason).toBe("daily_limit");
    expect((e as PoolError).offerOwnKey).toBe(true);
    expect((e as PoolError).message).toBe("Used up.");
  });
  it("a consent problem does not offer the own key (the student must read the notice)", async () => {
    const res = new Response(JSON.stringify({ error: "Read it.", reason: "consent_required" }), {
      status: 403,
    });
    const invoke = async () => ({
      data: null,
      error: Object.assign(new Error("x"), { context: res }),
    });
    const e = (await askPool("f.x", "p", { invoke }).catch((x: PoolError) => x)) as PoolError;
    expect(e.offerOwnKey).toBe(false);
  });
  it("a network failure is a clear message", async () => {
    const invoke = async () => ({ data: null, error: new Error("fetch failed") });
    const e = (await askPool("f.x", "p", { invoke }).catch((x: PoolError) => x)) as PoolError;
    expect(e.reason).toBe("network");
  });
});

describe("runSteps", () => {
  const ok = (t: string) => ({ text: t, provider: "p", model: "m" });
  it("runs the prompts in order and collects the answers", async () => {
    const seen: number[] = [];
    const r = await runSteps("j", "f.x", ["a", "b", "c"], {
      ask: async (i, p) => (seen.push(i), ok(p.toUpperCase())),
    });
    expect(seen).toEqual([0, 1, 2]);
    expect(r).toEqual({ texts: ["A", "B", "C"], error: null, canceled: false });
  });
  it("stops at the first failure and keeps earlier answers", async () => {
    const r = await runSteps("j", "f.x", ["a", "b", "c"], {
      ask: async (i) => {
        if (i === 1) throw new PoolError("daily_limit", "Used up.");
        return ok("x");
      },
    });
    expect(r.texts).toEqual(["x"]);
    expect(r.error?.reason).toBe("daily_limit");
  });
  it("cancel stops before the next step and tells the server", async () => {
    let stop = false;
    const cancel = vi.fn(async () => "canceled");
    const r = await runSteps("j", "f.x", ["a", "b", "c"], {
      ask: async () => ((stop = true), ok("x")),
      isCanceled: () => stop,
      cancel,
    });
    expect(r.texts).toEqual(["x"]);
    expect(r.canceled).toBe(true);
    expect(cancel).toHaveBeenCalledWith("j");
  });
});
