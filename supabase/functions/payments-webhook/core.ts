/**
 * Provider-neutral payment webhook logic (no network, no Deno), so it can be tested with a fake
 * provider. No real payment provider is connected: a provider is added later as an adapter, and only
 * after its terms, fees and payout to Bangladesh are verified. Closed by default: without a secret the
 * function answers 503 and does nothing.
 */

export const TOLERANCE_SECONDS = 300;

export type EventType =
  "activated" | "renewed" | "payment_failed" | "canceled" | "expired" | "refunded";
const TYPES: EventType[] = [
  "activated",
  "renewed",
  "payment_failed",
  "canceled",
  "expired",
  "refunded",
];

export interface ParsedEvent {
  eventId: string;
  type: EventType;
  userId: string;
  planCode: string | null;
  periodEnd: string | null; // ISO 8601
  ref: string | null;
}

export interface PaymentAdapter {
  id: string;
  /** Turns the provider's raw body into our event, or null when it is not a billing event we use. */
  parse(rawBody: string): ParsedEvent | null;
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** Our own neutral format. Used for tests and for a signed manual or sandbox feed. */
export const genericAdapter: PaymentAdapter = {
  id: "generic",
  parse(raw) {
    let d: Record<string, unknown>;
    try {
      d = JSON.parse(raw) as Record<string, unknown>;
    } catch {
      return null;
    }
    if (typeof d !== "object" || d === null) return null;
    const type = d.type as EventType;
    if (!TYPES.includes(type)) return null;
    if (typeof d.event_id !== "string" || d.event_id === "" || d.event_id.length > 200) return null;
    if (typeof d.user_id !== "string" || !UUID.test(d.user_id)) return null;
    const plan =
      typeof d.plan === "string" && /^[a-z][a-z0-9_-]{1,30}$/.test(d.plan) ? d.plan : null;
    const end =
      typeof d.period_end === "string" && !Number.isNaN(Date.parse(d.period_end))
        ? d.period_end
        : null;
    const ref = typeof d.ref === "string" ? d.ref.slice(0, 200) : null;
    return {
      eventId: d.event_id,
      type,
      userId: d.user_id.toLowerCase(),
      planCode: plan,
      periodEnd: end,
      ref,
    };
  },
};

const enc = new TextEncoder();
const hex = (b: ArrayBuffer) =>
  [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, "0")).join("");

export async function sign(secret: string, timestamp: string, body: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw",
    enc.encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  return hex(await crypto.subtle.sign("HMAC", key, enc.encode(`${timestamp}.${body}`)));
}

function safeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}

/** Header format: `t=<unix seconds>,v1=<hex hmac of "t.body">`. Old timestamps are refused (replay). */
export async function verify(
  secret: string,
  header: string | null,
  body: string,
  nowMs: number,
): Promise<boolean> {
  if (!header) return false;
  const parts = Object.fromEntries(
    header.split(",").map((p) => p.trim().split("=") as [string, string]),
  );
  const t = parts.t;
  const v1 = parts.v1;
  if (!t || !v1 || !/^\d{1,12}$/.test(t)) return false;
  if (Math.abs(nowMs / 1000 - Number(t)) > TOLERANCE_SECONDS) return false;
  return safeEqual(await sign(secret, t, body), v1.toLowerCase());
}

export interface Deps {
  secret: string | null;
  adapter: PaymentAdapter;
  apply(e: ParsedEvent): Promise<{ outcome: string }>;
  now(): number;
}

export async function handleWebhook(
  req: { signature: string | null; body: string },
  deps: Deps,
): Promise<{ status: number; body: Record<string, unknown> }> {
  if (!deps.secret) return { status: 503, body: { error: "Payments are not connected." } };
  if (req.body.length > 100_000) return { status: 413, body: { error: "Too large." } };
  if (!(await verify(deps.secret, req.signature, req.body, deps.now()))) {
    return { status: 401, body: { error: "Bad signature." } };
  }
  const ev = deps.adapter.parse(req.body);
  if (!ev) return { status: 200, body: { outcome: "ignored" } }; // not an event we use: do not make the provider retry
  try {
    const r = await deps.apply(ev);
    return { status: 200, body: { outcome: r.outcome } };
  } catch {
    return { status: 500, body: { error: "Could not record the event." } }; // the provider retries; the event id makes that safe
  }
}
