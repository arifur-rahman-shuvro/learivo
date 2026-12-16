import { useEffect } from "react";
import { topUpForestOffline } from "./forestOffline.ts";

/** Draws nothing. While Forest is in use, keeps a saved offline copy current (changed pictures only). */
export function ForestOfflineSync() {
  useEffect(() => {
    void topUpForestOffline().catch(() => undefined);
  }, []);
  return null;
}
