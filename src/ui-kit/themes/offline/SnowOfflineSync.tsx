import { useEffect } from "react";
import { snowOffline } from "./snowOffline.ts";

/** Draws nothing. While Snow is in use, keeps a saved offline copy current (changed pictures only). */
export function SnowOfflineSync() {
  useEffect(() => {
    void snowOffline.topUp().catch(() => undefined);
  }, []);
  return null;
}
