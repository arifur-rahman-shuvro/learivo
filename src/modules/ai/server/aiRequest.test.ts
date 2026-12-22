// @vitest-environment node
import { describe, expect, it } from "vitest";
import {
  callOpenAiCompatible,
  estimateTokens,
  handleAiRequest,
  MAX_PROMPT_CHARS,
  ProviderFailure,
  validate,
  allowedOrigin,
  readLimited,
  MAX_BODY_BYTES,
  type Candidate,
  type Deps,
} from "../../../../supabase/functions/ai-request/core.ts";

const RID = "11111111-1111-4111-8111-111111111111";
const cand: Candidate = {
  model_id: "m1",
  model: "fake-1",
  provider: "fake",
  base_url: "https://x.test/v1",
  secret_name: "K",
  context_tokens: 8000,
};

function fake(over: Partial<Deps> = {}) {
  const log: string[] = [];
  const deps: Deps = {
    candidates: async () => [cand],
    reserve: async () => ({ ok: true }),
    settle: async (a) => void log.push(`settle:${a.status}:${a.tokensIn}:${a.tokensOut}`),
    report: async (_m, o) => void log.push(`report:${o}`),
    call: async () => ({ text: "hello", tokensIn: 10, tokensOut: 5 }),
    beginStep: async () => ({ ok: true }),
    finishStep: async (_j, i, ok) => void log.push(`step:${i}:${ok}`),
    now: () => 0,
    ...over,
  };
  return { deps, log };
}
const body = { request_id: RID, feature: "qgen.create", prompt: "Make 3 questions" };

describe("validate", () => {
  it("accepts a good request and caps max_tokens", () => {
    const v = validate({ ...body, max_tokens: 999999 });
    expect(v.ok && v.maxOut).toBe(4000);
  });
  it.each([
    [null],
    [{}],
    [{ ...body, request_id: "nope" }],
    [{ ...body, feature: "BAD" }],
    [{ ...body, prompt: "  " }],
    [{ ...body, prompt: "x".repeat(MAX_PROMPT_CHARS + 1) }],
    [{ ...body, max_tokens: 0 }],
    [{ ...body, max_tokens: 1.5 }],
  ])("rejects %j", (b) => expect(validate(b).ok).toBe(false));
  it("estimates high", () => expect(estimateTokens("abc", 100)).toBe(101));
});

describe("handleAiRequest", () => {
  it("needs a signed-in user", async () => {
    expect((await handleAiRequest(null, body, fake().deps)).status).toBe(401);
  });
  it("answers and settles ok with the provider's token counts", async () => {
    const { deps, log } = fake();
    const r = await handleAiRequest("u", body, deps);
    expect(r.status).toBe(200);
    expect(r.body.text).toBe("hello");
    expect(log).toEqual(["settle:ok:10:5", "report:ok"]);
  });
  it("never contacts a provider when the pool has no candidate", async () => {
    let called = false;
    const { deps } = fake({
      candidates: async () => [],
      call: async () => ((called = true), { text: "x", tokensIn: 1, tokensOut: 1 }),
    });
    const r = await handleAiRequest("u", body, deps);
    expect(r.status).toBe(503);
    expect(called).toBe(false);
  });
  it.each([
    ["pool_closed", 503],
    ["consent_required", 403],
    ["daily_limit", 429],
    ["monthly_limit", 429],
    ["busy", 429],
    ["too_large", 413],
    ["no_allowance", 403],
    ["pool_full", 503],
  ])("a refusal (%s) maps to %i and skips the provider", async (reason, status) => {
    let called = false;
    const { deps, log } = fake({
      reserve: async () => ({ ok: false, reason }),
      call: async () => ((called = true), { text: "x", tokensIn: 1, tokensOut: 1 }),
    });
    const r = await handleAiRequest("u", body, deps);
    expect(r.status).toBe(status);
    expect(r.body.reason).toBe(reason);
    expect(called).toBe(false);
    expect(log).toEqual([]);
  });
  it("a repeated request id is a 409, not a second call", async () => {
    const { deps } = fake({ reserve: async () => ({ ok: false, state: "in_progress" }) });
    expect((await handleAiRequest("u", body, deps)).status).toBe(409);
    const d2 = fake({ reserve: async () => ({ ok: false, state: "already_done" }) }).deps;
    expect((await handleAiRequest("u", body, d2)).status).toBe(409);
  });
  it("a rate-limited provider is a 502, settles as a provider error and rests the model", async () => {
    const { deps, log } = fake({
      call: async () => {
        throw new ProviderFailure("rate_limited", 42);
      },
    });
    const r = await handleAiRequest("u", body, deps);
    expect(r.status).toBe(502);
    expect(r.body.reason).toBe("rate_limited");
    expect(log).toEqual(["settle:provider_error:null:null", "report:rate_limited"]);
  });
  it("a crash inside the provider call still settles the reservation", async () => {
    const { deps, log } = fake({
      call: async () => {
        throw new Error("boom");
      },
    });
    const r = await handleAiRequest("u", body, deps);
    expect(r.status).toBe(502);
    expect(log[0]).toBe("settle:provider_error:null:null");
  });
  it("a bad prompt (user error) is 422 and does not rest the model", async () => {
    const { deps, log } = fake({
      call: async () => {
        throw new ProviderFailure("user_error");
      },
    });
    const r = await handleAiRequest("u", body, deps);
    expect(r.status).toBe(422);
    expect(log).toEqual(["settle:user_error:null:null"]);
  });
  it("a slow provider is cut off by the timeout and settled", async () => {
    const { deps, log } = fake({
      call: (_c, _p, _m, signal) =>
        new Promise((_, rej) => signal.addEventListener("abort", () => rej(new Error("aborted")))),
    });
    const real = globalThis.setTimeout;
    globalThis.setTimeout = ((fn: () => void) => real(fn, 5)) as unknown as typeof setTimeout;
    try {
      const r = await handleAiRequest("u", body, deps);
      expect(r.body.reason).toBe("timeout");
      expect(log[0]).toBe("settle:provider_error:null:null");
    } finally {
      globalThis.setTimeout = real;
    }
  });
  it("a failing settle on the error path does not hide the answer to the student", async () => {
    const { deps } = fake({
      call: async () => {
        throw new ProviderFailure("error");
      },
      settle: async () => {
        throw new Error("db down");
      },
    });
    expect((await handleAiRequest("u", body, deps)).status).toBe(502);
  });
});

describe("job steps", () => {
  const JOB = "22222222-2222-4222-8222-222222222222";
  const jb = { ...body, job_id: JOB, step: 2 };
  it("validates job fields together", () => {
    expect(validate({ ...body, job_id: JOB }).ok).toBe(false);
    expect(validate({ ...body, step: 1 }).ok).toBe(false);
    expect(validate({ ...jb, step: -1 }).ok).toBe(false);
    expect(validate({ ...jb, step: 200 }).ok).toBe(false);
    expect(validate(jb).ok).toBe(true);
  });
  it("a successful step is recorded with the answer", async () => {
    const { deps, log } = fake();
    expect((await handleAiRequest("u", jb, deps)).status).toBe(200);
    expect(log).toContain("step:2:true");
  });
  it("a cancelled or out-of-order step never reaches the provider or the quota", async () => {
    let reserved = false;
    let called = false;
    const { deps } = fake({
      beginStep: async () => ({ ok: false, state: "canceled" }),
      reserve: async () => ((reserved = true), { ok: true }),
      call: async () => ((called = true), { text: "x", tokensIn: 1, tokensOut: 1 }),
    });
    const r = await handleAiRequest("u", jb, deps);
    expect(r.status).toBe(409);
    expect(r.body.reason).toBe("job_canceled");
    expect([reserved, called]).toEqual([false, false]);
  });
  it("a refused reservation or a failed provider call fails the step", async () => {
    const a = fake({ reserve: async () => ({ ok: false, reason: "daily_limit" }) });
    await handleAiRequest("u", jb, a.deps);
    expect(a.log).toContain("step:2:false");
    const b = fake({
      call: async () => {
        throw new ProviderFailure("error");
      },
    });
    await handleAiRequest("u", jb, b.deps);
    expect(b.log).toContain("step:2:false");
  });
});

describe("callOpenAiCompatible", () => {
  const ctl = () => new AbortController().signal;
  const reply = (status: number, json: unknown, headers: Record<string, string> = {}) =>
    (async () =>
      new Response(JSON.stringify(json), { status, headers })) as unknown as typeof fetch;

  it("sends the key only in the Authorization header and reads text and usage", async () => {
    let seen: { url: string; init: RequestInit } | undefined;
    const f = (async (url: string, init: RequestInit) => {
      seen = { url, init };
      return new Response(
        JSON.stringify({
          choices: [{ message: { content: "hi" } }],
          usage: { prompt_tokens: 7, completion_tokens: 3 },
        }),
      );
    }) as unknown as typeof fetch;
    const r = await callOpenAiCompatible(cand, "SECRET", "p", 50, ctl(), f);
    expect(r).toEqual({ text: "hi", tokensIn: 7, tokensOut: 3 });
    expect(seen!.url).toBe("https://x.test/v1/chat/completions");
    expect((seen!.init.headers as Record<string, string>).authorization).toBe("Bearer SECRET");
    expect(String(seen!.init.body)).not.toContain("SECRET");
  });
  it("maps 429 (with retry-after), auth, bad request, 5xx and empty replies", async () => {
    const run = (f: typeof fetch) =>
      callOpenAiCompatible(cand, "k", "p", 5, ctl(), f).catch((e: ProviderFailure) => e);
    const a = await run(reply(429, {}, { "retry-after": "17" }));
    expect([(a as ProviderFailure).kind, (a as ProviderFailure).retryAfter]).toEqual([
      "rate_limited",
      17,
    ]);
    expect(((await run(reply(401, {}))) as ProviderFailure).kind).toBe("down");
    expect(((await run(reply(400, {}))) as ProviderFailure).kind).toBe("user_error");
    expect(((await run(reply(503, {}))) as ProviderFailure).kind).toBe("error");
    expect(((await run(reply(200, { choices: [] }))) as ProviderFailure).kind).toBe("error");
    const net = (async () => {
      throw new TypeError("fetch failed");
    }) as unknown as typeof fetch;
    expect(((await run(net)) as ProviderFailure).kind).toBe("error");
  });
  it("does not put the key into errors", async () => {
    const e = await callOpenAiCompatible(
      cand,
      "SECRET",
      "p",
      5,
      ctl(),
      reply(500, { error: "SECRET" }),
    ).catch((x: Error) => x);
    expect(String((e as Error).message)).not.toContain("SECRET");
  });
});

describe("hardening", () => {
  it("never copies the prompt or the provider's error text into the answer, the settlement or the report", async () => {
    const SECRET_PROMPT = "my private anatomy notes 12345";
    const seen: string[] = [];
    const { deps } = fake({
      call: async () => {
        throw new Error(`provider said: ${SECRET_PROMPT} sk-live-abcdef`);
      },
      settle: async (a) => void seen.push(JSON.stringify(a)),
      report: async (m, o, r) => void seen.push(JSON.stringify([m, o, r])),
    });
    const r = await handleAiRequest("u", { ...body, prompt: SECRET_PROMPT }, deps);
    const all = JSON.stringify(r) + seen.join("");
    expect(all).not.toContain(SECRET_PROMPT);
    expect(all).not.toContain("sk-live");
    expect(all).not.toContain("provider said");
  });
  it("never lets the provider's reply text decide the status or reason", async () => {
    const { deps } = fake({
      call: async () => ({ text: "x".repeat(10), tokensIn: -5, tokensOut: Number.NaN }),
    });
    const r = await handleAiRequest("u", body, deps);
    expect(r.status).toBe(200);
  });
  it("only the listed origins get a CORS header", () => {
    const list = ["https://learivo.pages.dev", "*.learivo.pages.dev"];
    expect(allowedOrigin("https://learivo.pages.dev", list)).toBe("https://learivo.pages.dev");
    expect(allowedOrigin("https://abc123.learivo.pages.dev", list)).toBe(
      "https://abc123.learivo.pages.dev",
    );
    expect(allowedOrigin("https://evil.example", list)).toBeNull();
    expect(allowedOrigin("https://learivo.pages.dev.evil.example", list)).toBeNull();
    expect(allowedOrigin("https://evil.com/.learivo.pages.dev", list)).toBeNull();
    expect(allowedOrigin("http://abc.learivo.pages.dev", list)).toBeNull();
    expect(allowedOrigin("https://a.b.learivo.pages.dev", list)).toBeNull();
    expect(allowedOrigin(null, list)).toBeNull();
  });
  it("a body over the cap is refused, by header or by size, without reading it all", async () => {
    const big = "x".repeat(MAX_BODY_BYTES + 10);
    expect(
      await readLimited(new Request("https://x.test", { method: "POST", body: big })),
    ).toBeNull();
    const liar = new Request("https://x.test", {
      method: "POST",
      body: "{}",
      headers: { "content-length": String(MAX_BODY_BYTES + 1) },
    });
    expect(await readLimited(liar)).toBeNull();
    expect(
      await readLimited(new Request("https://x.test", { method: "POST", body: '{"a":1}' })),
    ).toBe('{"a":1}');
    expect(
      await readLimited(new Request("https://x.test", { method: "POST", body: "বাংলা" })),
    ).toBe("বাংলা");
  });
});
