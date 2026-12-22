// @vitest-environment node
import { beforeEach, describe, expect, it, vi } from "vitest";

const rpc = vi.fn();
vi.mock("./supabase.ts", () => ({ supabase: { rpc: (...a: unknown[]) => rpc(...a) } }));

import { can, limitOf, loadEntitlements, type Entitlements } from "./entitlements.ts";

const e = (o: Record<string, number | boolean>): Entitlements => ({
  plan: { code: "free", name: "Free" },
  status: "free",
  period_end: null,
  cancel_at_period_end: false,
  source: null,
  entitlements: o,
});

beforeEach(() => rpc.mockReset());

describe("entitlements", () => {
  it("can() is true only for a granted yes/no feature", () => {
    expect(can(e({ a: true, b: false, n: 3 }), "a")).toBe(true);
    expect(can(e({ a: true, b: false, n: 3 }), "b")).toBe(false);
    expect(can(e({ n: 3 }), "n")).toBe(false);
    expect(can(e({}), "missing")).toBe(false);
    expect(can(null, "a")).toBe(false);
  });
  it("limitOf() reads numbers and defaults to 0", () => {
    expect(limitOf(e({ n: 3 }), "n")).toBe(3);
    expect(limitOf(e({ a: true }), "a")).toBe(0);
    expect(limitOf(null, "n")).toBe(0);
  });
  it("loadEntitlements() gives null when the server has no plans or the call fails", async () => {
    rpc.mockResolvedValueOnce({ data: null, error: new Error("function not found") });
    expect(await loadEntitlements()).toBeNull();
    rpc.mockResolvedValueOnce({ data: "x", error: null });
    expect(await loadEntitlements()).toBeNull();
    rpc.mockResolvedValueOnce({ data: e({ a: true }), error: null });
    expect((await loadEntitlements())?.plan?.name).toBe("Free");
  });
});
