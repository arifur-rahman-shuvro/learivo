import { describe, expect, it, vi } from "vitest";
import { SAMPLE_RATE, startVitals } from "./vitals.ts";

function harness(random = 0) {
  const feeds: Record<string, (e: never[]) => void> = {};
  const report = vi.fn();
  let hide: () => void = () => undefined;
  startVitals({
    random: () => random,
    observe: (type, on) => {
      feeds[type] = on as never;
    },
    onHide: (fn) => (hide = fn),
    report,
    context: () => ({ screen: "phone", connection: "4g" }),
  });
  return { feeds, report, hide: () => hide() };
}

describe("web vitals", () => {
  it("reports the latest LCP, summed layout shift and slowest interaction once, on hide", () => {
    const h = harness();
    h.feeds["largest-contentful-paint"]!([{ startTime: 900.4 }, { startTime: 2100.6 }] as never);
    h.feeds["layout-shift"]!([
      { startTime: 1, value: 0.02 },
      { startTime: 2, value: 0.05, hadRecentInput: true },
      { startTime: 3, value: 0.03 },
    ] as never);
    h.feeds["event"]!([
      { startTime: 5, duration: 80, interactionId: 1 },
      { startTime: 6, duration: 240, interactionId: 2 },
      { startTime: 7, duration: 500 }, // not an interaction
    ] as never);
    expect(h.report).not.toHaveBeenCalled();
    h.hide();
    h.hide();
    expect(h.report).toHaveBeenCalledTimes(1);
    expect(h.report).toHaveBeenCalledWith("web-vitals", {
      cls: 0.05,
      lcp: 2101,
      inp: 240,
      screen: "phone",
      connection: "4g",
    });
  });

  it("leaves out numbers the browser could not measure", () => {
    const h = harness();
    h.hide();
    expect(h.report).toHaveBeenCalledWith("web-vitals", {
      cls: 0,
      screen: "phone",
      connection: "4g",
    });
  });

  it("measures only a small share of visits", () => {
    const h = harness(SAMPLE_RATE + 0.01);
    h.hide();
    expect(h.report).not.toHaveBeenCalled();
    expect(Object.keys(h.feeds)).toHaveLength(0);
  });
});
