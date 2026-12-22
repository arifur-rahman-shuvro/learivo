/**
 * POST /functions/v1/payments-webhook  (called by a payment provider, signed)
 * Closed until the secret PAYMENT_WEBHOOK_SECRET is set. Only the neutral "generic" adapter exists; a real
 * provider adapter is added after that provider is verified. Deploy with JWT verification OFF (the
 * provider has no Supabase login); the HMAC signature is the lock.
 */
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { genericAdapter, handleWebhook } from "./core.ts";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("POST only", { status: 405 });
  const out = await handleWebhook(
    { signature: req.headers.get("x-learivo-signature"), body: await req.text() },
    {
      secret: Deno.env.get("PAYMENT_WEBHOOK_SECRET") ?? null,
      adapter: genericAdapter,
      now: () => Date.now(),
      async apply(e) {
        const { data, error } = await db.rpc("payments_apply_event", {
          p_provider: genericAdapter.id,
          p_event_id: e.eventId,
          p_type: e.type,
          p_user: e.userId,
          p_plan_code: e.planCode,
          p_period_end: e.periodEnd,
          p_ref: e.ref,
        });
        if (error) throw error;
        return data as { outcome: string };
      },
    },
  );
  return new Response(JSON.stringify(out.body), {
    status: out.status,
    headers: { "Content-Type": "application/json" },
  });
});
