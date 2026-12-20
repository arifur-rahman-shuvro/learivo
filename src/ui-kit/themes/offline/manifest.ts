/**
 * The list of Forest theme files a student can save for offline use. It is made at build time (see
 * vite.config.ts), written to /forest-offline.json, and read by forestOffline.ts. Node only.
 */
import { createHash } from "node:crypto";
import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import { join, sep } from "node:path";

export interface ForestFile {
  /** Absolute path on the site, e.g. /themes/forest/light/plate.webp */
  url: string;
  size: number;
  /** First 10 hex digits of the file's SHA-1: a changed picture gets a new hash. */
  hash: string;
}

export interface ForestManifest {
  /** Changes when any file changes. */
  version: string;
  bytes: number;
  files: ForestFile[];
}

/** Pictures that live next to the themes folder but belong to Forest. */
const LOOSE = ["themes/forest-button-texture.webp"];

function walk(dir: string, out: string[] = []): string[] {
  for (const name of readdirSync(dir).sort()) {
    const full = join(dir, name);
    if (statSync(full).isDirectory()) walk(full, out);
    else out.push(full);
  }
  return out;
}

/** Every file under public/themes/<id>/ (pictures, and recordings if the project has them) plus the loose ones. */
export function buildThemeManifest(
  publicDir: string,
  id: string,
  loose: string[] = [],
): ForestManifest {
  const root = join(publicDir, "themes", id);
  const paths = [
    ...(existsSync(root) ? walk(root) : []),
    ...loose.map((p) => join(publicDir, p)).filter(existsSync),
  ];
  const files: ForestFile[] = paths.map((full) => {
    const data = readFileSync(full);
    return {
      url:
        "/" +
        full
          .slice(publicDir.length + 1)
          .split(sep)
          .join("/"),
      size: data.length,
      hash: createHash("sha1").update(data).digest("hex").slice(0, 10),
    };
  });
  const version = createHash("sha1")
    .update(files.map((f) => `${f.url}:${f.hash}`).join("\n"))
    .digest("hex")
    .slice(0, 12);
  return { version, bytes: files.reduce((n, f) => n + f.size, 0), files };
}

export const buildForestManifest = (publicDir: string) =>
  buildThemeManifest(publicDir, "forest", LOOSE);
export const buildStormManifest = (publicDir: string) => buildThemeManifest(publicDir, "storm");
export const buildSnowManifest = (publicDir: string) => buildThemeManifest(publicDir, "snow");
