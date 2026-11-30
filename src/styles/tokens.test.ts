import { readdirSync, readFileSync, statSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";

const root = join(__dirname, "..");
const files = (dir: string): string[] =>
  readdirSync(dir).flatMap((n) => {
    const p = join(dir, n);
    if (statSync(p).isDirectory()) return files(p);
    return /\.tsx$/.test(n) && !/\.test\./.test(n) ? [p] : [];
  });

describe("colour classes", () => {
  const theme = readFileSync(join(root, "styles/theme.css"), "utf8");
  const defined = new Set([...theme.matchAll(/--color-([a-z0-9-]+)\s*:/g)].map((m) => m[1]!));
  const families = new Set([
    "surface",
    "line",
    "accent",
    "muted",
    "danger",
    "success",
    "warning",
    "fg",
    "focus",
    "on",
  ]);
  const use =
    /(?<![\w-])(?:bg|text|border|ring|fill|stroke|divide|outline|from|to|via)-([a-z][a-z0-9-]*)(?:\/\d+)?/g;

  it("every colour class names a colour that exists in theme.css (an unknown one paints nothing)", () => {
    const bad: string[] = [];
    for (const f of files(root)) {
      const src = readFileSync(f, "utf8");
      for (const m of src.matchAll(use)) {
        const name = m[1]!;
        if (!families.has(name.split("-")[0]!)) continue;
        if (!defined.has(name)) bad.push(`${f.replace(root + "/", "")}: ${m[0]}`);
      }
    }
    expect(bad).toEqual([]);
  });
});
