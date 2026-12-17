import { useEffect } from "react";
import { stormOffline } from "./stormOffline.ts";

/** Draws nothing. While the Thunderstorm is in use, keeps a saved offline copy current (changed pictures only). */
export function StormOfflineSync() {
  useEffect(() => {
    void stormOffline.topUp().catch(() => undefined);
  }, []);
  return null;
}
