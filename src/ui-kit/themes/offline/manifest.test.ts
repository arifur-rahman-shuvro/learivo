import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { buildForestManifest } from "./manifest.ts";

const dirs: string[] = [];
function site(files: Record<string, string>) {
  const root = mkdtempSync(join(tmpdir(), "forest-"));
  dirs.push(root);
  for (const [path, body] of Object.entries(files)) {
    const full = join(root, path);
    mkdirSync(join(full, ".."), { recursive: true });
    writeFileSync(full, body);
  }
  return root;
}
afterEach(() => dirs.splice(0).forEach((d) => rmSync(d, { recursive: true, force: true })));

describe("buildForestManifest", () => {
  it("lists every Forest file, the loose texture, sizes and hashes, but nothing else", () => {
    const root = site({
      "themes/forest/light/plate.webp": "aaaa",
      "themes/forest/extras/leaves.webp": "bb",
      "themes/forest/sound/wind.mp3": "c",
      "themes/forest-button-texture.webp": "dd",
      "themes/default-light-home.webp": "not forest",
    });
    const m = buildForestManifest(root);
    expect(m.files.map((f) => f.url)).toEqual([
      "/themes/forest/extras/leaves.webp",
      "/themes/forest/light/plate.webp",
      "/themes/forest/sound/wind.mp3",
      "/themes/forest-button-texture.webp",
    ]);
    expect(m.bytes).toBe(2 + 4 + 1 + 2);
    expect(m.files.every((f) => /^[0-9a-f]{10}$/.test(f.hash))).toBe(true);
  });

  it("changes the version when a picture changes, and only then", () => {
    const a = buildForestManifest(site({ "themes/forest/light/plate.webp": "one" }));
    const same = buildForestManifest(site({ "themes/forest/light/plate.webp": "one" }));
    const changed = buildForestManifest(site({ "themes/forest/light/plate.webp": "two" }));
    expect(same.version).toBe(a.version);
    expect(changed.version).not.toBe(a.version);
  });

  it("copes with a site that has no Forest folder", () => {
    expect(buildForestManifest(site({ "index.html": "x" })).files).toEqual([]);
  });
});
