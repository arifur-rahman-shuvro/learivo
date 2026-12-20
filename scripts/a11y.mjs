// Opens the built app in a real browser at phone width, in every theme and mode, and runs the
// accessibility checks including colour contrast (which jsdom cannot do), plus a tap-target
// size check. Only the sign-in screen is reachable without an account. Run after `pnpm build`.
import { BROWSER, engine, reply } from "./browser.mjs";
import { spawn } from "node:child_process";
import { createRequire } from "node:module";
import { readFileSync } from "node:fs";

const axeSource = readFileSync(
  createRequire(import.meta.url).resolve("axe-core/axe.min.js"),
  "utf8",
);
const PORT = 4180;
const server = spawn("npx", ["vite", "preview", "--port", String(PORT), "--strictPort"], {
  stdio: "ignore",
});
const stop = () => server.kill();
process.on("exit", stop);

for (let i = 0; ; i++) {
  try {
    if ((await fetch(`http://localhost:${PORT}/`)).ok) break;
  } catch {
    /* not up yet */
  }
  if (i > 50) throw new Error("Preview server did not start");
  await new Promise((r) => setTimeout(r, 300));
}

const combos = [
  ["default", "light"],
  ["default", "dark"],
  ["forest", "light"],
  ["forest", "dark"],
  ["midnight", "dark"],
  ["storm", "dark"],
  ["snow", "light"],
  ["snow", "dark"],
  // 320 px is what a 400% zoom of a 1280 px window leaves (WCAG 1.4.10 reflow); the last one also
  // asks the browser for reduced motion.
  ["default", "light", 320],
  ["forest", "dark", 320, true],
];
const user = {
  id: "11111111-1111-1111-1111-111111111111",
  aud: "authenticated",
  role: "authenticated",
  email: "e2e@example.test",
  app_metadata: {},
  user_metadata: {},
  created_at: "2026-01-01T00:00:00Z",
};
const session = {
  access_token: "a.b.c",
  token_type: "bearer",
  expires_in: 3600,
  expires_at: Math.floor(Date.now() / 1000) + 3600,
  refresh_token: "r",
  user,
};
const problems = [];
let reduceMotion = false;
const browser = await engine.launch();
try {
  for (const [theme, mode, width = 360, reduce = false] of combos) {
    reduceMotion = reduce;
    const ctx = await browser.newContext({
      viewport: { width, height: 800 },
      reducedMotion: reduce ? "reduce" : "no-preference",
      // The app's offline worker would answer some requests itself, and WebKit cannot intercept those.
      serviceWorkers: "block",
    });
    await ctx.addInitScript(
      ([t, m]) => {
        localStorage.setItem("learivo.theme", t);
        localStorage.setItem("learivo.mode", m);
      },
      [theme, mode],
    );
    // The project settings answer says Google sign-in is on, so its button is on screen and checked too.
    await ctx.route("**/auth/v1/settings", (r) =>
      reply(r, {
        status: 200,
        contentType: "application/json",
        body: JSON.stringify({ external: { google: true, email: true } }),
      }),
    );
    const page = await ctx.newPage();
    page.setDefaultNavigationTimeout(60000); // slow CI runners
    if (BROWSER !== "chromium") {
      // Other engines: say what the page complained about, so a failure can be traced.
      page.on("console", (m) => m.type() === "error" && console.log(`[page error] ${m.text()}`));
      page.on("pageerror", (e) => console.log(`[page exception] ${e.message}`));
      page.on(
        "response",
        (r) =>
          r.status() >= 400 &&
          console.log(`[http ${r.status()}] ${r.request().method()} ${r.url()}`),
      );
      page.on("requestfailed", (r) =>
        console.log(`[request failed] ${r.url()} ${r.failure()?.errorText}`),
      );
    }
    await page.goto(`http://localhost:${PORT}/`, { waitUntil: "networkidle" });
    // A new visitor meets the introduction first. Its question is answered, so the open answer is checked too.
    await page
      .getByRole("heading", { level: 1, name: "Practise the way the exam asks." })
      .waitFor();
    await checkScreen(page, `${theme}/${mode} landing`);
    await page.getByRole("radio", { name: /Left anterior descending/ }).click();
    await page.getByRole("button", { name: "Sure", exact: true }).click();
    await page.getByText(/Not quite: the answer is the right coronary artery/).waitFor();
    await page.waitForTimeout(400);
    await checkScreen(page, `${theme}/${mode} landing, answered`);
    // The tour's four screens, each opened and checked.
    for (const name of [/Build a test/, /Sit an exam/, /Find weak areas/, /Revise/]) {
      await page.getByRole("tab", { name }).click();
      await page.waitForTimeout(350);
      await checkScreen(page, `${theme}/${mode} landing tour, ${name.source}`);
    }
    await page.getByRole("button", { name: "Show answer" }).click();
    await page.getByRole("button", { name: "Good" }).click();
    await checkScreen(page, `${theme}/${mode} landing tour, card rated`);
    await page.getByRole("button", { name: "Sign in" }).first().click();
    await page.getByRole("button", { name: "Continue with Google" }).waitFor();
    await checkScreen(page, `${theme}/${mode} sign-in`);
    await page.getByRole("button", { name: "Forgot password?" }).click();
    await page.getByRole("heading", { name: "Reset your password" }).waitFor();
    await checkScreen(page, `${theme}/${mode} forgot password`);
    await page.getByRole("button", { name: "Sign in", exact: true }).click();
    await page.getByRole("heading", { name: "Sign in to Learivo" }).waitFor();
    // Signed-in screens: the account service is answered by a stand-in (empty account), so the
    // screens render their empty state. Nothing leaves the test browser.
    await ctx.route("**/auth/v1/**", (r) =>
      reply(r, {
        status: 200,
        contentType: "application/json",
        body: JSON.stringify(r.request().url().includes("/user") ? user : session),
      }),
    );
    await ctx.route("**/rest/v1/**", (r) =>
      reply(r, {
        status: 200,
        contentType: "application/json",
        headers: { "content-range": "0-0/0" },
        body: "[]",
      }),
    );
    await page.getByLabel(/email/i).fill("e2e@example.test");
    await page
      .getByLabel(/password/i)
      .first()
      .fill("Password123!");
    await page
      .getByRole("button", { name: /^sign in$/i })
      .first()
      .click();
    await page
      .getByRole("navigation", { name: "Primary" })
      .waitFor()
      .catch(async (e) => {
        const seen = await page.evaluate(() => document.body.innerText.slice(0, 400));
        throw new Error(`${e.message}\nScreen said: ${seen}`);
      });
    for (const route of [
      "home",
      "questions",
      "practice",
      "study",
      "games",
      "games/brain",
      "games/break",
      "games/break/tictactoe",
      "games/break/penalty",
      "games/break/cricket",
      "games/break/pingpong",
      "study",
      "focus",
      "pdf",
      "games/brain/streak",
      "games/brain/boss",
      "games/brain/blitz",
      "games/brain/gap",
      "games/break/racing",
      "review",
      "review/flashcards",
      "review/notes",
      "review/glossary",
      "insights",
    ]) {
      await page.evaluate((r) => (location.hash = `#/${r}`), route);
      await page.waitForSelector("h1");
      await page.waitForTimeout(600);
      await checkScreen(page, `${theme}/${mode} ${route}`);
      if (theme === "default" && mode === "light" && width === 360) await tabWalk(page, route);
    }
    // Study: a running timer, the stats and history views, and the settings dialog.
    await page.evaluate(() => (location.hash = "#/focus"));
    await page.getByRole("button", { name: "Start", exact: true }).click();
    await page.getByRole("timer").waitFor();
    await page.waitForTimeout(900); // let tab and dialog animations finish
    await checkScreen(page, `${theme}/${mode} study timer running`);
    await page.getByRole("radio", { name: "Stats" }).click();
    await page.waitForTimeout(900); // let tab and dialog animations finish
    await checkScreen(page, `${theme}/${mode} study stats`);
    await page.getByRole("radio", { name: "History" }).click();
    await page.waitForTimeout(900); // let tab and dialog animations finish
    await checkScreen(page, `${theme}/${mode} study history`);
    await page.getByRole("radio", { name: "Timer" }).click();
    await page.getByRole("button", { name: "Timer settings" }).click();
    await page.getByRole("dialog").waitFor();
    await page.waitForTimeout(900); // let tab and dialog animations finish
    await checkScreen(page, `${theme}/${mode} study settings`);
    await ctx.close();
  }
} finally {
  await browser.close();
  stop();
}

/** Walks the screen with the Tab key: focus must keep moving (no trap) and must show where it is. */
async function tabWalk(page, route) {
  await page.evaluate(() => document.activeElement?.blur());
  const seen = new Set();
  let stuck = 0;
  let last = "";
  for (let i = 0; i < 60; i++) {
    await page.keyboard.press("Tab");
    const info = await page.evaluate(() => {
      const el = document.activeElement;
      if (!el || el === document.body) return null;
      const cs = getComputedStyle(el);
      const marked = cs.outlineStyle !== "none" || cs.boxShadow !== "none";
      const name = `${el.tagName.toLowerCase()} ${(el.getAttribute("aria-label") || el.textContent || "").trim().slice(0, 25)}`;
      const r = el.getBoundingClientRect();
      const all = [
        ...document.querySelectorAll(
          "a[href], button:not([disabled]), input:not([disabled]):not([type=hidden]), select:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex='-1'])",
        ),
      ].filter((e) => e.getClientRects().length > 0);
      const atEnd = all[all.length - 1] === el;
      return { id: name + `@${Math.round(r.x)},${Math.round(r.y)}`, name, marked, atEnd };
    });
    if (!info) continue; // focus went to the browser or the page itself; the next Tab wraps round
    if (info.id === last) {
      if (info.atEnd) break; // some browsers stay on the last control instead of leaving the page
      if (++stuck >= 3) {
        problems.push(`${route}: keyboard trap at ${info.name}`);
        return;
      }
    } else stuck = 0;
    last = info.id;
    if (!info.marked && BROWSER === "chromium")
      problems.push(`${route}: no visible focus on ${info.name}`);
    seen.add(info.id);
  }
  // Firefox and Safari decide for themselves which controls Tab visits, so the count is only held to in Chromium.
  if (seen.size < 3 && BROWSER === "chromium")
    problems.push(`${route}: Tab reached only ${seen.size} controls`);
}

async function checkScreen(page, label) {
  {
    await page.evaluate(() => document.fonts.ready);
    // Colours are only checked once fades and transitions have finished; mid-fade text can read as
    // low contrast. Endless animations (spinners) are skipped, and the wait is capped.
    await page.evaluate(async () => {
      const finite = () =>
        document
          .getAnimations()
          .filter(
            (a) =>
              a.playState === "running" && a.effect?.getComputedTiming().iterations !== Infinity,
          );
      const stop = Date.now() + 2000;
      while (finite().length && Date.now() < stop) {
        await Promise.race([
          Promise.all(finite().map((a) => a.finished.catch(() => undefined))),
          new Promise((r) => setTimeout(r, 300)),
        ]);
      }
    });
    await page.waitForTimeout(150);
    if ((await page.evaluate(() => typeof window.axe)) === "undefined")
      await page.addScriptTag({ content: axeSource });
    const found = await page.evaluate(async () => {
      const r = await window.axe.run(document.body, {
        runOnly: {
          type: "tag",
          values: ["wcag2a", "wcag2aa", "wcag21a", "wcag21aa", "wcag22aa", "best-practice"],
        },
        rules: { region: { enabled: false } },
      });
      return r.violations.map(
        (v) => `${v.id}: ${v.nodes.map((n) => n.target.join(" ")).join(" | ")}`,
      );
    });
    for (const f of found) problems.push(`${label}: ${f}`);
    const small = await page.evaluate(() =>
      [...document.querySelectorAll("button, a[href], input, select, textarea")]
        .filter((el) => {
          const r = el.getBoundingClientRect();
          const type = el.getAttribute("type");
          const inLabel = el.closest("label") !== null; // the whole label is the tap target
          return r.width > 0 && type !== "hidden" && !inLabel && (r.height < 40 || r.width < 40);
        })
        .map(
          (el) =>
            `${el.tagName.toLowerCase()} "${(el.textContent || el.getAttribute("aria-label") || "").trim().slice(0, 30)}"`,
        ),
    );
    for (const s of small) problems.push(`${label}: tap target under 40px: ${s}`);
    if (reduceMotion) {
      // With reduced motion asked for, nothing on a still screen may keep moving for more than a blink.
      const moving = await page.evaluate(() =>
        document
          .getAnimations()
          .filter(
            (a) => a.playState === "running" && Number(a.effect?.getComputedTiming().duration) > 50,
          )
          .map(
            (a) =>
              `${a.effect?.target?.tagName?.toLowerCase()}.${String(a.effect?.target?.className).slice(0, 40)}`,
          ),
      );
      for (const m of moving) problems.push(`${label}: still animating with reduced motion: ${m}`);
    }
    const over = await page.evaluate(
      () => document.documentElement.scrollWidth - document.documentElement.clientWidth,
    );
    if (over > 0) problems.push(`${label}: page is ${over}px wider than the screen`);
  }
}

if (problems.length) {
  console.error(problems.join("\n"));
  process.exit(1);
}
console.log(
  `Accessibility passed: landing, sign-in and 6 signed-in screens in ${combos.length} theme/mode/width combinations (360 px, and 320 px with reduced motion)`,
);
