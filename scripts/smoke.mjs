// Opens the built app as several phones, a tablet and a desktop and checks the first screen: it
// renders, nothing runs off the side of the screen, and the page logs no errors. Run after
// `pnpm build`. Every profile runs in Chromium: it copies each device's screen size, pixel density,
// touch and browser label, but is NOT the real Safari or Firefox engine.
import { devices } from "playwright";
import { BROWSER, engine, profileFor } from "./browser.mjs";
import { spawn } from "node:child_process";

const PORT = 4179;
const server = spawn("npx", ["vite", "preview", "--port", String(PORT), "--strictPort"], {
  stdio: "ignore",
});
const stop = () => server.kill();
process.on("exit", stop);

async function waitForServer() {
  for (let i = 0; i < 50; i++) {
    try {
      if ((await fetch(`http://localhost:${PORT}/`)).ok) return;
    } catch {
      /* not up yet */
    }
    await new Promise((r) => setTimeout(r, 300));
  }
  throw new Error("Preview server did not start");
}

const problems = [];
let profiles;
try {
  await waitForServer();
  const browser = await engine.launch();
  profiles = [
    ["Pixel 7", devices["Pixel 7"]],
    ["Galaxy S9+", devices["Galaxy S9+"]],
    ["Galaxy S III (small, 360x640)", devices["Galaxy S III"]],
    ["iPhone SE", devices["iPhone SE"]],
    ["iPhone 14 Pro Max", devices["iPhone 14 Pro Max"]],
    ["Pixel 7 landscape", devices["Pixel 7 landscape"]],
    ["iPad Mini", devices["iPad Mini"]],
    ["Desktop 1366x768", { viewport: { width: 1366, height: 768 } }],
    ["Desktop 1920x1080", { viewport: { width: 1920, height: 1080 } }],
  ];
  for (const [name, profile] of profiles) {
    const context = await browser.newContext(profileFor(profile));
    const page = await context.newPage();
    page.setDefaultNavigationTimeout(60000); // slow CI runners
    page.on("pageerror", (e) => problems.push(`${name}: page error: ${e.message}`));
    page.on("console", (m) => {
      if (m.type() === "error") problems.push(`${name}: console error: ${m.text()}`);
    });
    await page.goto(`http://localhost:${PORT}/`, { waitUntil: "networkidle" });
    const heading = await page.locator("h1, h2").first().textContent({ timeout: 5000 });
    if (!heading?.trim()) problems.push(`${name}: no heading on the first screen`);
    const overflow = await page.evaluate(
      () => document.documentElement.scrollWidth - document.documentElement.clientWidth,
    );
    if (overflow > 0) problems.push(`${name}: page is ${overflow}px wider than the screen`);
    console.log(`ok   ${name}`);
    await context.close();
  }
  await browser.close();
} finally {
  stop();
}

if (problems.length) {
  console.error(problems.join("\n"));
  process.exit(1);
}
console.log(`Smoke test passed on ${profiles.length} device profiles in ${BROWSER}`);
