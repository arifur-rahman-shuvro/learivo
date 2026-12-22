/**
 * Learivo AI pool: the request logic (pure, no Deno or network calls of its own), so it can be tested
 * with a fake provider. index.ts wires it to Supabase and to the real provider.
 *
 * One call: check the request, pick a model, reserve the allowance (atomic, in the database), ask the
 * provider once, settle. The reservation is ALWAYS settled, even when the provider fails or throws.
 * A failed provider call never charges the student. There is no silent fallback to the student's own
 * key and no automatic second model: the app shows what happened and the student chooses.
 */

export const MAX_PROMPT_CHARS = 24_000;
export const MAX_OUT_TOKENS = 4_000;
export const DEFAULT_OUT_TOKENS = 2_000;
export const PROVIDER_TIMEOUT_MS = 45_000;
/** The largest request body read at all (24,000 characters can be 96,000 bytes in Bangla, plus the wrapper). */
export const MAX_BODY_BYTES = 120_000;

/**
 * Origins allowed to call the function from a browser: exact matches, plus `https://*.host` entries
 * written as `*.host` (for preview deployments). Anything else gets no CORS header, so a browser on
 * another site cannot read the answer. The login token is still required either way.
 */
export function allowedOrigin(origin: string | null, list: string[]): string | null {
  if (!origin) return null;
  for (const a of list) {
    if (a === origin) return origin;
    if (a.startsWith("*.")) {
      const host = a.slice(2);
      const m = /^https:\/\/([a-z0-9-]+)\.(.+)$/i.exec(origin);
      if (m && m[2]!.toLowerCase() === host.toLowerCase()) return origin;
    }
  }
  return null;
}

/** Reads a body but refuses to hold more than the cap. Returns null when it is too big. */
export async function readLimited(req: Request, max = MAX_BODY_BYTES): Promise<string | null> {
  const declared = Number(req.headers.get("content-length"));
  if (Number.isFinite(declared) && declared > max) return null;
  const reader = req.body?.getReader();
  if (!reader) return "";
  const chunks: Uint8Array[] = [];
  let total = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    total += value.byteLength;
    if (total > max) {
      await reader.cancel().catch(() => {});
      return null;
    }
    chunks.push(value);
  }
  const all = new Uint8Array(total);
  let off = 0;
  for (const c of chunks) {
    all.set(c, off);
    off += c.byteLength;
  }
  return new TextDecoder().decode(all);
}

export interface Candidate {
  model_id: string;
  model: string;
  provider: string;
  base_url: string;
  secret_name: string;
  context_tokens: number | null;
}

export interface ProviderReply {
  text: string;
  tokensIn: number | null;
  tokensOut: number | null;
}

export class ProviderFailure extends Error {
  constructor(
    readonly kind: "rate_limited" | "error" | "down" | "user_error",
    readonly retryAfter: number | null = null,
    message = "",
  ) {
    super(message);
  }
}

export interface Deps {
  candidates(feature: string): Promise<Candidate[]>;
  reserve(
    feature: string,
    requestId: string,
    estTokens: number,
    modelId: string,
  ): Promise<{ ok: boolean; state?: string; reason?: string | null }>;
  settle(args: {
    requestId: string;
    status: "ok" | "provider_error" | "user_error";
    tokensIn: number | null;
    tokensOut: number | null;
    provider: string;
    model: string;
    ms: number;
  }): Promise<void>;
  report(
    modelId: string,
    outcome: "ok" | "rate_limited" | "error" | "down",
    retryAfter: number | null,
  ): Promise<void>;
  call(
    c: Candidate,
    prompt: string,
    maxTokens: number,
    signal: AbortSignal,
  ): Promise<ProviderReply>;
  /** Long tasks only: take step `idx` of the student's job (in order, one at a time). */
  beginStep(jobId: string, idx: number): Promise<{ ok: boolean; state?: string }>;
  finishStep(jobId: string, idx: number, ok: boolean, text: string | null): Promise<void>;
  now(): number;
}

export interface Outcome {
  status: number;
  body: Record<string, unknown>;
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** A rough token estimate that errs high, so the reservation never under-counts. */
export function estimateTokens(prompt: string, maxOut: number): number {
  return Math.ceil(prompt.length / 3) + maxOut;
}

const REFUSALS: Record<string, [number, string]> = {
  pool_closed: [503, "Learivo AI is not open yet. You can use your own AI key instead."],
  emergency_stop: [503, "Learivo AI is paused right now. You can use your own AI key instead."],
  consent_required: [403, "Please read and confirm the Learivo AI notice first."],
  feature_disabled: [503, "This AI feature is not available yet."],
  too_large: [413, "That request is too big. Ask for fewer questions."],
  model_unavailable: [503, "Learivo AI is busy. Try again later, or use your own AI key."],
  model_paused: [503, "Learivo AI is resting for a moment. Try again shortly."],
  not_free: [503, "Learivo AI is not available right now."],
  unknown_limits: [503, "Learivo AI is not available right now."],
  no_allowance: [403, "Your plan has no Learivo AI allowance."],
  daily_limit: [
    429,
    "You have used today's Learivo AI allowance. It resets at midnight (Bangladesh time).",
  ],
  monthly_limit: [429, "You have used this month's Learivo AI allowance."],
  too_many_attempts: [429, "Too many requests in a row. Wait a while and try again."],
  busy: [429, "You already have Learivo AI requests running. Wait for them to finish."],
  pool_full: [503, "Learivo AI is full for now. Try again later, or use your own AI key."],
};

export function validate(input: unknown):
  | {
      ok: true;
      requestId: string;
      feature: string;
      prompt: string;
      maxOut: number;
      job: { id: string; step: number } | null;
    }
  | { ok: false; error: string } {
  if (typeof input !== "object" || input === null) return { ok: false, error: "Bad request." };
  const b = input as Record<string, unknown>;
  if (typeof b.request_id !== "string" || !UUID.test(b.request_id))
    return { ok: false, error: "Bad request id." };
  if (typeof b.feature !== "string" || !/^[a-z][a-z0-9_.]{1,40}$/.test(b.feature))
    return { ok: false, error: "Bad feature." };
  if (typeof b.prompt !== "string" || b.prompt.trim() === "")
    return { ok: false, error: "Empty prompt." };
  if (b.prompt.length > MAX_PROMPT_CHARS)
    return { ok: false, error: "That request is too big. Ask for fewer questions." };
  let maxOut = DEFAULT_OUT_TOKENS;
  if (b.max_tokens !== undefined) {
    if (!Number.isInteger(b.max_tokens) || (b.max_tokens as number) < 1)
      return { ok: false, error: "Bad max_tokens." };
    maxOut = Math.min(b.max_tokens as number, MAX_OUT_TOKENS);
  }
  let job: { id: string; step: number } | null = null;
  if (b.job_id !== undefined || b.step !== undefined) {
    if (typeof b.job_id !== "string" || !UUID.test(b.job_id))
      return { ok: false, error: "Bad job id." };
    if (!Number.isInteger(b.step) || (b.step as number) < 0 || (b.step as number) > 199)
      return { ok: false, error: "Bad step." };
    job = { id: b.job_id.toLowerCase(), step: b.step as number };
  }
  return {
    ok: true,
    requestId: b.request_id.toLowerCase(),
    feature: b.feature,
    prompt: b.prompt,
    maxOut,
    job,
  };
}

export async function handleAiRequest(
  userId: string | null,
  input: unknown,
  deps: Deps,
): Promise<Outcome> {
  if (!userId) return { status: 401, body: { error: "Sign in to use Learivo AI." } };
  const v = validate(input);
  if (!v.ok) return { status: 400, body: { error: v.error } };

  const list = await deps.candidates(v.feature);
  const pick = list[0];
  if (!pick) {
    return { status: 503, body: { error: REFUSALS.pool_closed![1], reason: "pool_unavailable" } };
  }

  if (v.job) {
    const b = await deps.beginStep(v.job.id, v.job.step);
    if (!b.ok)
      return {
        status: 409,
        body: {
          error: "This step cannot run now (cancelled, finished or out of order).",
          reason: `job_${b.state ?? "state"}`,
        },
      };
  }
  const endStep = async (ok: boolean, text: string | null) => {
    if (v.job) await deps.finishStep(v.job.id, v.job.step, ok, text).catch(() => {});
  };

  const est = estimateTokens(v.prompt, v.maxOut);
  const r = await deps.reserve(v.feature, v.requestId, est, pick.model_id);
  if (!r.ok) {
    await endStep(false, null);
    if (r.state === "in_progress")
      return {
        status: 409,
        body: { error: "This request is already running.", reason: "in_progress" },
      };
    if (r.state === "already_done")
      return {
        status: 409,
        body: { error: "This request was already answered.", reason: "already_done" },
      };
    const hit = REFUSALS[r.reason ?? ""] ?? [503, "Learivo AI is not available right now."];
    return { status: hit[0], body: { error: hit[1], reason: r.reason ?? r.state ?? "refused" } };
  }

  // From here on the reservation exists: it is settled on every path.
  const started = deps.now();
  const ctl = new AbortController();
  const timer = setTimeout(() => ctl.abort(), PROVIDER_TIMEOUT_MS);
  try {
    const reply = await deps.call(pick, v.prompt, v.maxOut, ctl.signal);
    await deps.settle({
      requestId: v.requestId,
      status: "ok",
      tokensIn: reply.tokensIn,
      tokensOut: reply.tokensOut,
      provider: pick.provider,
      model: pick.model,
      ms: deps.now() - started,
    });
    await deps.report(pick.model_id, "ok", null).catch(() => {});
    await endStep(true, reply.text);
    return { status: 200, body: { text: reply.text, provider: pick.provider, model: pick.model } };
  } catch (e) {
    const timedOut = ctl.signal.aborted;
    const kind = e instanceof ProviderFailure ? e.kind : "error";
    const status = kind === "user_error" ? "user_error" : "provider_error";
    await deps
      .settle({
        requestId: v.requestId,
        status,
        tokensIn: null,
        tokensOut: null,
        provider: pick.provider,
        model: pick.model,
        ms: deps.now() - started,
      })
      .catch(() => {});
    await endStep(false, null);
    if (kind !== "user_error") {
      const outcome = timedOut ? "error" : (kind as "rate_limited" | "error" | "down");
      await deps
        .report(pick.model_id, outcome, e instanceof ProviderFailure ? e.retryAfter : null)
        .catch(() => {});
    }
    if (kind === "user_error") {
      return {
        status: 422,
        body: {
          error: "The AI could not answer that request. Try rewording it.",
          reason: "user_error",
        },
      };
    }
    return {
      status: 502,
      body: {
        error:
          "Learivo AI could not answer. You were not charged. Try again, or use your own AI key.",
        reason: timedOut ? "timeout" : kind,
      },
    };
  } finally {
    clearTimeout(timer);
  }
}

/** One OpenAI-compatible chat call (Groq, Cerebras and OpenRouter all speak it). The key never leaves the server. */
export async function callOpenAiCompatible(
  c: Candidate,
  key: string,
  prompt: string,
  maxTokens: number,
  signal: AbortSignal,
  fetchImpl: typeof fetch = fetch,
): Promise<ProviderReply> {
  let res: Response;
  try {
    res = await fetchImpl(`${c.base_url.replace(/\/+$/, "")}/chat/completions`, {
      method: "POST",
      signal,
      headers: { "content-type": "application/json", authorization: `Bearer ${key}` },
      body: JSON.stringify({
        model: c.model,
        max_tokens: maxTokens,
        messages: [{ role: "user", content: prompt }],
      }),
    });
  } catch {
    throw new ProviderFailure("error");
  }
  if (res.status === 429) {
    const ra = Number(res.headers.get("retry-after"));
    throw new ProviderFailure("rate_limited", Number.isFinite(ra) && ra > 0 ? ra : null);
  }
  if (res.status === 401 || res.status === 403) throw new ProviderFailure("down");
  if (res.status === 400 || res.status === 422) throw new ProviderFailure("user_error");
  if (!res.ok) throw new ProviderFailure("error");
  const body = (await res.json().catch(() => null)) as {
    choices?: { message?: { content?: unknown } }[];
    usage?: { prompt_tokens?: unknown; completion_tokens?: unknown };
  } | null;
  const text = body?.choices?.[0]?.message?.content;
  if (typeof text !== "string" || text === "") throw new ProviderFailure("error");
  const n = (x: unknown) =>
    typeof x === "number" && Number.isFinite(x) && x >= 0 ? Math.floor(x) : null;
  return {
    text,
    tokensIn: n(body?.usage?.prompt_tokens),
    tokensOut: n(body?.usage?.completion_tokens),
  };
}
