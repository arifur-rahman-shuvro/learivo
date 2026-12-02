// Which browser engine the checks run in. Default Chromium; CI also runs Firefox and WebKit
// (the engine behind Safari on iPhone) with BROWSER=firefox or BROWSER=webkit.
import { chromium, firefox, webkit } from "playwright";

export const BROWSER = process.env.BROWSER ?? "chromium";
const engines = { chromium, firefox, webkit };
if (!engines[BROWSER]) throw new Error(`Unknown BROWSER "${BROWSER}"`);
export const engine = engines[BROWSER];

/** Firefox cannot emulate a phone screen (isMobile); it keeps the size and pixel density. */
export function profileFor(profile = {}) {
  if (BROWSER !== "firefox") return profile;
  const { isMobile, ...rest } = profile;
  void isMobile;
  return rest;
}

const CORS = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers": "*",
  "access-control-allow-methods": "*",
  "access-control-expose-headers": "*",
};

/** Answers a mocked network call. WebKit insists on CORS headers for a cross-origin answer. */
export function reply(route, init) {
  if (route.request().method() === "OPTIONS") return route.fulfill({ status: 204, headers: CORS });
  return route.fulfill({ ...init, headers: { ...CORS, ...init.headers } });
}
