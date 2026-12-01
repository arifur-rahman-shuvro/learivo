// Fails when the files a first visit downloads grow past a budget, so slow phones are not
// quietly made slower. "First visit" = the entry script and the stylesheet linked from index.html
// (lazy chunks such as the PDF reader are loaded only when used). Run after `pnpm build`.
import { readFileSync } from "node:fs";
import { gzipSync } from "node:zlib";

const BUDGET_KB = { script: 135, style: 16 }; // gzip, set a little above the size measured on 2026-12-01
const html = readFileSync("dist/index.html", "utf8");
const found = {
  script: [...html.matchAll(/<script[^>]+src="([^"]+\.js)"/g)].map((m) => m[1]),
  style: [...html.matchAll(/<link[^>]+href="([^"]+\.css)"/g)].map((m) => m[1]),
};
let failed = false;
for (const [kind, files] of Object.entries(found)) {
  const kb = files.reduce((sum, f) => sum + gzipSync(readFileSync(`dist${f}`)).length, 0) / 1024;
  const ok = kb <= BUDGET_KB[kind];
  failed ||= !ok;
  console.log(
    `${ok ? "ok  " : "FAIL"} first-visit ${kind}: ${kb.toFixed(1)} KB gzip (budget ${BUDGET_KB[kind]} KB)`,
  );
}
if (failed) process.exit(1);
