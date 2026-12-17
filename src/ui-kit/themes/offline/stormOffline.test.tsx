import { cleanup, render, screen, waitFor, fireEvent } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { StormOfflineSync } from "./StormOfflineSync.tsx";
import { STORM_CACHE, stormOffline } from "./stormOffline.ts";
import { OfflineDownload, offlineHint } from "./OfflineDownload.tsx";

const FILES = [
  { url: "/themes/storm/phone/plate.webp", size: 2000, hash: "aaaaaaaaaa" },
  { url: "/themes/storm/phone/clouds-far.webp", size: 3000, hash: "bbbbbbbbbb" },
];

function install() {
  const stores = new Map<string, Map<string, Response>>();
  vi.stubGlobal("caches", {
    open: async (name: string) => {
      if (!stores.has(name)) stores.set(name, new Map());
      const m = stores.get(name)!;
      return {
        put: async (k: string, r: Response) => void m.set(new URL(k, "http://x").href, r),
        delete: async (k: string) => m.delete(new URL(k, "http://x").href),
        keys: async () => [...m.keys()].map((u) => new Request(u)),
      };
    },
    has: async (n: string) => stores.has(n),
    delete: async (n: string) => stores.delete(n),
  });
  vi.stubGlobal(
    "fetch",
    vi.fn(async (input: RequestInfo | URL) => {
      const url = String(input);
      if (url.endsWith("storm-offline.json"))
        return new Response(JSON.stringify({ version: "v1", files: FILES }), {
          headers: { "content-type": "application/json" },
        });
      return new Response("img", { headers: { "content-type": "image/webp" } });
    }),
  );
  return stores;
}

beforeEach(() => {
  localStorage.clear();
  stormOffline.reset();
});
afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
});

describe("Thunderstorm offline copy", () => {
  it("saves its pictures into its own cache and then reports ready", async () => {
    const stores = install();
    await stormOffline.refresh();
    expect(stormOffline.get().status).toBe("idle");
    await stormOffline.download();
    expect(stormOffline.get()).toMatchObject({ status: "ready", done: 2, total: 2 });
    expect([...stores.get(STORM_CACHE)!.keys()].every((k) => k.includes("?v="))).toBe(true);
    expect(stores.has("lv-theme-forest")).toBe(false);
    expect(localStorage.getItem("learivo.stormOffline")).toContain("true");
    expect(localStorage.getItem("learivo.forestOffline")).toBeNull();
  });

  it("removes the saved copy again", async () => {
    const stores = install();
    await stormOffline.download();
    await stormOffline.remove();
    expect(stores.has(STORM_CACHE)).toBe(false);
    expect(stormOffline.get().status).toBe("idle");
  });

  it("draws the Use offline block and downloads from its button", async () => {
    install();
    render(<OfflineDownload api={stormOffline} name="Thunderstorm" extra="Sound is made here." />);
    fireEvent.click(await screen.findByRole("button", { name: "Download for offline" }));
    await waitFor(() =>
      expect(screen.getByRole("status").textContent).toMatch(/Thunderstorm looks the same/),
    );
    expect(screen.getByRole("button", { name: "Remove download" })).toBeTruthy();
  });

  it("tops up a finished copy at app start, and does nothing for a student who never saved it", async () => {
    install();
    render(<StormOfflineSync />);
    await Promise.resolve();
    expect(stormOffline.get().status).toBe("idle");
    await stormOffline.download();
    stormOffline.reset();
    render(<StormOfflineSync />);
    await waitFor(() => expect(stormOffline.get().status).toBe("ready"));
  });

  it("words every state", () => {
    const base = {
      done: 0,
      total: 4,
      bytes: 0,
      totalBytes: 2048,
      hadComplete: false,
      message: "x",
    };
    expect(offlineHint({ ...base, status: "unsupported" }, "T", "e")).toMatch(/cannot save/);
    expect(offlineHint({ ...base, status: "downloading", done: 1, bytes: 512 }, "T", "e")).toMatch(
      /Saving 1 of 4/,
    );
    expect(
      offlineHint({ ...base, status: "update", hadComplete: true, done: 3 }, "T", "e"),
    ).toMatch(/1 file to update/);
    expect(offlineHint({ ...base, status: "update", done: 1 }, "T", "e")).toMatch(/not finished/);
    expect(offlineHint({ ...base, status: "error" }, "T", "e")).toBe("x");
    expect(offlineHint({ ...base, status: "idle" }, "T", "Sound here.")).toMatch(/Sound here\./);
  });
});
