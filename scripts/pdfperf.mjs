// Measures how the PDF reader behaves on a mid-range phone: Chromium at phone size with the processor
// slowed 4x. Reports the time to the first readable page, how choppy scrolling is, and how long a
// pinch zoom takes to become sharp. Usage: node scripts/pdfperf.mjs path/to/book.pdf
// (make one with: python3 scripts/make-heavy-pdf.py book.pdf 120). Runs against the dev server (React in development mode), which
// is slower than the real site, so read the numbers as a comparison between two versions.
import { chromium } from "playwright";
import { spawn } from "node:child_process";

const file = process.argv[2];
if (!file) throw new Error("Give the path of a PDF.");
const PORT = 4187;
const BASE = `http://localhost:${PORT}/e2e/index.html`;
const server = spawn(
  process.execPath,
  ["node_modules/vite/bin/vite.js", "--port", String(PORT), "--strictPort"],
  { stdio: "ignore" },
);
process.on("exit", () => server.kill());
for (let i = 0; ; i++) {
  try {
    if ((await fetch(BASE)).ok) break;
  } catch {
    /* not up yet */
  }
  if (i > 80) throw new Error("Dev server did not start");
  await new Promise((r) => setTimeout(r, 300));
}

const browser = await chromium.launch();
const ctx = await browser.newContext({
  viewport: { width: 360, height: 740 },
  deviceScaleFactor: 2.75,
  isMobile: true,
  hasTouch: true,
});
await ctx.addInitScript(() => {
  window.__long = [];
  new PerformanceObserver((l) =>
    l.getEntries().forEach((e) => window.__long.push(e.duration)),
  ).observe({
    entryTypes: ["longtask"],
  });
});
const page = await ctx.newPage();
page.setDefaultTimeout(60000);
const cdp = await ctx.newCDPSession(page);
await page.goto(`${BASE}#/study`, { waitUntil: "networkidle" });
await page.getByRole("button", { name: /PDF reader/ }).click();
await page.getByTestId("pdf-file").setInputFiles(file);
await cdp.send("Emulation.setCPUThrottlingRate", { rate: 4 });
await page.waitForTimeout(500);
const longTotal = () =>
  page.evaluate(() => window.__long.reduce((a, b) => a + Math.max(0, b - 50), 0));
const resetLong = () => page.evaluate(() => (window.__long = []));

// 1. Opening: from the book appearing to its first page holding ink.
const t0 = Date.now();
const opened = await page
  .getByRole("group", { name: "Page 1" })
  .waitFor({ timeout: 4000 })
  .then(
    () => true,
    () => false,
  );
if (!opened) {
  // The book was added but not opened: open it from the library.
  await page
    .getByRole("button", { name: /heavy|book|Open/i })
    .first()
    .click();
  await page.getByRole("group", { name: "Page 1" }).waitFor();
}
const sharp = (n) =>
  page.waitForFunction((k) => {
    const c = document.querySelector(`[data-page="${k}"] canvas`);
    const t = true;
    if (!c || !c.width || !t) return false;
    const d = c.getContext("2d").getImageData(0, 0, c.width, Math.min(c.height, 200)).data;
    for (let i = 0; i < d.length; i += 4) if (d[i] < 140) return true;
    return false;
  }, n);
await sharp(1);
const openMs = Date.now() - t0 - (opened ? 0 : 4000); // the 4 s wait for a book that did not open itself is not the reader's

const profile = process.env.PROFILE === "1";
if (profile) {
  await cdp.send("Profiler.enable");
  await cdp.send("Profiler.setSamplingInterval", { interval: 500 });
  await cdp.send("Profiler.start");
}
// 2. Scrolling: swipe down through 30 screens, counting frames that took over 50 ms.
await resetLong();
const frames = await page.evaluate(
  () =>
    new Promise((done) => {
      const el = document.querySelector(".pdf-scroller");
      const gaps = [];
      let last = performance.now();
      let steps = 0;
      const tick = (t) => {
        gaps.push(t - last);
        last = t;
        el.scrollTop += 38; // about 2300 px per second at 60 fps
        if (++steps < 360) requestAnimationFrame(tick);
        else done(gaps);
      };
      requestAnimationFrame(tick);
    }),
);
if (profile) {
  const { profile: prof } = await cdp.send("Profiler.stop");
  const self = new Map();
  const byId = new Map(prof.nodes.map((n) => [n.id, n]));
  prof.samples.forEach((id, i) => {
    const n = byId.get(id);
    const key = `${n.callFrame.functionName || "(anon)"} ${n.callFrame.url.split("/").slice(-1)[0].slice(0, 40)}:${n.callFrame.lineNumber}`;
    self.set(key, (self.get(key) ?? 0) + (prof.timeDeltas[i] ?? 0));
  });
  const top = [...self.entries()].sort((a, b) => b[1] - a[1]).slice(0, 14);
  console.log(top.map(([k, v]) => `${(v / 1000).toFixed(0).padStart(6)} ms  ${k}`).join("\n"));
}
const scrollBlock = Math.round(await longTotal());
// After the fling: how long until the page on screen is drawn.
const tSettle = Date.now();
await page.waitForFunction(() => {
  const el = document.querySelector(".pdf-scroller").getBoundingClientRect();
  for (const pg of document.querySelectorAll("[data-page]")) {
    const r = pg.getBoundingClientRect();
    if (r.bottom > el.top + 100 && r.top < el.bottom - 100) {
      const c = pg.querySelector("canvas");
      if (!c || c.width < r.width * 1.5) return false; // not yet drawn sharp (a fresh canvas is 300 wide)
    }
  }
  return true;
});
const settleMs = Date.now() - tSettle;
// Reading pace: a steady scroll of about 600 px per second, 5 screens.
await resetLong();
const calm = await page.evaluate(
  () =>
    new Promise((done) => {
      const el = document.querySelector(".pdf-scroller");
      const gaps = [];
      let last = performance.now();
      let steps = 0;
      const tick = (t) => {
        gaps.push(t - last);
        last = t;
        el.scrollTop += 10;
        if (++steps < 360) requestAnimationFrame(tick);
        else done(gaps);
      };
      requestAnimationFrame(tick);
    }),
);
const calmSlow = calm.filter((g) => g > 50).length;
const calmBlock = Math.round(await longTotal());
const slow = frames.filter((g) => g > 50).length;
const worst = Math.round(Math.max(...frames));
await page.waitForTimeout(1500);
const live = await page.evaluate(() => {
  const cs = [...document.querySelectorAll(".pdf-canvas")].filter((c) => c.width > 0);
  return {
    canvases: cs.length,
    megapixels: +(cs.reduce((a, c) => a + c.width * c.height, 0) / 1e6).toFixed(1),
    textSpans: document.querySelectorAll(".textLayer span").length,
  };
});

// 3. Pinch: two fingers spread to 2x, then how long until the pages are sharp at the new size.
await page.evaluate(() => (document.querySelector(".pdf-scroller").scrollTop = 0));
await page.waitForTimeout(1500);
await resetLong();
const pt = (x, y, id) => ({ x, y, id });
await cdp.send("Input.dispatchTouchEvent", {
  type: "touchStart",
  touchPoints: [pt(150, 400, 1), pt(210, 400, 2)],
});
const p0 = Date.now();
await page.evaluate(() => {
  window.__gaps = [];
  let last = performance.now();
  const tick = (t) => {
    window.__gaps.push(t - last);
    last = t;
    if (!window.__stopGaps) requestAnimationFrame(tick);
  };
  requestAnimationFrame(tick);
});
// 60 moves, 12 ms apart (a finger reports about this often), growing to about 3x.
for (let i = 1; i <= 60; i++) {
  await cdp.send("Input.dispatchTouchEvent", {
    type: "touchMove",
    touchPoints: [pt(150 - i * 1.4, 400, 1), pt(210 + i * 1.4, 400, 2)],
  });
  await page.waitForTimeout(12);
}
const pinchGaps = await page.evaluate(() => {
  window.__stopGaps = true;
  return window.__gaps;
});
await cdp.send("Input.dispatchTouchEvent", { type: "touchEnd", touchPoints: [] });
const pinchMs = Date.now() - p0;
await page.waitForFunction(
  () => {
    const pg = document.querySelector('[data-page="1"]');
    const c = pg?.querySelector("canvas");
    if (!pg || !c) return false;
    const css = pg.getBoundingClientRect().width;
    // Sharp: at least 1.5 picture pixels per screen pixel across, and drawn at this zoom.
    return css > 700 && c.width >= css * 1.5;
  },
  null,
  { timeout: 30000 },
);
const sharpAfterMs = Date.now() - p0 - pinchMs;
const pinchBlock = Math.round(await longTotal());
const zoom = await page.evaluate(
  () => document.querySelector('[data-page="1"]').getBoundingClientRect().width,
);

console.log(
  JSON.stringify(
    {
      openMs,
      settleAfterFlingMs: settleMs,
      readingPace: { slowFrames: calmSlow, blockedMs: calmBlock },
      scroll: { slowFrames: slow, worstFrameMs: worst, blockedMs: scrollBlock, ...live },
      pinch: {
        slowFrames: pinchGaps.filter((g) => g > 50).length,
        worstFrameMs: Math.round(Math.max(...pinchGaps)),
        fingersMs: pinchMs,
        sharpAfterMs,
        blockedMs: pinchBlock,
        pageWidthPx: Math.round(zoom),
      },
    },
    null,
    1,
  ),
);
await browser.close();
process.exit(0);
