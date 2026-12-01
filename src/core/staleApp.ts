const KEY = "learivo:stale-reload";
const WINDOW_MS = 60_000;

/**
 * After a new version goes live, a tab that was left open asks for screen files that no longer
 * exist. Reloading once fetches the new version. Only once a minute, so a real outage cannot
 * cause a reload loop; after that the normal error screen with its Reload button is shown.
 */
export function installStaleAppReload(
  target: Window = window,
  reload: () => void = () => window.location.reload(),
  now: () => number = Date.now,
): () => void {
  const on = (ev: Event) => {
    try {
      const last = Number(target.sessionStorage.getItem(KEY) ?? 0);
      if (now() - last < WINDOW_MS) return; // already tried: let the error screen show
      target.sessionStorage.setItem(KEY, String(now()));
    } catch {
      return; // no storage: cannot guard against a loop, so do not reload
    }
    ev.preventDefault();
    reload();
  };
  target.addEventListener("vite:preloadError", on);
  return () => target.removeEventListener("vite:preloadError", on);
}
