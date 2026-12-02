import { beforeEach, describe, expect, it, vi } from "vitest";

const sent: unknown[] = [];
const init = vi.fn();
vi.mock("@sentry/browser", () => ({
  init: (o: unknown) => init(o),
  captureException: (e: unknown) => sent.push(e),
  globalHandlersIntegration: () => ({}),
  dedupeIntegration: () => ({}),
}));

beforeEach(() => {
  vi.resetModules();
  sent.length = 0;
  init.mockClear();
});

const fresh = () => import("./monitoring.ts");

describe("monitoring", () => {
  it("does nothing without a DSN", async () => {
    const { startMonitoring, scheduleMonitoring } = await fresh();
    expect(await startMonitoring("")).toBe(false);
    const idle = vi.fn();
    scheduleMonitoring(
      "",
      { addEventListener: vi.fn(), document: { readyState: "complete" } },
      idle,
    );
    expect(idle).not.toHaveBeenCalled();
  });

  it("removes user, request and breadcrumb data from events", async () => {
    const { scrub } = await fresh();
    const e = scrub({
      user: { email: "a@b.c" },
      request: { url: "x" },
      breadcrumbs: [1],
      message: "boom",
    });
    expect(e).toEqual({ message: "boom" });
  });

  it("waits for the page to finish loading and for an idle moment before loading the library", async () => {
    const { scheduleMonitoring } = await fresh();
    let loaded: (() => void) | undefined;
    const win = {
      addEventListener: (_: string, fn: () => void) => (loaded = fn),
      document: { readyState: "loading" },
    };
    const idle = vi.fn();
    scheduleMonitoring("https://k@o.ingest.sentry.io/1", win, idle);
    expect(idle).not.toHaveBeenCalled();
    loaded?.();
    expect(idle).toHaveBeenCalledTimes(1);
    expect(init).not.toHaveBeenCalled();
  });

  it("keeps failures from the waiting period and sends them once reporting is up", async () => {
    const { scheduleMonitoring, reportError, startMonitoring } = await fresh();
    let run: (() => void) | undefined;
    scheduleMonitoring(
      "https://k@o.ingest.sentry.io/1",
      { addEventListener: vi.fn(), document: { readyState: "complete" } },
      (fn) => (run = fn),
    );
    reportError(new Error("early one"));
    reportError(new Error("early two"));
    expect(sent).toHaveLength(0);
    run?.();
    await vi.waitFor(() => expect(init).toHaveBeenCalled());
    await vi.waitFor(() => expect(sent).toHaveLength(2));
    reportError(new Error("later"));
    expect(sent).toHaveLength(3);
    void startMonitoring;
  });

  it("does not collect failures when reporting is off", async () => {
    const { reportError } = await fresh();
    reportError(new Error("nobody listening"));
    expect(sent).toHaveLength(0);
  });
});
