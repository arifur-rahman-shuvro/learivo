import { useEffect } from "react";

/**
 * Counts the seconds a book is open on screen (not while the app is in the background) and
 * saves the running total now and then, so "time read" survives closing the app.
 */
export function useReadingTime(
  active: boolean,
  startAt: number,
  save: (totalSeconds: number) => void,
) {
  useEffect(() => {
    if (!active) return;
    let total = startAt;
    let unsaved = 0;
    const flush = () => {
      if (unsaved > 0) {
        unsaved = 0;
        save(total);
      }
    };
    const tick = setInterval(() => {
      if (document.visibilityState !== "visible") return;
      total += 1;
      unsaved += 1;
      if (unsaved >= 20) flush();
    }, 1000);
    const onHide = () => document.visibilityState !== "visible" && flush();
    document.addEventListener("visibilitychange", onHide);
    return () => {
      clearInterval(tick);
      document.removeEventListener("visibilitychange", onHide);
      flush();
    };
    // `save` and `startAt` are read once per open book on purpose.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [active]);
}
