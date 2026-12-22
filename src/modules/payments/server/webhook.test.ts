// @vitest-environment node
import { describe, expect, it, vi } from "vitest";
import {
  genericAdapter,
  handleWebhook,
  sign,
  TOLERANCE_SECONDS,
  verify,
  type Deps,
} from "../../../../supabase/functions/payments-webhook/core.ts";

const SECRET = "test-secret";
const NOW = 1_800_000_000_000;
const U = "0b000000-0000-4000-8000-000000000001";
const body = JSON.stringify({
  event_id: "evt_1",
  type: "activated",
  user_id: U,
  plan: "plus",
  period_end: "2027-01-31T00:00:00Z",
  ref: "r1",
});
const header = async (b: string, t = Math.floor(NOW / 1000), s = SECRET) =>
  `t=${t},v1=${await sign(s, String(t), b)}`;

function deps(over: Partial<Deps> = {}) {
  const applied: unknown[] = [];
  const d: Deps = {
    secret: SECRET,
    adapter: genericAdapter,
    apply: async (e) => (applied.push(e), { outcome: "started" }),
    now: () => NOW,
    ...over,
  };
  return { d, applied };
}

describe("verify", () => {
  it("accepts a correct signature", async () =>
    expect(await verify(SECRET, await header(body), body, NOW)).toBe(true));
  it("rejects a wrong secret, a changed body, a missing or broken header", async () => {
    expect(await verify(SECRET, await header(body, undefined, "other"), body, NOW)).toBe(false);
    expect(await verify(SECRET, await header(body), body + " ", NOW)).toBe(false);
    expect(await verify(SECRET, null, body, NOW)).toBe(false);
    expect(await verify(SECRET, "garbage", body, NOW)).toBe(false);
    expect(await verify(SECRET, "t=abc,v1=00", body, NOW)).toBe(false);
  });
  it("rejects a replay outside the tolerance, both too old and too new", async () => {
    const old = Math.floor(NOW / 1000) - TOLERANCE_SECONDS - 1;
    expect(await verify(SECRET, await header(body, old), body, NOW)).toBe(false);
    const future = Math.floor(NOW / 1000) + TOLERANCE_SECONDS + 1;
    expect(await verify(SECRET, await header(body, future), body, NOW)).toBe(false);
    expect(await verify(SECRET, await header(body, old + 10), body, NOW)).toBe(true);
  });
});

describe("genericAdapter", () => {
  it("reads a good event", () => {
    expect(genericAdapter.parse(body)).toMatchObject({
      eventId: "evt_1",
      type: "activated",
      userId: U,
      planCode: "plus",
    });
  });
  it.each([
    ["not json"],
    ["null"],
    ["[]"],
    [JSON.stringify({ type: "activated", user_id: U })],
    [JSON.stringify({ event_id: "e", type: "bogus", user_id: U })],
    [JSON.stringify({ event_id: "e", type: "activated", user_id: "nope" })],
  ])("ignores %s", (raw) => expect(genericAdapter.parse(raw)).toBeNull());
  it("drops a bad plan code or date instead of trusting it", () => {
    const e = genericAdapter.parse(
      JSON.stringify({
        event_id: "e",
        type: "activated",
        user_id: U,
        plan: "A B",
        period_end: "x",
      }),
    );
    expect(e?.planCode).toBeNull();
    expect(e?.periodEnd).toBeNull();
  });
});

describe("handleWebhook", () => {
  it("is closed without a secret and applies nothing", async () => {
    const { d, applied } = deps({ secret: null });
    expect((await handleWebhook({ signature: await header(body), body }, d)).status).toBe(503);
    expect(applied).toEqual([]);
  });
  it("refuses a bad signature and applies nothing", async () => {
    const { d, applied } = deps();
    expect((await handleWebhook({ signature: "t=1,v1=00", body }, d)).status).toBe(401);
    expect(applied).toEqual([]);
  });
  it("applies a signed event", async () => {
    const { d, applied } = deps();
    const r = await handleWebhook({ signature: await header(body), body }, d);
    expect(r).toEqual({ status: 200, body: { outcome: "started" } });
    expect(applied).toHaveLength(1);
  });
  it("answers 200 and ignores a signed body that is not a billing event", async () => {
    const b = JSON.stringify({ type: "something.else" });
    const { d, applied } = deps();
    const r = await handleWebhook({ signature: await header(b), body: b }, d);
    expect(r.status).toBe(200);
    expect(r.body.outcome).toBe("ignored");
    expect(applied).toEqual([]);
  });
  it("answers 500 when recording fails, so the provider retries", async () => {
    const { d } = deps({ apply: vi.fn().mockRejectedValue(new Error("db")) });
    expect((await handleWebhook({ signature: await header(body), body }, d)).status).toBe(500);
  });
  it("refuses a huge body before doing any work", async () => {
    const big = "x".repeat(100_001);
    expect(
      (await handleWebhook({ signature: await header(big), body: big }, deps().d)).status,
    ).toBe(413);
  });
});
