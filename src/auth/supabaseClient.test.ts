import { beforeEach, describe, expect, it, vi } from "vitest";
import { emailChangeMessage, isPlainVisitor, readLink } from "./supabaseClient.ts";

describe("readLink", () => {
  it("recognises the emailed reset link and an expired one", () => {
    expect(readLink("#access_token=a&refresh_token=b&type=recovery", "")).toEqual({
      recovery: true,
      expired: false,
      failed: false,
    });
    expect(
      readLink("#error=access_denied&error_code=otp_expired&error_description=expired", ""),
    ).toEqual({ recovery: false, expired: true, failed: false });
  });

  it("notices a Google sign-in that came back without signing in", () => {
    expect(
      readLink("#error=access_denied&error_code=bad_oauth_callback&error_description=denied", ""),
    ).toEqual({ recovery: false, expired: false, failed: true });
  });

  it("ignores ordinary addresses and screen names", () => {
    expect(readLink("", "")).toEqual({ recovery: false, expired: false, failed: false });
    expect(readLink("#/questions", "")).toEqual({ recovery: false, expired: false, failed: false });
    expect(readLink("#/practice", "?x=1")).toEqual({
      recovery: false,
      expired: false,
      failed: false,
    });
  });
});

describe("emailChangeMessage", () => {
  it("gives plain wording and never says who owns an address", () => {
    expect(emailChangeMessage("A user with this email address has already been registered")).toBe(
      "That email cannot be used. Try a different address.",
    );
    expect(emailChangeMessage("Unable to validate email address: invalid format")).toBe(
      "Enter a valid email address.",
    );
    expect(emailChangeMessage("email rate limit exceeded")).toBe(
      "Too many requests. Wait a few minutes and try again.",
    );
  });
});

describe("isPlainVisitor", () => {
  const store = (keys: string[]) => ({ length: keys.length, key: (i: number) => keys[i] ?? null });

  it("is true for a first-time visitor with nothing in the address", () => {
    expect(isPlainVisitor(store(["learivo.theme"]), "", "")).toBe(true);
    expect(isPlainVisitor(store([]), "#/about", "")).toBe(true);
  });

  it("is false when a saved session is on the device", () => {
    expect(isPlainVisitor(store(["sb-abc-auth-token"]), "", "")).toBe(false);
    expect(isPlainVisitor(store(["x", "sb-abc-auth-token-code-verifier"]), "", "")).toBe(false);
  });

  it("is false when the address holds a sign-in answer (Google, emailed link)", () => {
    expect(isPlainVisitor(store([]), "", "?code=abc")).toBe(false);
    expect(isPlainVisitor(store([]), "#access_token=a&type=recovery", "")).toBe(false);
    expect(isPlainVisitor(store([]), "#error=access_denied&error_code=otp_expired", "")).toBe(
      false,
    );
  });

  it("is false when storage cannot be read, so the library decides", () => {
    expect(isPlainVisitor(null, "", "")).toBe(false);
    const broken = {
      length: 1,
      key: () => {
        throw new Error("blocked");
      },
    };
    expect(isPlainVisitor(broken, "", "")).toBe(false);
  });
});

const calls = vi.hoisted(() => ({ session: 0, signIn: 0 }));
vi.mock("../core/supabase.ts", () => {
  return {
    supabase: {
      auth: {
        onAuthStateChange: () => ({ data: { subscription: { unsubscribe: () => undefined } } }),
        getSession: async () => {
          calls.session += 1;
          return { data: { session: null } };
        },
        signInWithPassword: async () => {
          calls.signIn += 1;
          return { error: null };
        },
      },
    },
  };
});

describe("account library loading", () => {
  beforeEach(() => {
    vi.resetModules();
    calls.session = 0;
    calls.signIn = 0;
  });
  const freshAuth = async () => (await import("./supabaseClient.ts")).createSupabaseAuth();

  it("is not fetched for a visitor with no session, only when they sign in", async () => {
    window.localStorage.clear();
    const auth = await freshAuth();
    const seen: unknown[] = [];
    auth.onChange((u) => seen.push(u));
    expect(await auth.getUser()).toBeNull();
    expect(calls.session).toBe(0); // the library was not asked anything
    expect(await auth.signIn("a@b.c", "password1")).toEqual({ ok: true });
    expect(calls.signIn).toBe(1);
  });

  it("is fetched at once when a session is saved on the device", async () => {
    window.localStorage.setItem("sb-test-auth-token", "{}");
    const auth = await freshAuth();
    await auth.getUser();
    expect(calls.session).toBe(1);
    window.localStorage.clear();
  });
});
