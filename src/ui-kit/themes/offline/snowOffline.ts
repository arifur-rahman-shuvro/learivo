/** Saving the Snow pictures (both Light and Dark) for offline use: the shared download code set up for Snow's own cache. */
import { createThemeOffline } from "./themeOffline.ts";

export const SNOW_CACHE = "lv-theme-snow";

export const snowOffline = createThemeOffline({
  cache: SNOW_CACHE,
  mark: "learivo.snowOffline",
  manifest: "snow-offline.json",
});
