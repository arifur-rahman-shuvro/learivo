// Highlight geometry for the PDF reader. `tighten` is a port of marks.ts, tested against the web code.
import 'insights.dart' show sortedStable;

/// A box on a page as fractions (0 to 1) of the page width and height, so it survives zoom.
class PageRect {
  const PageRect(this.x, this.y, this.w, this.h);
  final double x, y, w, h;
}

const highlightColors = ['yellow', 'green', 'blue', 'pink', 'orange', 'purple'];

/// Translucent marker colours, as 0xAARRGGBB.
const highlightArgb = {
  'yellow': 0x66FFD60A,
  'green': 0x6634C759,
  'blue': 0x660A84FF,
  'pink': 0x66FF6BA8,
  'orange': 0x66FF9500,
  'purple': 0x66AF52DE,
};

/// A text box is as tall as the whole font, which looks fat as a highlight. Shrink each box to
/// roughly the letters and join boxes on the same line, so a marked line looks like a marker stroke.
List<PageRect> tighten(List<PageRect> boxes) {
  final slim = sortedStable([for (final r in boxes) PageRect(r.x, r.y + r.h * 0.17, r.w, r.h * 0.7)], (a, b) {
    final c = a.y.compareTo(b.y);
    return c != 0 ? c : a.x.compareTo(b.x);
  });
  final out = <PageRect>[];
  for (final r in slim) {
    if (out.isNotEmpty) {
      final last = out.last;
      if ((last.y - r.y).abs() < r.h * 0.4 && r.x <= last.x + last.w + r.h * 0.8) {
        final right = last.x + last.w > r.x + r.w ? last.x + last.w : r.x + r.w;
        out[out.length - 1] = PageRect(last.x, last.y, right - last.x, last.h > r.h ? last.h : r.h);
        continue;
      }
    }
    out.add(r);
  }
  return out;
}

/// A PDF box (origin at the bottom left, in points) as fractions of the page, or null for a sliver.
PageRect? fromPdfBox(double left, double top, double right, double bottom, double pageWidth, double pageHeight) {
  if (pageWidth <= 0 || pageHeight <= 0) return null;
  final w = (right - left) / pageWidth;
  final h = (top - bottom) / pageHeight;
  if (!(w > 0.0005) || !(h > 0.0005)) return null;
  return PageRect(left / pageWidth, 1 - top / pageHeight, w, h);
}
