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
  opts: { maxTokens?: number; requestId?: string; invoke?: Invoke } = {},
): Promise<PoolReply> {
  const invoke: Invoke =
    opts.invoke ?? ((n, o) => supabase.functions.invoke(n, o) as ReturnType<Invoke>);
  const { data, error } = await invoke("ai-request", {
    body: {
      request_id: opts.requestId ?? crypto.randomUUID(),
      feature,
      prompt,
      ...(opts.maxTokens ? { max_tokens: opts.maxTokens } : {}),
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
