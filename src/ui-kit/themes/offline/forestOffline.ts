/**
 * Saving the Forest theme for offline use: the shared download code (themeOffline.ts) set up for
 * Forest's cache, "lv-theme-forest", which the service worker reads (public/sw.js). Sound is made on
 * the device and needs no files.
 */
import { createThemeOffline, formatSize } from "./themeOffline.ts";

export type { OfflineState, OfflineStatus } from "./themeOffline.ts";
export { formatSize };

export const OFFLINE_CACHE = "lv-theme-forest";

const forest = createThemeOffline({
  cache: OFFLINE_CACHE,
  mark: "learivo.forestOffline",
  manifest: "forest-offline.json",
});

export const getForestOffline = forest.get;
export const subscribeForestOffline = forest.subscribe;
export const useForestOffline = forest.use;
export const resetForestOffline = forest.reset;
export const refreshForestOffline = forest.refresh;
export const downloadForest = forest.download;
export const cancelForestDownload = forest.cancel;
export const removeForestOffline = forest.remove;
export const topUpForestOffline = forest.topUp;
export const loadManifest = forest.loadManifest;
