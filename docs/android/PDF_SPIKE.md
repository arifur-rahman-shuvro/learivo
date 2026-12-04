# PDF spike report (Phase 1.6)

Date: 2026-12-04. Package: `pdfrx` 3.2.0 (PDFium based, Android supported, needs Flutter 3.50 / Dart 3.14, which matches our toolchain). Licence: not confirmed from the sources I could reach; **check before release (R18)**.

## What was proven in CI (real runs)

| Capability                                                                                        | Result                             |
| ------------------------------------------------------------------------------------------------- | ---------------------------------- |
| Package resolves and the debug APK builds with it                                                 | Yes                                |
| Open a PDF from bytes, read page text and per-character boxes (`loadText`, `charRects`) in a test | Yes (test passes on the CI runner) |
| `PdfViewer` with `PdfTextSelectionParams`, `PdfTextSearcher` and `pagePaintCallbacks` compiles    | Yes (`flutter analyze` clean)      |

## Not proven (needs a phone)

Selection feel and handles on touch, search highlight look, drawing a highlight from a selection, pen drawing without fighting pan and zoom, performance on large or scanned PDFs, Bangla text in PDFs.

## Gap against the web reader

The package documents search highlights and a paint hook, but I found **no general highlight or annotation API**. Highlights (6 colours) and the pen must be our own layer: store strokes and highlight rectangles (from `charRects` of a selection) per page in the local database and draw them in `pagePaintCallbacks`. Pen input must not conflict with the viewer's pan and zoom, which is the main unknown.

## Decision

**Conditional go.** Use `pdfrx` for rendering, selection and search; build highlight and pen as our own overlay. The spike screen is at route `/spike/pdf`. Final go/no-go for the pen waits for a phone test; fallback stays a WebView with pdf.js (R3).
