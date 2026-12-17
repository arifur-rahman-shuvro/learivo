import { useEffect, useState } from "react";
import { formatSize, type OfflineState } from "./themeOffline.ts";
import type { createThemeOffline } from "./themeOffline.ts";

type Api = ReturnType<typeof createThemeOffline>;

function useOnlineNow(): boolean {
  const [on, setOn] = useState(() => (typeof navigator === "undefined" ? true : navigator.onLine));
  useEffect(() => {
    const up = () => setOn(true);
    const down = () => setOn(false);
    window.addEventListener("online", up);
    window.addEventListener("offline", down);
    return () => {
      window.removeEventListener("online", up);
      window.removeEventListener("offline", down);
    };
  }, []);
  return on;
}

export function offlineHint(o: OfflineState, name: string, extra: string): string {
  const size = formatSize(o.totalBytes);
  if (o.status === "unsupported") return "This browser cannot save files for offline use.";
  if (o.status === "downloading")
    return `Saving ${o.done} of ${o.total} files (${formatSize(o.bytes)} of ${size})…`;
  if (o.status === "ready")
    return `Saved on this device${o.totalBytes ? ` (${size})` : ""}. ${name} looks the same with no internet.`;
  if (o.status === "update")
    return o.hadComplete
      ? `A newer ${name} is ready: ${o.total - o.done} file${o.total - o.done === 1 ? "" : "s"} to update.`
      : `The download is not finished: ${o.done} of ${o.total} files saved.`;
  if (o.status === "error") return o.message;
  return `Save the ${name} pictures on this device so the theme looks the same with no internet${o.totalBytes ? ` (about ${size}; Wi-Fi is best)` : ""}. ${extra}`;
}

/** The "Use offline" block of a theme's settings: download, update, cancel and remove. */
export function OfflineDownload({ api, name, extra }: { api: Api; name: string; extra: string }) {
  const o = api.use();
  const online = useOnlineNow();
  useEffect(() => {
    void api.refresh();
  }, [api]);
  const busy = o.status === "downloading";
  const percent = o.totalBytes ? Math.round((o.bytes / o.totalBytes) * 100) : 0;
  const canDownload = o.status === "idle" || o.status === "update" || o.status === "error";
  return (
    <div className="flex flex-col gap-2 border-t border-line pt-3" aria-label="Offline use">
      <div className="text-sm font-semibold">Use offline</div>
      <div role="status" className="text-sm text-muted">
        {offlineHint(o, name, extra)}
      </div>
      {busy && (
        <progress
          aria-label="Offline download"
          value={percent}
          max={100}
          className="h-2 w-full accent-[var(--lv-accent)]"
        />
      )}
      <div className="flex flex-wrap gap-2">
        {canDownload && (
          <button
            type="button"
            className="lv-btn lv-btn-primary lv-btn-sm"
            disabled={!online}
            onClick={() => void api.download()}
          >
            {o.status === "update"
              ? o.hadComplete
                ? "Update"
                : "Continue download"
              : "Download for offline"}
          </button>
        )}
        {busy && (
          <button type="button" className="lv-btn lv-btn-secondary lv-btn-sm" onClick={api.cancel}>
            Cancel
          </button>
        )}
        {(o.status === "ready" || o.status === "update") && o.done > 0 && (
          <button
            type="button"
            className="lv-btn lv-btn-secondary lv-btn-sm"
            onClick={() => void api.remove()}
          >
            Remove download
          </button>
        )}
      </div>
      {!online && canDownload && (
        <div className="text-sm text-muted">Connect to the internet to download.</div>
      )}
    </div>
  );
}
