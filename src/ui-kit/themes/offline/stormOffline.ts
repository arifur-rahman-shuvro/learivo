/** Saving the Thunderstorm pictures for offline use: the shared download code set up for Storm's own cache. */
import { createThemeOffline } from "./themeOffline.ts";

export const STORM_CACHE = "lv-theme-storm";

export const stormOffline = createThemeOffline({
  cache: STORM_CACHE,
  mark: "learivo.stormOffline",
  manifest: "storm-offline.json",
});
