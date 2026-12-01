# PDF reader

Study > **PDF reader** (`#/pdf`, reader `#/pdf/<id>`). Built on pdf.js (`pdfjs-dist`).

## Design choices

- **Device-only storage.** Books can be hundreds of MB, so they live in IndexedDB on the phone (one database per signed-in user), with position, highlights and bookmarks next to each book. They are not uploaded, synced or in backups; the screen says so. The app asks the browser to keep the storage (`navigator.storage.persist`).
- **Engine behind an interface** (`engine/types.ts`). Screens never touch pdf.js, so tests use a fake; the real engine is a lazy chunk (about 130 KB gzip) plus a same-origin worker file.
- **Only pages near the screen exist.** Page sizes are read in the background; pages within 1.5 screens are drawn (canvas capped at 12 million pixels), the rest are spacers. Selectable text is pdf.js's text layer.
- **Highlights and search marks** are stored as fractions of the page, so they survive zoom and rotation.
- **Security rules** (`public/_headers`) are unchanged: worker and scripts from this site only. Verified against the real policy in a built copy.
- **Offline:** the service worker precaches the engine and worker with the rest of the app.

- **Selection:** pdf.js positions invisible text through CSS variables, so the reader ships those rules (`ui/pdf.css`); the selection and saved highlights are slimmed to the letters (`marks.ts` `tighten`).

## Known limits

- JPEG 2000 images and PDFs that need non-embedded or CJK fonts may draw imperfectly (wasm and font data files are not shipped).
- Search marks skip words split across two lines; scanned PDFs have no text to search or select.
- Real-phone feel (touch selection handles, pinch smoothness, very large books) has been checked only in desktop Chromium emulation.

## Tests

`src/modules/pdf/**/*.test.*` (maths, store, screens with the fake engine) and the PDF steps of `scripts/e2e.mjs` (real pdf.js, a real PDF and a locked PDF, axe checks).
