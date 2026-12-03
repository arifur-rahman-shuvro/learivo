# PDF reader

Study > **PDF reader** (`#/pdf`, reader `#/pdf/<id>`). Built on pdf.js (`pdfjs-dist`).

## Design choices

- **Device-only storage.** Books can be hundreds of MB, so they live in IndexedDB on the phone (one database per signed-in user), with position, highlights and bookmarks next to each book. They are not uploaded, synced or in backups; the screen says so. The app asks the browser to keep the storage (`navigator.storage.persist`).
- **Engine behind an interface** (`engine/types.ts`). Screens never touch pdf.js, so tests use a fake; the real engine is a lazy chunk (about 130 KB gzip) plus a same-origin worker file.
- **Only pages near the screen exist.** Page sizes are read in the background; pages within 1.5 screens are drawn (canvas capped at 12 million pixels), the rest are spacers. Selectable text is pdf.js's text layer.
- **Highlights and search marks** are stored as fractions of the page, so they survive zoom and rotation.
- **Security rules** (`public/_headers`): worker and scripts from this site only. One addition: `'wasm-unsafe-eval'` in `script-src`, which lets WebAssembly run (pdf.js needs it for JPEG 2000 and JBIG2 scans) and nothing else; it is not `unsafe-eval`. `pnpm pdfdata` opens a JPEG 2000 scan in the built site under the real headers, and fails if the policy blocks it (tried both ways).
- **Data files** (`vite.config.ts`, plugin `learivo-pdfjs-data`): the wasm decoders, character maps and standard fonts are served from `/pdfjs/` on this site, copied from the installed pdfjs-dist so versions match. The three wasm files (about 420 KB) are in the offline list; the larger maps and fonts are fetched when a PDF needs them, so offline a PDF that needs them still draws as before.
- **Offline:** the service worker precaches the engine and worker with the rest of the app.

- **Selection:** pdf.js positions invisible text through CSS variables, so the reader ships those rules (`ui/pdf.css`); the selection and saved highlights are slimmed to the letters (`marks.ts` `tighten`).

## Known limits

- Before 2026-12-03 JPEG 2000 and JBIG2 scans came out as blank pages; fixed (see above). A PDF that needs the large character maps or fonts, opened offline for the first time, may still draw imperfectly.
- Search marks skip words split across two lines; scanned PDFs have no text to search or select.
- Real-phone feel (touch selection handles, pinch smoothness, very large books) has been checked only in desktop Chromium emulation.

## Tests

`src/modules/pdf/**/*.test.*` (maths, store, screens with the fake engine) and the PDF steps of `scripts/e2e.mjs` (real pdf.js, a real PDF and a locked PDF, axe checks).

## Speed (2026-12-03)

How pages are drawn, and why:

- **Drawing queue** (`engine/renderQueue.ts`): two pages at a time, the page nearest the reader first, text layers after pictures. Drawing six at once made scrolling stutter.
- **Fast scroll pauses drawing**: above about 1.2 screen pixels per millisecond nothing new starts; it resumes when the scroll slows or stops (about a third of a second to a sharp page).
- **Pinch** stretches the pages on the graphics chip while the fingers move, and lays out and redraws once when they lift. Before, every finger movement re-laid out and re-rendered every page.
- **Redraws never go blank**: on zoom or theme change the new picture is drawn out of sight and swapped in. Night and sepia are baked into the picture where the browser allows (Chrome, Firefox), not applied as a live filter on every page; Safari keeps the live filter.
- **Less on every page**: four pages nearby instead of six, at most 8 million pixels each, no blending layer or ink layer unless the page has highlights or writing, `contain: strict` on each page, and steady callbacks so a page is not redrawn when something else changes.

Measured with `scripts/pdfperf.mjs` (phone-size Chromium, processor slowed 4x, development build; numbers compare two versions, they are not phone speeds). A 120-page text book and a 60-page scan, two runs each, before then after:

|                                          | before         | after                |
| ---------------------------------------- | -------------- | -------------------- |
| Fast scroll, frames over 50 ms (of 360)  | 44 to 61       | 0 to 2               |
| Fast scroll, time blocked                | 800 to 1200 ms | about 0 to 25 ms     |
| Pinch with fingers moving, worst frame   | up to 83 ms    | 17 to 50 ms          |
| Pages in memory (canvases / megapixels)  | 6 / 6.3        | 4 to 5 / 4.2 to 5.2  |
| Steady reading scroll, frames over 50 ms | 9 to 15        | 10 to 14 (no change) |
| Sharp page after a fast scroll stops     | n/a            | about 250 to 400 ms  |
| Sharp page after a pinch                 | 260 to 380 ms  | about 500 ms         |

So: fast scrolling and pinching are smooth, memory is lower, ordinary reading scroll is unchanged, and the cost is that after a fling the page takes a moment to appear and a pinch takes a little longer to turn sharp. Not measured: a real phone, a real stylus.
