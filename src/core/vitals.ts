import { reportMeasurement } from "./monitoring.ts";

/** What fraction of visits report their speed. Small on purpose: this is a trend, not a log. */
export const SAMPLE_RATE = 0.2;

interface Entry {
  startTime: number;
  value?: number;
  hadRecentInput?: boolean;
  duration?: number;
  interactionId?: number;
}

export interface Vitals {
  /** Largest contentful paint, ms: when the main content showed. */
  lcp?: number;
  /** Cumulative layout shift: how much the page jumped. */
  cls: number;
  /** Slowest tap or key response, ms (interaction to next paint, simplified). */
  inp?: number;
}

type Observe = (type: string, on: (entries: Entry[]) => void, opts?: object) => void;

const browserObserve: Observe = (type, on, opts) => {
  try {
    const po = new PerformanceObserver((list) => on(list.getEntries() as unknown as Entry[]));
    po.observe({ type, buffered: true, ...opts });
  } catch {
    /* this browser does not measure it: leave the number out */
  }
};

/**
 * Measures how the page felt to a real person on a real phone and reports it once, when the page
 * is left or hidden, for a small share of visits. Only numbers, the screen type and the connection
 * type are sent: no address, no account, no content.
 */
export function startVitals(
  opts: {
    random?: () => number;
    observe?: Observe;
    onHide?: (fn: () => void) => void;
    report?: typeof reportMeasurement;
    context?: () => Record<string, string>;
  } = {},
): void {
  const random = opts.random ?? Math.random;
  if (random() >= SAMPLE_RATE) return;
  const observe = opts.observe ?? browserObserve;
  const report = opts.report ?? reportMeasurement;
  const v: Vitals = { cls: 0 };
  observe("largest-contentful-paint", (es) => {
    const last = es[es.length - 1];
    if (last) v.lcp = Math.round(last.startTime);
  });
  observe("layout-shift", (es) => {
    for (const e of es) if (!e.hadRecentInput) v.cls += e.value ?? 0;
  });
  observe(
    "event",
    (es) => {
      for (const e of es)
        if (e.interactionId && (e.duration ?? 0) > (v.inp ?? 0)) v.inp = Math.round(e.duration!);
    },
    { durationThreshold: 40 },
  );
  let sent = false;
  const send = () => {
    if (sent) return;
    sent = true;
    const data: Record<string, number | string> = {
      cls: Math.round(v.cls * 1000) / 1000,
      ...(v.lcp !== undefined ? { lcp: v.lcp } : {}),
      ...(v.inp !== undefined ? { inp: v.inp } : {}),
      ...(opts.context?.() ?? context()),
    };
    report("web-vitals", data);
  };
  (opts.onHide ?? onHide)(send);
}

function context(): Record<string, string> {
  const conn = (navigator as Navigator & { connection?: { effectiveType?: string } }).connection;
  return {
    screen: window.innerWidth < 600 ? "phone" : window.innerWidth < 1024 ? "tablet" : "desktop",
    connection: conn?.effectiveType ?? "unknown",
  };
}

function onHide(fn: () => void) {
  document.addEventListener(
    "visibilitychange",
    () => document.visibilityState === "hidden" && fn(),
  );
  window.addEventListener("pagehide", fn);
}
