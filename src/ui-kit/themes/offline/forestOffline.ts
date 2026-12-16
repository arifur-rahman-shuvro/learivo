/**
 * Saving the Forest theme for offline use.
 *
 * The app itself already works offline (the service worker installs every built file). Forest's
 * pictures are about 4 MB, so they are not part of that install: the student saves them from the
 * Forest settings. They go into their own cache, "lv-theme-forest", which the service worker reads
 * (public/sw.js). Each file is stored under `<url>?v=<hash>`, so a picture that changes in a new
 * release is fetched again alone and an old one is dropped. Sound is made on the device and needs no files.
 */
import { useSyncExternalStore } from "react";

export const OFFLINE_CACHE = "lv-theme-forest";
const MARK = "learivo.forestOffline";
const CONCURRENCY = 4;

interface Manifest {
  version: string;
  bytes: number;
  files: { url: string; size: number; hash: string }[];
}

export type OfflineStatus = "unsupported" | "idle" | "downloading" | "ready" | "update" | "error";

export interface OfflineState {
  status: OfflineStatus;
  /** Files saved so far / files in the theme. */
  done: number;
  total: number;
  bytes: number;
  totalBytes: number;
  /** For "update": the student had finished a download before (so this is a newer release). */
  hadComplete: boolean;
  message: string;
}

const EMPTY: OfflineState = {
  status: "idle",
  done: 0,
  total: 0,
  bytes: 0,
  totalBytes: 0,
  hadComplete: false,
  message: "",
};

let state: OfflineState = EMPTY;
const listeners = new Set<() => void>();
function set(next: Partial<OfflineState>) {
  state = { ...state, ...next };
  listeners.forEach((l) => l());
}

export const getForestOffline = () => state;
export const subscribeForestOffline = (l: () => void) => {
  listeners.add(l);
  return () => {
    listeners.delete(l);
  };
};
export function useForestOffline(): OfflineState {
  return useSyncExternalStore(subscribeForestOffline, getForestOffline, getForestOffline);
}

/** Test hook: forget everything in memory. */
export function resetForestOffline() {
  state = EMPTY;
  running = null;
  controller = null;
  listeners.forEach((l) => l());
}

const supported = () => typeof caches !== "undefined" && typeof fetch === "function";

interface Mark {
  complete: boolean;
}
function readMark(): Mark | null {
  try {
    const raw = localStorage.getItem(MARK);
    if (!raw) return null;
    const m = JSON.parse(raw) as Partial<Mark>;
    return { complete: m.complete === true };
  } catch {
    return null;
  }
}
function writeMark(m: Mark | null) {
  try {
    if (m) localStorage.setItem(MARK, JSON.stringify(m));
    else localStorage.removeItem(MARK);
  } catch {
    /* Private window: the cache itself still tells the truth. */
  }
}

const keyOf = (f: { url: string; hash: string }) => `${f.url}?v=${f.hash}`;

/** Reads /forest-offline.json and keeps only well-formed entries inside /themes/. */
export async function loadManifest(signal?: AbortSignal): Promise<Manifest> {
  const res = await fetch(`${import.meta.env.BASE_URL}forest-offline.json`, {
    cache: "no-store",
    signal,
  });
  const type = res.headers.get("content-type") ?? "";
  if (!res.ok || !type.includes("json")) throw new Error("manifest");
  const raw = (await res.json()) as Partial<Manifest>;
  const files = (Array.isArray(raw.files) ? raw.files : []).filter(
    (f) =>
      f &&
      typeof f.url === "string" &&
      f.url.startsWith("/themes/") &&
      !f.url.includes("..") &&
      typeof f.hash === "string" &&
      /^[0-9a-f]+$/.test(f.hash) &&
      typeof f.size === "number",
  );
  if (!files.length) throw new Error("manifest");
  return {
    version: String(raw.version ?? ""),
    bytes: files.reduce((n, f) => n + f.size, 0),
    files,
  };
}

async function savedKeys(): Promise<Set<string>> {
  if (!(await caches.has(OFFLINE_CACHE))) return new Set();
  const cache = await caches.open(OFFLINE_CACHE);
  const reqs = await cache.keys();
  return new Set(
    reqs.map((r) => {
      const u = new URL(r.url, location.href);
      return u.pathname + u.search;
    }),
  );
}

/** Works out what is saved, and says so. Without a connection it trusts the last finished download. */
export async function refreshForestOffline(): Promise<void> {
  if (running) return;
  if (!supported()) return set({ ...EMPTY, status: "unsupported" });
  const mark = readMark();
  let manifest: Manifest;
  try {
    manifest = await loadManifest();
  } catch {
    // No list to compare with (offline, or a build without one).
    const have = await savedKeys().catch(() => new Set<string>());
    if (mark?.complete && have.size)
      return set({
        ...EMPTY,
        status: "ready",
        done: have.size,
        total: have.size,
        hadComplete: true,
      });
    return set({ ...EMPTY, status: "idle", message: "" });
  }
  const have = await savedKeys().catch(() => new Set<string>());
  const missing = manifest.files.filter((f) => !have.has(keyOf(f)));
  const done = manifest.files.length - missing.length;
  const savedBytes = manifest.files
    .filter((f) => have.has(keyOf(f)))
    .reduce((n, f) => n + f.size, 0);
  const base = {
    done,
    total: manifest.files.length,
    bytes: savedBytes,
    totalBytes: manifest.bytes,
    hadComplete: !!mark?.complete,
    message: "",
  };
  if (!missing.length) {
    writeMark({ complete: true });
    return set({ ...base, status: "ready", hadComplete: true });
  }
  set({ ...base, status: mark ? "update" : "idle" });
}

let running: Promise<void> | null = null;
let controller: AbortController | null = null;

/** Saves every file that is missing or changed. One run at a time; safe to call again to continue. */
export function downloadForest(): Promise<void> {
  if (running) return running;
  controller = new AbortController();
  const { signal } = controller;
  running = (async () => {
    if (!supported()) return set({ ...EMPTY, status: "unsupported" });
    const hadComplete = !!readMark()?.complete;
    try {
      const manifest = await loadManifest(signal);
      writeMark({ complete: hadComplete });
      // Asks the browser not to throw the files away when space runs low (a hint; it may say no).
      void navigator.storage?.persist?.().catch(() => undefined);
      const cache = await caches.open(OFFLINE_CACHE);
      const wanted = new Set(manifest.files.map(keyOf));
      const have = await savedKeys();
      for (const key of have) {
        if (!wanted.has(key)) await cache.delete(key); // gone or replaced in this release
      }
      const todo = manifest.files.filter((f) => !have.has(keyOf(f)));
      let done = manifest.files.length - todo.length;
      let bytes = manifest.files.filter((f) => have.has(keyOf(f))).reduce((n, f) => n + f.size, 0);
      set({
        status: "downloading",
        done,
        total: manifest.files.length,
        bytes,
        totalBytes: manifest.bytes,
        hadComplete,
        message: "",
      });
      let next = 0;
      const worker = async () => {
        while (next < todo.length) {
          const f = todo[next++]!;
          const res = await fetch(f.url, { cache: "reload", signal });
          const type = res.headers.get("content-type") ?? "";
          // A server that answers a missing file with the app's own page must not be saved as a picture.
          if (!res.ok || type.includes("text/html")) throw new Error(f.url);
          await cache.put(keyOf(f), res);
          done++;
          bytes += f.size;
          set({ done, bytes });
        }
      };
      await Promise.all(Array.from({ length: Math.min(CONCURRENCY, todo.length) }, worker));
      writeMark({ complete: true });
      set({ status: "ready", hadComplete: true, message: "" });
    } catch (err) {
      const aborted = signal.aborted || (err instanceof DOMException && err.name === "AbortError");
      const s = getForestOffline();
      // Stopped before anything was saved, by a student who had nothing before: back to the start.
      if (aborted && s.done === 0 && !readMark()?.complete) writeMark(null);
      set({
        status: aborted ? (readMark() ? "update" : "idle") : "error",
        message: aborted
          ? "Stopped. What was saved stays; tap Download to continue."
          : `The connection dropped after ${s.done} of ${s.total} files. What was saved stays; tap Download to continue.`,
      });
    }
  })().finally(() => {
    running = null;
    controller = null;
  });
  return running;
}

export function cancelForestDownload() {
  controller?.abort();
}

/** Deletes the saved copy. Forest still works online. */
export async function removeForestOffline(): Promise<void> {
  cancelForestDownload();
  await running?.catch(() => undefined);
  if (supported()) await caches.delete(OFFLINE_CACHE).catch(() => false);
  writeMark(null);
  set({ ...EMPTY });
  await refreshForestOffline();
}

/** At app start: if the student saved Forest before and this release changed pictures, fetch only those. */
export async function topUpForestOffline(): Promise<void> {
  if (!supported() || !readMark()?.complete) return;
  if (typeof navigator !== "undefined" && navigator.onLine === false) return;
  await refreshForestOffline();
  if (getForestOffline().status === "update") await downloadForest();
}

/** "4.6 MB" / "320 KB". */
export function formatSize(bytes: number): string {
  if (bytes >= 1024 * 1024) return `${(bytes / 1024 / 1024).toFixed(1)} MB`;
  return `${Math.max(1, Math.round(bytes / 1024))} KB`;
}
