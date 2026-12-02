import { config } from "./config.ts";
import { noteError } from "./support.ts";

/** Strips anything that could identify the student or hold question content before it is sent. */
export function scrub<T extends { user?: unknown; request?: unknown; breadcrumbs?: unknown }>(
  event: T,
): T {
  delete event.user;
  delete event.request;
  delete event.breadcrumbs;
  return event;
}

let sentry: typeof import("@sentry/browser") | null = null;
/** Failures that happen while the reporting library is still waiting to load, sent once it is up. */
let waiting: unknown[] | null = null;
const WAITING_LIMIT = 20;

/** Sends one handled failure to crash reporting, when it is on. Never throws. */
export function reportError(e: unknown): void {
  noteError(e);
  try {
    if (sentry) sentry.captureException(e);
    else if (waiting && waiting.length < WAITING_LIMIT) waiting.push(e);
  } catch {
    /* reporting must never cause another failure */
  }
}

/** True when crash reporting was asked for at build time (a DSN is set). */
export function hasMonitoring(dsn: string = config.sentryDsn): boolean {
  return dsn !== "";
}

/** Sends a plain measurement note (no failure, no personal data). Kept until reporting is up. */
export function reportMeasurement(name: string, data: Record<string, number | string>): void {
  try {
    const note = { measurement: name, data };
    if (sentry)
      sentry.captureMessage(name, { level: "info", extra: data, tags: { kind: "measurement" } });
    else if (waiting && waiting.length < WAITING_LIMIT) waiting.push(note);
  } catch {
    /* reporting must never cause another failure */
  }
}

/**
 * Starts crash reporting once the page has settled, so the 130 KB reporting library does not
 * compete with the first screen for a slow phone's bandwidth and processor. Failures in that short
 * window are kept and sent as soon as the library is ready.
 */
export function scheduleMonitoring(
  dsn: string = config.sentryDsn,
  win: {
    addEventListener(type: string, listener: () => void, options?: { once: boolean }): void;
    document: { readyState: string };
  } = window,
  idle: (run: () => void) => void = (run) =>
    "requestIdleCallback" in window
      ? window.requestIdleCallback(run, { timeout: 4000 })
      : setTimeout(run, 2000),
): void {
  if (!dsn) return;
  waiting = [];
  const go = () => idle(() => void startMonitoring(dsn));
  if (win.document.readyState === "complete") go();
  else win.addEventListener("load", go, { once: true });
}

/**
 * Starts crash reporting, but only when a DSN was provided at build time. Without one this does
 * nothing and the reporting library is never even downloaded.
 */
export async function startMonitoring(dsn: string = config.sentryDsn): Promise<boolean> {
  if (!dsn) return false;
  try {
    const Sentry = await import("@sentry/browser");
    sentry = Sentry;
    Sentry.init({
      dsn,
      defaultIntegrations: false,
      integrations: [Sentry.globalHandlersIntegration(), Sentry.dedupeIntegration()],
      tracesSampleRate: 0,
      beforeSend: (event) => scrub(event),
    });
    for (const e of waiting ?? []) {
      if (e && typeof e === "object" && "measurement" in e) {
        const m = e as { measurement: string; data: Record<string, number | string> };
        Sentry.captureMessage(m.measurement, {
          level: "info",
          extra: m.data,
          tags: { kind: "measurement" },
        });
      } else Sentry.captureException(e);
    }
    waiting = null;
    return true;
  } catch {
    return false;
  }
}
