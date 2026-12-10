import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/pdf_ink.dart';

List<Pt> pts(Object? l) => [for (final p in l as List) Pt((p[0] as num).toDouble(), (p[1] as num).toDouble())];

void main() {
  final data = jsonDecode(File('test/fixtures/ink.json').readAsStringSync()) as Map<String, dynamic>;

  test('simplify gives the same points as the web, for 80 pen lines at two tolerances', () {
    final lines = (data['lines'] as List).cast<Map<String, dynamic>>();
    expect(lines.length, 80);
    for (var i = 0; i < lines.length; i++) {
      final input = pts(lines[i]['pts']);
      for (final (key, eps) in [('simplified', 0.0006), ('flat', 0.01)]) {
        final got = simplify(input, eps);
        final want = pts(lines[i][key]);
        expect(got.length, want.length, reason: 'line $i $key');
        for (var k = 0; k < got.length; k++) {
          expect(got[k].x, want[k].x, reason: 'line $i $key point $k');
          expect(got[k].y, want[k].y, reason: 'line $i $key point $k');
        }
      }
    }
  });

  test('strokesNear picks the same strokes as the web for 300 eraser touches', () {
    final strokes = [
      for (final s in (data['strokes'] as List).cast<Map<String, dynamic>>())
        InkStroke(id: s['id'] as String, page: s['page'] as int, color: 'blue', width: 'medium', points: pts(s['points']), createdAt: ''),
    ];
    var hits = 0;
    for (final q in (data['queries'] as List).cast<Map<String, dynamic>>()) {
      final at = pts([q['at']]).first;
      final got = strokesNear(strokes, q['page'] as int, at, (q['radius'] as num).toDouble(), (q['aspect'] as num).toDouble());
      expect(got, (q['hits'] as List).cast<String>(), reason: '$q');
      if (got.isNotEmpty) hits++;
    }
    expect(hits, greaterThan(20));
  });

  test('a stored stroke survives a round trip, and damaged records are skipped', () {
    const s = InkStroke(id: 'a', page: 2, color: 'red', width: 'thick', points: [Pt(0.1, 0.2), Pt(0.3, 0.4)], createdAt: 'x');
    final back = InkStroke.fromJson(jsonDecode(jsonEncode(s.toJson())))!;
    expect([back.id, back.page, back.color, back.width, back.points.length], ['a', 2, 'red', 'thick', 2]);
    expect(InkStroke.fromJson({'id': 'b', 'page': 0, 'points': [[0, 0]]}), isNull);
    expect(InkStroke.fromJson({'id': 'b', 'page': 1, 'points': []}), isNull);
    expect(InkStroke.fromJson('nope'), isNull);
    expect(InkStroke.fromJson({'id': 'b', 'page': 1, 'color': 'pink', 'width': 'huge', 'points': [[0.5, 0.5]]})!.color, 'black');
  });
}
