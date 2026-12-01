import { beforeEach, describe, expect, it, vi } from "vitest";
import { installStaleAppReload } from "./staleApp.ts";

const fire = () => {
  const ev = new Event("vite:preloadError", { cancelable: true });
  window.dispatchEvent(ev);
  return ev;
};

describe("stale app reload", () => {
  beforeEach(() => sessionStorage.clear());

  it("reloads once when a screen file is gone, then leaves the error screen alone", () => {
    const reload = vi.fn();
    let t = 1_000_000;
    const off = installStaleAppReload(window, reload, () => t);
    expect(fire().defaultPrevented).toBe(true);
    expect(reload).toHaveBeenCalledTimes(1);
    t += 5_000;
    expect(fire().defaultPrevented).toBe(false);
    expect(reload).toHaveBeenCalledTimes(1);
    t += 61_000; // a new visit later may try again
    fire();
    expect(reload).toHaveBeenCalledTimes(2);
    off();
  });

  it("does not reload when storage is unavailable, to avoid a loop", () => {
    const reload = vi.fn();
    const broken = {
      addEventListener: window.addEventListener.bind(window),
      removeEventListener: window.removeEventListener.bind(window),
      sessionStorage: {
        getItem: () => {
          throw new Error("denied");
        },
        setItem: () => undefined,
      },
    } as unknown as Window;
    const off = installStaleAppReload(broken, reload);
    fire();
    expect(reload).not.toHaveBeenCalled();
    off();
  });
});
