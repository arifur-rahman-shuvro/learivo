// Makes the preview pictures shown in Settings, Appearance: each theme and mode, on four real
// screens, with sample data. Output: public/themes/<theme>-<mode>-<screen>.webp (about 280 px wide).
// Run it after a visual change to a theme: `pnpm theme-shots` (or `pnpm theme-shots <theme>`). Needs Python with Pillow to shrink
// the pictures. Uses the test-only entry e2e/main.tsx, so no account or network is needed.
import { chromium } from "playwright";
import { spawn, execFileSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const PORT = 4187;
const BASE = `http://localhost:${PORT}/e2e/index.html`;
const server = spawn("npx", ["vite", "--port", String(PORT), "--strictPort"], { stdio: "ignore" });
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

// `pnpm theme-shots midnight` makes the pictures for one theme only.
const only = process.argv[2];
const combos = [
  ["default", "light"],
  ["default", "dark"],
  ["forest", "light"],
  ["forest", "dark"],
  ["midnight", "dark"],
  ["storm", "dark"],
  ["snow", "light"],
  ["snow", "dark"],
].filter(([t]) => !only || t === only);
const screens = [
  ["home", "#/home"],
  ["practice", "#/practice"],
  ["review", "#/review"],
  ["progress", "#/insights"],
];
const out = "public/themes";
mkdirSync(out, { recursive: true });
const tmp = mkdtempSync(join(tmpdir(), "themes-"));
const browser = await chromium.launch();

for (const [theme, mode] of combos) {
  const ctx = await browser.newContext({
    viewport: { width: 390, height: 780 },
    deviceScaleFactor: 2,
  });
  await ctx.addInitScript(
    ([t, m]) => {
      localStorage.setItem("learivo.theme", t);
      localStorage.setItem("learivo.mode", m);
      // The pictures show a calm, finished screen: no motion.
      document.addEventListener("DOMContentLoaded", () => {
        const s = document.createElement("style");
        s.textContent = "*,*::before,*::after{animation:none!important;transition:none!important}";
        document.head.append(s);
      });
    },
    [theme, mode],
  );
  const page = await ctx.newPage();
  await page.goto(`${BASE}#/questions`, { waitUntil: "networkidle" });
  const records = Array.from({ length: 8 }, (_, n) => ({
    type: "sba",
    stem: `Which statement is correct in case ${n + 1}?`,
    explanation: "Because it is.",
    options: [{ text: "Right", correct: true }, { text: "Wrong A" }, { text: "Wrong B" }],
    subject: ["Anatomy", "Physiology", "Medicine"][n % 3],
    tags: ["demo"],
  }));
  await page.getByRole("button", { name: "Add question" }).first().click();
  await page.getByRole("button", { name: /Paste what AI gave you/ }).click();
  await page
    .locator("textarea")
    .first()
    .fill(JSON.stringify({ questions: records }));
  await page.getByRole("button", { name: "Check questions" }).click();
  await page.getByRole("button", { name: "Import 8 questions" }).click();
  await page.getByText("8 questions").first().waitFor();
  await page.goto(`${BASE}#/practice`);
  await page.getByRole("button", { name: /^Quick 10/ }).click();
  for (let n = 1; n <= 8; n++) {
    await page.getByText(`Question ${n} of 8`).first().waitFor();
    await (
      n % 3 === 0 ? page.getByText(/^Wrong/).first() : page.getByText("Right", { exact: true })
    ).click();
    if (n < 8) await page.getByRole("button", { name: "Next" }).click();
  }
  await page
    .getByRole("button", { name: /Finish|Submit/ })
    .first()
    .click();
  await page.getByRole("button", { name: "Submit", exact: true }).click();
  await page.getByText("Percentage").first().waitFor();
  for (const [name, hash] of screens) {
    await page.evaluate((h) => (location.hash = h), hash);
    await page.evaluate(() => document.fonts.ready);
    await page.waitForTimeout(900);
    await page.evaluate(() => window.scrollTo(0, 0));
    await page.screenshot({ path: join(tmp, `${theme}-${mode}-${name}.png`) });
  }
  await ctx.close();
  console.log(`${theme} ${mode}: done`);
}
await browser.close();
server.kill();

execFileSync(
  "python3",
  [
    "-c",
    `import sys,glob,os
from PIL import Image
for f in glob.glob(sys.argv[1]+"/*.png"):
    im=Image.open(f).convert("RGB"); w=280; h=round(im.height*w/im.width)
    im.resize((w,h),Image.LANCZOS).save(os.path.join(sys.argv[2],os.path.basename(f)[:-4]+".webp"),"WEBP",quality=72,method=6)`,
    tmp,
    out,
  ],
  { stdio: "inherit" },
);
rmSync(tmp, { recursive: true, force: true });
console.log("Pictures written to", out);
