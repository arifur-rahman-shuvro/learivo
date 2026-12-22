/**
 * Learivo AI pool: POST /functions/v1/ai-request  (signed-in students only)
 * Body: { request_id: uuid, feature: "qgen.create", prompt: string, max_tokens?: number,
 *         job_id?: uuid, step?: number }   (job_id and step: one step of a long task)
 *
 * The provider keys are Edge Function secrets named in the database registry; they are never sent to
 * a browser and never stored in a table. Until an administrator opens the pool and a provider's terms
 * are verified, every call is refused before any provider is contacted.
 */
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import {
  allowedOrigin,
  callOpenAiCompatible,
  handleAiRequest,
  readLimited,
  type Candidate,
  type Deps,
} from "./core.ts";

const URL_BASE = Deno.env.get("SUPABASE_URL")!;
const db = createClient(URL_BASE, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});

// Comma separated list in the secret ALLOWED_ORIGINS, for example "https://learivo.pages.dev,*.learivo.pages.dev".
const ORIGINS = (Deno.env.get("ALLOWED_ORIGINS") ?? "https://learivo.pages.dev,*.learivo.pages.dev")
  .split(",")
  .map((x) => x.trim())
  .filter(Boolean);
const headersFor = (req: Request) => {
  const o = allowedOrigin(req.headers.get("origin"), ORIGINS);
  return {
    ...(o ? { "Access-Control-Allow-Origin": o, Vary: "Origin" } : { Vary: "Origin" }),
    "Access-Control-Allow-Headers": "authorization, content-type, apikey",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Content-Type": "application/json",
  };
};
const send = (req: Request, status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: headersFor(req) });

const deps = (userId: string): Deps => ({
  async candidates(feature) {
    const { data } = await db.rpc("ai_pool_candidates", { p_feature: feature });
    return (data as Candidate[] | null) ?? [];
  },
  async reserve(feature, requestId, estTokens, modelId) {
    const { data, error } = await db.rpc("ai_reserve", {
      p_user: userId,
      p_request_id: requestId,
      p_feature: feature,
      p_est_tokens: estTokens,
      p_model: modelId,
    });
    if (error) return { ok: false, reason: "model_unavailable" };
    return data as { ok: boolean; state?: string; reason?: string | null };
  },
  async settle(a) {
    await db.rpc("ai_settle", {
      p_user: userId,
      p_request_id: a.requestId,
      p_status: a.status,
      p_tokens_in: a.tokensIn,
      p_tokens_out: a.tokensOut,
      p_provider: a.provider,
      p_model: a.model,
      p_ms: a.ms,
      p_retries: 0,
    });
  },
  async report(modelId, outcome, retryAfter) {
    await db.rpc("ai_model_report", {
      p_model: modelId,
      p_outcome: outcome,
      p_retry_after: retryAfter,
    });
  },
  async call(c, prompt, maxTokens, signal) {
    const key = Deno.env.get(c.secret_name);
    if (!key) throw new Error("no key");
    return callOpenAiCompatible(c, key, prompt, maxTokens, signal);
  },
  async beginStep(jobId, idx) {
    const { data, error } = await db.rpc("ai_job_begin_step", {
      p_user: userId,
      p_job: jobId,
      p_idx: idx,
    });
    if (error) return { ok: false, state: "error" };
    return data as { ok: boolean; state?: string };
  },
  async finishStep(jobId, idx, ok, text) {
    await db.rpc("ai_job_finish_step", {
      p_user: userId,
      p_job: jobId,
      p_idx: idx,
      p_ok: ok,
      p_text: text,
    });
  },
  now: () => Date.now(),
});

Deno.serve(async (req) => {
  if (req.method === "OPTIONS")
    return new Response(null, { status: 204, headers: headersFor(req) });
  if (req.method !== "POST") return send(req, 405, { error: "POST only." });
  const token = (req.headers.get("authorization") ?? "").replace(/^Bearer /i, "");
  if (!token) return send(req, 401, { error: "Sign in to use Learivo AI." });
  const raw = await readLimited(req);
  if (raw === null) return send(req, 413, { error: "That request is too big." });
  const { data } = await db.auth.getUser(token);
  let body: unknown = null;
  try {
    body = JSON.parse(raw);
  } catch {
    /* handled as a bad request */
  }
  const out = await handleAiRequest(data.user?.id ?? null, body, deps(data.user?.id ?? ""));
  return send(req, out.status, out.body);
});
