import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";

const rpc = vi.fn();
vi.mock("../../core/supabase.ts", () => ({ supabase: { rpc: (...a: unknown[]) => rpc(...a) } }));

import { AdminPanel } from "./AdminPanel.tsx";
import { can, friendly, wholeOrNull } from "./adminApi.ts";

const status = {
  pool_enabled: false,
  emergency_stop: false,
  free_only: true,
  providers: [
    {
      code: "groq",
      enabled: false,
      eligible: false,
      commercial_ok: false,
      human_review: false,
      trains_on_data: false,
      terms_verified_at: null,
      terms_url: null,
    },
  ],
  models: [],
  requests_today: 0,
  failed_today: 0,
};

beforeEach(() => {
  rpc.mockReset();
  rpc.mockImplementation(async (fn: string) => {
    if (fn === "admin_ai_status") return { data: status, error: null };
    if (fn === "admin_audit_recent") return { data: [], error: null };
    if (fn === "admin_student_by_email")
      return { data: "00000000-0000-4000-8000-000000000009", error: null };
    return { data: null, error: null };
  });
});
afterEach(cleanup);

describe("admin helpers", () => {
  it("roles", () => {
    expect(can.decide("owner")).toBe(true);
    expect(can.decide("admin")).toBe(false);
    expect(can.openPool("admin")).toBe(false);
    expect(can.editTerms("admin")).toBe(true);
    expect(can.editTerms("support")).toBe(false);
    expect(can.pilot("support")).toBe(false);
    expect(can.stop()).toBe(true);
  });
  it("numbers", () => {
    expect(wholeOrNull("")).toBeNull();
    expect(wholeOrNull(" 12 ")).toBe(12);
    expect(wholeOrNull("-1")).toBe("bad");
    expect(wholeOrNull("1.5")).toBe("bad");
  });
  it("friendly messages never show raw database text", () => {
    expect(friendly("permission denied", "42501")).toMatch(/not allowed/);
    expect(friendly('violates check constraint "provider_eligibility_policy"', "23514")).toMatch(
      /terms/,
    );
    expect(friendly("some internal sql error")).toBe("That did not work. Try again.");
  });
});

describe("AdminPanel", () => {
  it("shows the status and the owner's controls", async () => {
    render(<AdminPanel role="owner" />);
    await screen.findByText(/Pool:/);
    expect(screen.getByText("closed")).toBeTruthy();
    expect(screen.getByRole("button", { name: "Open the pool" })).toBeTruthy();
    expect(screen.getByText("Free plan allowance")).toBeTruthy();
  });
  it("hides what a support person may not do", async () => {
    render(<AdminPanel role="support" />);
    await screen.findByText(/Pool:/);
    expect(screen.queryByRole("button", { name: "Open the pool" })).toBeNull();
    expect(screen.queryByText("Provider terms")).toBeNull();
    expect(screen.queryByText("Pilot students")).toBeNull();
    expect(screen.getByRole("button", { name: "Emergency stop" })).toBeTruthy();
  });
  it("a risky action needs a second tap and is sent once", async () => {
    render(<AdminPanel role="owner" />);
    fireEvent.click(await screen.findByRole("button", { name: "Open the pool" }));
    expect(rpc.mock.calls.some((c) => c[0] === "admin_pool_set")).toBe(false);
    fireEvent.click(screen.getByRole("button", { name: "Yes, open the pool" }));
    await waitFor(() => expect(rpc).toHaveBeenCalledWith("admin_pool_set", { p_open: true }));
    expect(rpc.mock.calls.filter((c) => c[0] === "admin_pool_set")).toHaveLength(1);
    await screen.findByText("Pool opened.");
  });
  it("shows the server's refusal in plain words", async () => {
    rpc.mockImplementation(async (fn: string) =>
      fn === "admin_pool_set"
        ? {
            data: null,
            error: { message: "no eligible provider with an enabled model", code: "22023" },
          }
        : fn === "admin_ai_status"
          ? { data: status, error: null }
          : { data: [], error: null },
    );
    render(<AdminPanel role="owner" />);
    fireEvent.click(await screen.findByRole("button", { name: "Open the pool" }));
    fireEvent.click(screen.getByRole("button", { name: "Yes, open the pool" }));
    await screen.findByText("no eligible provider with an enabled model");
  });
  it("a pilot grant looks the student up by email first", async () => {
    render(<AdminPanel role="admin" />);
    fireEvent.change(await screen.findByLabelText("Student email (exact)"), {
      target: { value: "s@example.test" },
    });
    fireEvent.click(screen.getByRole("button", { name: "Give allowance" }));
    await waitFor(() =>
      expect(rpc).toHaveBeenCalledWith("admin_pilot_grant", {
        p_user: "00000000-0000-4000-8000-000000000009",
        p_daily_requests: 5,
        p_days: 14,
      }),
    );
  });
  it("rejects a non-numeric limit before calling the server", async () => {
    render(<AdminPanel role="admin" />);
    fireEvent.change(await screen.findByLabelText("Requests per minute"), {
      target: { value: "ten" },
    });
    fireEvent.click(screen.getByRole("button", { name: "Save model" }));
    await screen.findByText("Limits must be whole numbers.");
    expect(rpc.mock.calls.some((c) => c[0] === "admin_model_set")).toBe(false);
  });
});
