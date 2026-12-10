import 'dart:math' as m;

/// Pen writing on PDF pages: strokes, simplifying and erasing. A port of the web `ink.ts`, tested
/// against it. Points are fractions (0 to 1) of the page width and height, so they survive zoom.
class Pt {
  const Pt(this.x, this.y);
  final double x, y;
}

const penColors = ['black', 'blue', 'red', 'green', 'purple'];

/// Pen colours as 0xAARRGGBB. On a Night page the whole page is inverted by the reading theme, so
/// black ink turns light by itself.
const penArgb = {
  'black': 0xFF161616,
  'blue': 0xFF1F5FD6,
  'red': 0xFFD62B2B,
  'green': 0xFF1B8A3A,
  'purple': 0xFF7A3FC4,
};

/// Pen thickness as a fraction of the page width, so it scales with zoom.
const penWidths = {'thin': 0.0016, 'medium': 0.003, 'thick': 0.0065};
const maxStrokes = 5000;

class InkStroke {
  const InkStroke({required this.id, required this.page, required this.color, required this.width, required this.points, required this.createdAt});
  final String id, color, width, createdAt;
  final int page;
  final List<Pt> points;

  Map<String, Object?> toJson() => {
        'id': id,
        'page': page,
        'color': color,
        'width': width,
        'points': [for (final p in points) [p.x, p.y]],
        'createdAt': createdAt,
      };

  /// Reads a stored stroke; returns null when it is damaged, so one bad record never hides the rest.
  static InkStroke? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], page = j['page'], color = j['color'], width = j['width'], pts = j['points'], at = j['createdAt'];
    if (id is! String || page is! int || page < 1 || pts is! List || pts.isEmpty) return null;
    final points = <Pt>[];
    for (final p in pts) {
      if (p is! List || p.length < 2 || p[0] is! num || p[1] is! num) return null;
      points.add(Pt((p[0] as num).toDouble(), (p[1] as num).toDouble()));
    }
    return InkStroke(
      id: id,
      page: page,
      color: penColors.contains(color) ? color as String : 'black',
      width: penWidths.containsKey(width) ? width as String : 'medium',
      points: points,
      createdAt: at is String ? at : '',
    );
  }
}

double _d2(Pt a, Pt b) => (a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y);

double _segD2(Pt p, Pt a, Pt b) {
  final l2 = _d2(a, b);
  if (l2 == 0) return _d2(p, a);
  final t = m.max(0.0, m.min(1.0, ((p.x - a.x) * (b.x - a.x) + (p.y - a.y) * (b.y - a.y)) / l2));
  return _d2(p, Pt(a.x + t * (b.x - a.x), a.y + t * (b.y - a.y)));
}

/// Drops points that barely change the line (Ramer-Douglas-Peucker), so a long note stays small.
List<Pt> simplify(List<Pt> points, [double eps = 0.0006]) {
  if (points.length <= 2) return List.of(points);
  final keep = List<bool>.filled(points.length, false);
  keep[0] = keep[points.length - 1] = true;
  final stack = <(int, int)>[(0, points.length - 1)];
  while (stack.isNotEmpty) {
    final (a, b) = stack.removeLast();
    var far = -1;
    var mx = eps * eps;
    for (var i = a + 1; i < b; i++) {
      final d = _segD2(points[i], points[a], points[b]);
      if (d > mx) {
        mx = d;
        far = i;
      }
    }
    if (far >= 0) {
      keep[far] = true;
      stack.add((a, far));
      stack.add((far, b));
    }
  }
  return [for (var i = 0; i < points.length; i++) if (keep[i]) points[i]];
}

/// Ids of the strokes on [page] that pass within [radius] (a fraction of the page width) of [at].
/// [aspect] is page height / page width, because x and y are fractions of different lengths.
List<String> strokesNear(List<InkStroke> strokes, int page, Pt at, double radius, double aspect) {
  Pt scale(Pt p) => Pt(p.x, p.y * aspect);
  final c = scale(at);
  final r2 = radius * radius;
  final out = <String>[];
  for (final s in strokes) {
    if (s.page != page) continue;
    final pts = [for (final p in s.points) scale(p)];
    if (pts.length == 1) {
      if (_d2(pts[0], c) <= r2) out.add(s.id);
      continue;
    }
    for (var i = 0; i < pts.length - 1; i++) {
      if (_segD2(c, pts[i], pts[i + 1]) <= r2) {
        out.add(s.id);
        break;
      }
    }
  }
  return out;
}
