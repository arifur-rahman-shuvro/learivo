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
