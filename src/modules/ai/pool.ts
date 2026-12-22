import { supabase } from "../../core/supabase.ts";
import { AiError } from "./providers.ts";

/**
 * Path B: Learivo's own AI pool. Path A (the student's own key, see providers.ts) is unchanged and
 * never touches this file. The two paths are never mixed silently: when the pool says no, the app
 * shows the reason and the student chooses "use my own key" themselves.
 */

export interface PoolAllowance {
  pool_open: boolean;
  consented: boolean;
  notice_version: string;
  timezone: string;
  day: { requests_used: number; requests_limit: number; tokens_used: number; tokens_limit: number };
  month: {
    requests_used: number;
    requests_limit: number;
    tokens_used: number;
    tokens_limit: number;
  };
}

/** The pool is offered only when it is open AND the student has confirmed the notice. */
export const poolUsable = (a: PoolAllowance | null): boolean => !!a && a.pool_open && a.consented;

export async function loadAllowance(): Promise<PoolAllowance | null> {
  const { data, error } = await supabase.rpc("my_ai_allowance");
  if (error || !data) return null;
  return data as PoolAllowance;
}

export interface PoolReply {
  text: string;
  provider: string;
  model: string;
}

type Invoke = (
  name: string,
  opts: { body: Record<string, unknown> },
) => Promise<{ data: unknown; error: (Error & { context?: Response }) | null }>;

/** Reasons that mean "the pool will not answer": the student may then choose their own key. */
export const OFFER_OWN_KEY = new Set([
  "pool_closed",
  "pool_unavailable",
  "emergency_stop",
  "model_unavailable",
  "model_paused",
  "pool_full",
  "daily_limit",
  "monthly_limit",
  "no_allowance",
  "not_free",
  "unknown_limits",
  "feature_disabled",
  "timeout",
  "rate_limited",
  "error",
  "down",
]);

export class PoolError extends AiError {
  constructor(
    readonly reason: string,
    message: string,
  ) {
    super(reason === "daily_limit" || reason === "monthly_limit" ? "limit" : "other", message);
  }
  /** True when the app may show a "Use my own key instead" button (the student taps it; never automatic). */
  get offerOwnKey(): boolean {
    return OFFER_OWN_KEY.has(this.reason);
  }
}

export async function askPool(
  feature: string,
  prompt: string,
  opts: {
    maxTokens?: number;
    requestId?: string;
    invoke?: Invoke;
    job?: { id: string; step: number };
  } = {},
): Promise<PoolReply> {
  const invoke: Invoke =
    opts.invoke ?? ((n, o) => supabase.functions.invoke(n, o) as ReturnType<Invoke>);
  const { data, error } = await invoke("ai-request", {
    body: {
      request_id: opts.requestId ?? crypto.randomUUID(),
      feature,
      prompt,
      ...(opts.maxTokens ? { max_tokens: opts.maxTokens } : {}),
      ...(opts.job ? { job_id: opts.job.id, step: opts.job.step } : {}),
    },
  });
  if (!error) {
    const d = data as Partial<PoolReply> | null;
    if (d && typeof d.text === "string") return d as PoolReply;
    throw new PoolError("error", "Learivo AI sent an unreadable answer. Try again.");
  }
  let reason = "network";
  let message = "Could not reach Learivo AI. Check your internet and try again.";
  const res = error.context;
  if (res && typeof res.json === "function") {
    const b = (await res.json().catch(() => null)) as { error?: string; reason?: string } | null;
    if (b?.reason) reason = b.reason;
    if (b?.error) message = b.error;
  }
  throw new PoolError(reason, message);
}

export interface PoolJob {
  id: string;
  status: "pending" | "running" | "done" | "failed" | "canceled";
  total: number;
  cursor: number;
  cancel_requested: boolean;
  steps: { idx: number; status: string; text: string | null }[];
}

export async function createJob(feature: string, steps: number): Promise<string> {
  const { data, error } = await supabase.rpc("ai_job_create", {
    p_feature: feature,
    p_steps: steps,
  });
  if (error || typeof data !== "string") {
    const why = error?.message ?? "";
    const text =
      why === "job_active"
        ? "You already have a Learivo AI job running. Wait for it or cancel it."
        : "Learivo AI is not available right now.";
    throw new PoolError(why || "pool_unavailable", text);
  }
  return data;
}

export async function jobStatus(id: string): Promise<PoolJob | null> {
  const { data } = await supabase.rpc("ai_job_status", { p_job: id });
  return (data as PoolJob | null) ?? null;
}

export async function cancelJob(id: string): Promise<string> {
  const { data } = await supabase.rpc("ai_job_cancel", { p_job: id });
  return typeof data === "string" ? data : "not_found";
}

/**
 * Runs the prompts one after another, one request per step. Stops at the first failure, and as soon as
 * `isCanceled()` is true (then the server is told to cancel too). Returns the answers collected so far.
 */
export async function runSteps(
  jobId: string,
  feature: string,
  prompts: string[],
  hooks: {
    ask?: (step: number, prompt: string) => Promise<PoolReply>;
    cancel?: (id: string) => Promise<unknown>;
    isCanceled?: () => boolean;
    onStep?: (step: number, text: string) => void;
  } = {},
): Promise<{ texts: string[]; error: PoolError | null; canceled: boolean }> {
  const texts: string[] = [];
  const ask = hooks.ask ?? ((i, p) => askPoolStep(feature, p, jobId, i));
  const cancel = hooks.cancel ?? cancelJob;
  for (let i = 0; i < prompts.length; i++) {
    if (hooks.isCanceled?.()) {
      await cancel(jobId);
      return { texts, error: null, canceled: true };
    }
    try {
      const r = await ask(i, prompts[i]!);
      texts.push(r.text);
      hooks.onStep?.(i, r.text);
    } catch (e) {
      return {
        texts,
        error: e instanceof PoolError ? e : new PoolError("error", "Learivo AI failed."),
        canceled: false,
      };
    }
  }
  return { texts, error: null, canceled: false };
}

async function askPoolStep(
  feature: string,
  prompt: string,
  jobId: string,
  step: number,
): Promise<PoolReply> {
  return askPool(feature, prompt, { job: { id: jobId, step } });
}
