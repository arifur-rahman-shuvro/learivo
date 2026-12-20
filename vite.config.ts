/// <reference types="vitest/config" />
import { defineConfig, type Plugin } from "vite";
import react from "@vitejs/plugin-react";
import tailwindcss from "@tailwindcss/vite";
import { createHash } from "node:crypto";
import { cpSync, existsSync, readFileSync, statSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join, normalize, sep } from "node:path";
import { fileURLToPath, URL } from "node:url";
import { themeToCss } from "./src/ui-kit/themes/css.ts";
import { motionToCss } from "./src/motion/tokens.ts";
import {
  buildForestManifest,
  buildSnowManifest,
  buildStormManifest,
} from "./src/ui-kit/themes/offline/manifest.ts";

/** Serves the compiled theme tokens as a virtual CSS module. */
function themeCss(): Plugin {
  const id = "virtual:learivo-theme.css";
  return {
    name: "learivo-theme-css",
    resolveId: (source) => (source === id ? "\0" + id : null),
    load: (loaded) => (loaded === "\0" + id ? themeToCss() + "\n" + motionToCss() : null),
  };
}

/**
 * pdf.js needs three sets of data files to draw some PDFs: wasm decoders (JPEG 2000 and JBIG2 scans,
 * colour profiles), character maps and standard fonts. Without them such pages come out blank or with
 * wrong letters. They are served from this site (the security rules allow nothing else) under /pdfjs/,
 * straight from the installed pdfjs-dist so the versions always match. The small wasm files are in the
 * build list, so the offline copy has them; the larger maps and fonts are fetched when a PDF needs them.
 */
function pdfjsData(): Plugin {
  const root = dirname(createRequire(import.meta.url).resolve("pdfjs-dist/package.json"));
  const wasm = ["jbig2.wasm", "openjpeg.wasm", "qcms_bg.wasm"];
  const types: Record<string, string> = {
    ".wasm": "application/wasm",
    ".bcmap": "application/octet-stream",
  };
  return {
    name: "learivo-pdfjs-data",
    configureServer(server) {
      server.middlewares.use("/pdfjs/", (req, res, next) => {
        const rel = normalize(decodeURIComponent((req.url ?? "").split("?")[0] ?? "")).replace(
          /^[/\\]+/,
          "",
        );
        const [dir] = rel.split(sep);
        const file = join(root, rel);
        if (
          !["wasm", "cmaps", "standard_fonts"].includes(dir ?? "") ||
          !file.startsWith(root + sep)
        )
          return next();
        if (!existsSync(file) || !statSync(file).isFile()) return next();
        const ext = file.slice(file.lastIndexOf("."));
        res.setHeader("Content-Type", types[ext] ?? "application/octet-stream");
        res.end(readFileSync(file));
      });
    },
    generateBundle() {
      for (const name of wasm) {
        this.emitFile({
          type: "asset",
          fileName: `pdfjs/wasm/${name}`,
          source: readFileSync(join(root, "wasm", name)),
        });
      }
    },
    writeBundle(options) {
      const out = options.dir ?? "dist";
      for (const dir of ["cmaps", "standard_fonts"]) {
        if (existsSync(join(root, dir)))
          cpSync(join(root, dir), join(out, "pdfjs", dir), { recursive: true });
      }
    },
  };
}

/**
 * Writes asset-manifest.json: the list of every file in this build. The service worker caches
 * them all when it installs, so the whole app opens offline.
 */
function assetManifest(): Plugin {
  return {
    name: "learivo-asset-manifest",
    apply: "build",
    generateBundle(_options, bundle) {
      const files = [
        "/",
        "/manifest.webmanifest",
        "/favicon.svg",
        "/theme-init.js",
        "/icon-192.png",
        "/icon-512.png",
        "/apple-touch-icon.png",
        ...Object.keys(bundle).map((name) => `/${name}`),
      ];
      const build = createHash("sha256")
        .update(files.join("\n") + Object.keys(bundle).join())
        .digest("hex")
        .slice(0, 12);
      this.emitFile({
        type: "asset",
        fileName: "asset-manifest.json",
        source: JSON.stringify({ build, files }, null, 2),
      });
    },
  };
}

/**
 * Writes forest-offline.json: the Forest theme's pictures with sizes and hashes. They are not in the
 * service worker's install list (4 MB is a lot to push on everyone), so the Forest settings offer
 * them as an optional download (see src/ui-kit/themes/offline/forestOffline.ts). Served in dev too.
 */
function themeOffline(id: string, build: (publicDir: string) => unknown): Plugin {
  const publicDir = fileURLToPath(new URL("./public", import.meta.url));
  const file = `${id}-offline.json`;
  return {
    name: `learivo-${id}-offline`,
    configureServer(server) {
      server.middlewares.use((req, res, next) => {
        if (req.url?.split("?")[0] !== `/${file}`) return next();
        res.setHeader("Content-Type", "application/json");
        res.end(JSON.stringify(build(publicDir)));
      });
    },
    generateBundle() {
      this.emitFile({ type: "asset", fileName: file, source: JSON.stringify(build(publicDir)) });
    },
  };
}

export default defineConfig({
  plugins: [
    react(),
    tailwindcss(),
    themeCss(),
    pdfjsData(),
    assetManifest(),
    themeOffline("forest", buildForestManifest),
    themeOffline("storm", buildStormManifest),
    themeOffline("snow", buildSnowManifest),
  ],
  resolve: {
    alias: { "@": fileURLToPath(new URL("./src", import.meta.url)) },
  },
  build: {
    rolldownOptions: {
      output: {
        // Libraries change rarely, so keeping them in their own files lets the browser (and the
        // offline cache) reuse them when only the app's own code changes.
        codeSplitting: {
          groups: [
            { name: "supabase", test: /node_modules[\\/]@supabase/ },
            { name: "react", test: /node_modules[\\/](react|react-dom|scheduler)[\\/]/ },
          ],
        },
      },
    },
  },
  test: {
    environment: "jsdom",
    include: ["src/**/*.test.{ts,tsx}"],
    coverage: {
      provider: "v8",
      include: ["src/**/*.{ts,tsx}"],
      // The WebGL engine only runs in a real browser (checked by screenshot), not in jsdom.
      exclude: [
        "src/**/*.test.*",
        "src/testing/**",
        "src/ui-kit/themes/scenes/forest/engine.ts",
        // Web Audio code: it needs a sound device, so it is checked by an offline render, not in jsdom.
        "src/ui-kit/themes/sound/voices.ts",
        "src/ui-kit/themes/sound/ambience.ts",
        "src/ui-kit/themes/sound/soundEngine.ts",
        "src/ui-kit/themes/scenes/midnight/skyRender.ts",
        "src/ui-kit/themes/scenes/storm/stormRender.ts",
        "src/ui-kit/themes/scenes/snow/snowRender.ts",
        "src/ui-kit/themes/sound/snowSound.ts",
        "src/ui-kit/themes/sound/stormSound.ts",
      ],
      reporter: ["text-summary", "json-summary"],
      // A floor a little under what was measured on 2026-11-22 (lines 81, branches 72), so it can only go up.
      thresholds: { lines: 78, statements: 75, functions: 70, branches: 68 },
    },
  },
});
