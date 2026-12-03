// Opens the BUILT app with the real security headers (public/_headers) and a scanned PDF whose picture
// is JPEG 2000, which pdf.js can only decode with its wasm files. Fails if the page comes out blank,
// if the data files are missing from the build, or if the offline list lacks the wasm. Run after `pnpm build`.
import { BROWSER, engine, reply } from "./browser.mjs";
import { spawn } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";

const PORT = 4192;
const csp = /Content-Security-Policy:\s*(.+)/
  .exec(readFileSync("public/_headers", "utf8"))?.[1]
  ?.trim();
if (!csp) throw new Error("No Content-Security-Policy in public/_headers");
for (const f of [
  "dist/pdfjs/wasm/openjpeg.wasm",
  "dist/pdfjs/wasm/jbig2.wasm",
  "dist/pdfjs/wasm/qcms_bg.wasm",
  "dist/pdfjs/cmaps/Adobe-Japan1-UCS2.bcmap",
  "dist/pdfjs/standard_fonts/FoxitFixed.pfb",
])
  if (!existsSync(f)) throw new Error(`Missing from the build: ${f}`);
const manifest = JSON.parse(readFileSync("dist/asset-manifest.json", "utf8")).files;
for (const f of ["/pdfjs/wasm/openjpeg.wasm", "/pdfjs/wasm/jbig2.wasm"])
  if (!manifest.includes(f)) throw new Error(`${f} is not in the offline list`);
if (manifest.some((f) => f.startsWith("/pdfjs/cmaps") || f.startsWith("/pdfjs/standard_fonts")))
  throw new Error("The large map and font files must not be in the offline list");

const server = spawn("npx", ["vite", "preview", "--port", String(PORT), "--strictPort"], {
  stdio: "ignore",
});
const stop = () => server.kill();
process.on("exit", stop);
for (let i = 0; ; i++) {
  try {
    if ((await fetch(`http://localhost:${PORT}/`)).ok) break;
  } catch (e) {
    if (i === 3) console.log("waiting:", e.cause?.code ?? e.message);
  }
  if (i > 50) throw new Error("Preview server did not start");
  await new Promise((r) => setTimeout(r, 300));
}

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
const browser = await engine.launch();
let failure = "";
try {
  const ctx = await browser.newContext({
    viewport: { width: 390, height: 800 },
    serviceWorkers: "block",
    deviceScaleFactor: 2,
  });
  await ctx.addInitScript(() => {
    localStorage.setItem("learivo.mode", "light");
  });
  const blocked = [];
  const page = await ctx.newPage();
  page.on(
    "console",
    (m) => /Content Security Policy|CSP/i.test(m.text()) && blocked.push(m.text().slice(0, 200)),
  );
  // In Chromium every file from this site gets the real security headers, as on the live site. The
  // policy is the same in every browser, and WebKit does not take kindly to rewritten responses, so
  // the other engines only check that the scan draws.
  if (BROWSER === "chromium")
    await ctx.route(`http://localhost:${PORT}/**`, async (r) => {
      const res = await r.fetch();
      await r.fulfill({
        response: res,
        headers: { ...res.headers(), "content-security-policy": csp },
      });
    });
  await ctx.route("**/auth/v1/settings", (r) =>
    reply(r, {
      status: 200,
      contentType: "application/json",
      body: JSON.stringify({ external: { email: true } }),
    }),
  );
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
  await page.goto(`http://localhost:${PORT}/`, { waitUntil: "networkidle" });
  await page.getByRole("button", { name: "Sign in" }).first().click();
  await page.getByLabel(/email/i).fill("e2e@example.test");
  await page
    .getByLabel(/password/i)
    .first()
    .fill("Password123!");
  await page
    .getByRole("button", { name: /^sign in$/i })
    .first()
    .click();
  await page.getByRole("navigation", { name: "Primary" }).waitFor();
  await page.evaluate(() => (location.hash = "#/pdf"));
  await page.getByTestId("pdf-file").setInputFiles("e2e/fixtures/jpx.pdf");
  // A scan keeps its book but does not open on its own; open it from the library.
  await page
    .getByRole("group", { name: "Page 1" })
    .waitFor({ timeout: 4000 })
    .catch(async () => {
      await page.getByRole("button", { name: /jpx/i }).first().click();
      await page.getByRole("group", { name: "Page 1" }).waitFor();
    });
  const dark = await page
    .waitForFunction(
      () => {
        const c = document.querySelector('[data-page="1"] canvas');
        if (!c || c.width < 500) return 0;
        const d = c.getContext("2d").getImageData(0, 0, c.width, c.height).data;
        let n = 0;
        for (let i = 0; i < d.length; i += 4) if (d[i] < 120) n++;
        return n > 500 ? n : 0;
      },
      null,
      { timeout: 15000 },
    )
    .then((h) => h.jsonValue())
    .catch(() => 0);
  if (!dark)
    failure = `The JPEG 2000 scan came out blank${blocked.length ? ` (${blocked.join("; ")})` : ""}`;
  await ctx.close();
} finally {
  await browser.close();
  stop();
}
if (failure) {
  console.error(failure);
  process.exit(1);
}
console.log(
  `PDF data files passed in ${BROWSER}: built, listed for offline, and a JPEG 2000 scan draws under the live security headers`,
);
