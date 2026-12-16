import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import {
  OFFLINE_CACHE,
  downloadForest,
  formatSize,
  getForestOffline,
  loadManifest,
  refreshForestOffline,
  removeForestOffline,
  resetForestOffline,
  topUpForestOffline,
  cancelForestDownload,
} from "./forestOffline.ts";
import { ForestOfflineSync } from "./ForestOfflineSync.tsx";
import { ForestSettings } from "../ForestSettings.tsx";
import { ThemeProvider } from "../ThemeProvider.tsx";

// A small in-memory Cache API: jsdom has none.
function fakeCaches() {
  const stores = new Map<string, Map<string, Response>>();
  const open = async (name: string) => {
    if (!stores.has(name)) stores.set(name, new Map());
    const m = stores.get(name)!;
    return {
      put: async (k: string, r: Response) => void m.set(new URL(k, "http://x").href, r),
      delete: async (k: string) => m.delete(new URL(k, "http://x").href),
      keys: async () => [...m.keys()].map((u) => new Request(u)),
    };
  };
  return {
    stores,
    api: {
      open,
      has: async (n: string) => stores.has(n),
      delete: async (n: string) => stores.delete(n),
    },
  };
}

const FILES = [
  { url: "/themes/forest/light/plate.webp", size: 2000, hash: "aaaaaaaaaa" },
  { url: "/themes/forest/dark/plate.webp", size: 3000, hash: "bbbbbbbbbb" },
  { url: "/themes/forest/extras/leaves.webp", size: 1000, hash: "cccccccccc" },
];
let manifest: { version: string; files: typeof FILES };
let fail: string | null;
let calls: string[];

function install() {
  const fc = fakeCaches();
  vi.stubGlobal("caches", fc.api);
  vi.stubGlobal(
    "fetch",
    vi.fn(async (input: RequestInfo | URL, init?: RequestInit) => {
      const url = String(input);
      calls.push(url);
      if (init?.signal?.aborted) throw new DOMException("aborted", "AbortError");
      if (url.endsWith("forest-offline.json"))
        return new Response(JSON.stringify(manifest), {
          headers: { "content-type": "application/json" },
        });
      if (fail && url.includes(fail)) return new Response("no", { status: 500 });
      return new Response("img", { headers: { "content-type": "image/webp" } });
    }),
  );
  return fc;
}

beforeEach(() => {
  localStorage.clear();
  manifest = { version: "v1", files: FILES };
  fail = null;
  calls = [];
  resetForestOffline();
});
afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
});

describe("forest offline download", () => {
  it("starts idle with the theme's size, then saves every file under a hashed key", async () => {
    const fc = install();
    await refreshForestOffline();
    expect(getForestOffline()).toMatchObject({ status: "idle", total: 3, totalBytes: 6000 });
    await downloadForest();
    expect(getForestOffline()).toMatchObject({ status: "ready", done: 3, bytes: 6000 });
    const keys = [...fc.stores.get(OFFLINE_CACHE)!.keys()];
    expect(keys).toContain("http://x/themes/forest/light/plate.webp?v=aaaaaaaaaa");
    expect(keys).toHaveLength(3);
    expect(localStorage.getItem("learivo.forestOffline")).toContain('"complete":true');
  });

  it("fetches only what is missing, and drops files that changed or were removed", async () => {
    install();
    await downloadForest();
    calls.length = 0;
    manifest = {
      version: "v2",
      files: [
        FILES[0]!,
        { ...FILES[1]!, hash: "dddddddddd" },
        // leaves.webp is gone in the new release
      ],
    };
    await refreshForestOffline();
    expect(getForestOffline()).toMatchObject({ status: "update", hadComplete: true, done: 1 });
    await downloadForest();
    expect(calls.filter((u) => u.includes("/themes/"))).toEqual(["/themes/forest/dark/plate.webp"]);
    expect(getForestOffline()).toMatchObject({ status: "ready", total: 2, done: 2 });
  });

  it("keeps what it saved when the connection drops, and carries on from there", async () => {
    install();
    fail = "dark/plate";
    await downloadForest();
    const s = getForestOffline();
    expect(s.status).toBe("error");
    expect(s.message).toMatch(/connection dropped/);
    expect(localStorage.getItem("learivo.forestOffline")).toContain('"complete":false');
    fail = null;
    calls.length = 0;
    await downloadForest();
    expect(getForestOffline().status).toBe("ready");
    // Files saved the first time are not fetched again.
    expect(calls.filter((u) => u.includes("/themes/")).length).toBeLessThan(3);
  });

  it("never saves an HTML page (a server's answer for a missing file) as a picture", async () => {
    install();
    vi.mocked(fetch).mockImplementation(async (input: RequestInfo | URL) => {
      const url = String(input);
      if (url.endsWith("forest-offline.json"))
        return new Response(JSON.stringify(manifest), {
          headers: { "content-type": "application/json" },
        });
      return new Response("<html>", { headers: { "content-type": "text/html" } });
    });
    await downloadForest();
    expect(getForestOffline().status).toBe("error");
  });

  it("can be cancelled, and then continued", async () => {
    install();
    const p = downloadForest();
    cancelForestDownload();
    await p;
    expect(getForestOffline().status).toBe("idle");
    expect(getForestOffline().message).toMatch(/Stopped/);
    await downloadForest();
    expect(getForestOffline().status).toBe("ready");
  });

  it("removes the saved copy", async () => {
    const fc = install();
    await downloadForest();
    await removeForestOffline();
    expect(fc.stores.has(OFFLINE_CACHE)).toBe(false);
    expect(getForestOffline().status).toBe("idle");
    expect(localStorage.getItem("learivo.forestOffline")).toBeNull();
  });

  it("trusts the last finished download when the list cannot be fetched (offline)", async () => {
    install();
    await downloadForest();
    resetForestOffline();
    vi.mocked(fetch).mockRejectedValue(new TypeError("offline"));
    await refreshForestOffline();
    expect(getForestOffline()).toMatchObject({ status: "ready", done: 3 });
  });

  it("is idle, not broken, when this build has no list", async () => {
    install();
    vi.mocked(fetch).mockResolvedValue(
      new Response("<html>", { headers: { "content-type": "text/html" } }),
    );
    await refreshForestOffline();
    expect(getForestOffline().status).toBe("idle");
  });

  it("says unsupported when the browser has no Cache API", async () => {
    vi.stubGlobal("caches", undefined);
    await refreshForestOffline();
    expect(getForestOffline().status).toBe("unsupported");
    await downloadForest();
    expect(getForestOffline().status).toBe("unsupported");
  });

  it("ignores list entries that point outside /themes/ or have bad hashes", async () => {
    install();
    manifest = {
      version: "x",
      files: [
        FILES[0]!,
        { url: "/assets/app.js", size: 1, hash: "aaaaaaaaaa" },
        { url: "/themes/../secret", size: 1, hash: "aaaaaaaaaa" },
        { url: "/themes/forest/x.webp", size: 1, hash: "zz!" },
      ],
    };
    expect((await loadManifest()).files).toHaveLength(1);
  });

  it("tops up quietly at start only if the student saved Forest before", async () => {
    install();
    await topUpForestOffline();
    expect(calls).toHaveLength(0);
    await downloadForest();
    manifest = {
      version: "v2",
      files: [...FILES, { url: "/themes/forest/new.webp", size: 5, hash: "eeeeeeeeee" }],
    };
    calls.length = 0;
    render(<ForestOfflineSync />);
    await waitFor(() => expect(getForestOffline().total).toBe(4));
    await waitFor(() => expect(getForestOffline().status).toBe("ready"));
    expect(calls.filter((u) => u.includes("/themes/"))).toEqual(["/themes/forest/new.webp"]);
  });

  it("formats sizes", () => {
    expect(formatSize(4_227_000)).toBe("4.0 MB");
    expect(formatSize(300)).toBe("1 KB");
    expect(formatSize(20_480)).toBe("20 KB");
  });
});

describe("Forest settings: Use offline", () => {
  function view() {
    return render(
      <ThemeProvider>
        <ForestSettings id="fs" />
      </ThemeProvider>,
    );
  }

  it("downloads, shows progress and the saved size, and removes", async () => {
    install();
    view();
    const button = await screen.findByRole("button", { name: "Download for offline" });
    expect(screen.getByText(/about 5\.9 KB|about 6 KB|about \d+ KB/)).toBeTruthy();
    fireEvent.click(button);
    await screen.findByText(/Saved on this device/);
    expect(screen.queryByRole("button", { name: "Download for offline" })).toBeNull();
    fireEvent.click(screen.getByRole("button", { name: "Remove download" }));
    await screen.findByRole("button", { name: "Download for offline" });
  });

  it("offers a way to continue after an error and explains offline", async () => {
    install();
    fail = "dark/plate";
    view();
    fireEvent.click(await screen.findByRole("button", { name: "Download for offline" }));
    await screen.findByText(/connection dropped/);
    expect(screen.getByRole("button", { name: "Download for offline" })).toBeTruthy();
  });

  it("says when the browser cannot save files", async () => {
    vi.stubGlobal("caches", undefined);
    view();
    await screen.findByText(/cannot save files for offline use/);
  });

  it("asks to connect when there is no internet", async () => {
    install();
    vi.spyOn(navigator, "onLine", "get").mockReturnValue(false);
    view();
    await screen.findByText(/Connect to the internet to download/);
    expect(
      (screen.getByRole("button", { name: "Download for offline" }) as HTMLButtonElement).disabled,
    ).toBe(true);
    vi.restoreAllMocks();
  });
});
