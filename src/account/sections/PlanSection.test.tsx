import { afterEach, describe, expect, it } from "vitest";
import { cleanup, render, screen } from "@testing-library/react";
import { PlanSection } from "./PlanSection.tsx";
import type { Entitlements } from "../../core/entitlements.ts";
import type { PoolAllowance } from "../../modules/ai/pool.ts";

afterEach(cleanup);
const plan: Entitlements = {
  plan: { code: "free", name: "Free" },
  status: "free",
  period_end: null,
  cancel_at_period_end: false,
  source: null,
  entitlements: {},
};
const allowance = (open: boolean): PoolAllowance => ({
  pool_open: open,
  consented: true,
  notice_version: "x",
  timezone: "Asia/Dhaka",
  day: { requests_used: 2, requests_limit: 3, tokens_used: 0, tokens_limit: 1 },
  month: { requests_used: 2, requests_limit: 60, tokens_used: 0, tokens_limit: 1 },
});

describe("PlanSection", () => {
  it("shows nothing when the server has no plans", () => {
    const { container } = render(<PlanSection plan={null} allowance={null} />);
    expect(container.innerHTML).toBe("");
  });
  it("says Learivo AI is not open while the pool is closed", () => {
    render(<PlanSection plan={plan} allowance={allowance(false)} />);
    expect(screen.getByText("Free")).toBeTruthy();
    expect(screen.getByText(/not open yet/)).toBeTruthy();
  });
  it("shows today's use when the pool is open", () => {
    render(<PlanSection plan={plan} allowance={allowance(true)} />);
    expect(screen.getByText("Learivo AI: 2 of 3 requests used today")).toBeTruthy();
  });
});
