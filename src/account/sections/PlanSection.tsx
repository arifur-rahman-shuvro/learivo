import type { Entitlements } from "../../core/entitlements.ts";
import type { PoolAllowance } from "../../modules/ai/pool.ts";

/** Shows the student's plan. Renders nothing when the server has no plans yet, so nothing changes until it does. */
export function PlanSection({
  plan,
  allowance,
}: {
  plan: Entitlements | null;
  allowance: PoolAllowance | null;
}) {
  if (!plan?.plan) return null;
  return (
    <section aria-labelledby="g-your-plan" className="flex flex-col gap-2">
      <h2 id="g-your-plan" className="m-0 px-1 text-sm font-semibold text-muted">
        Your plan
      </h2>
      <div className="lv-card px-4 py-3">
        <span className="block font-semibold">{plan.plan.name}</span>
        <span className="block text-sm text-muted">
          {allowance?.pool_open
            ? `Learivo AI: ${allowance.day.requests_used} of ${allowance.day.requests_limit} requests used today`
            : "Learivo AI is not open yet. You can connect your own AI account."}
        </span>
      </div>
    </section>
  );
}
