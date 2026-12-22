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
import { callOpenAiCompatible, handleAiRequest, type Candidate, type Deps } from "./core.ts";

const URL_BASE = Deno.env.get("SUPABASE_URL")!;
const db = createClient(URL_BASE, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, content-type, apikey",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const send = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS, "Content-Type": "application/json" },
  });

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
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: CORS });
  if (req.method !== "POST") return send(405, { error: "POST only." });
  const token = (req.headers.get("authorization") ?? "").replace(/^Bearer /i, "");
  const { data } = token ? await db.auth.getUser(token) : { data: { user: null } };
  const body = await req.json().catch(() => null);
  const out = await handleAiRequest(data.user?.id ?? null, body, deps(data.user?.id ?? ""));
  return send(out.status, out.body);
});
