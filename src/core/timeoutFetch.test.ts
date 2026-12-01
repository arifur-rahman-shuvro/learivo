import { afterEach, describe, expect, it, vi } from "vitest";
import { timeoutFetch } from "./timeoutFetch.ts";

afterEach(() => vi.useRealTimers());

const hang: typeof fetch = (_i, init) =>
  new Promise((_res, rej) => {
    init?.signal?.addEventListener("abort", () => rej(new DOMException("aborted", "AbortError")));
  });

describe("timeoutFetch", () => {
  it("passes a normal response through", async () => {
    const f = timeoutFetch(async () => new Response("ok"), 1000);
    expect(await (await f("https://x")).text()).toBe("ok");
  });

  it("turns a stalled request into a network-style failure", async () => {
    vi.useFakeTimers();
    const f = timeoutFetch(hang, 1000);
    const p = f("https://x");
    const seen = expect(p).rejects.toThrow("Request timed out");
    await vi.advanceTimersByTimeAsync(1000);
    await seen;
    await expect(p).rejects.toBeInstanceOf(TypeError);
  });

  it("still lets the caller cancel, and that is not a timeout", async () => {
    const ctl = new AbortController();
    const f = timeoutFetch(hang, 1000);
    const p = f("https://x", { signal: ctl.signal });
    ctl.abort();
    await expect(p).rejects.toMatchObject({ name: "AbortError" });
  });

  it("passes a real failure on unchanged", async () => {
    const f = timeoutFetch(async () => {
      throw new Error("boom");
    }, 1000);
    await expect(f("https://x")).rejects.toThrow("boom");
  });
});
