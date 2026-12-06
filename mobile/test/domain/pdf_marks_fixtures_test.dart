import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/pdf_marks.dart';

void main() {
  final d = jsonDecode(File('test/fixtures/pdf_marks.json').readAsStringSync()) as Map<String, dynamic>;
  PageRect rect(Map m) => PageRect((m['x'] as num).toDouble(), (m['y'] as num).toDouble(), (m['w'] as num).toDouble(), (m['h'] as num).toDouble());
  var i = 0;
  for (final c in d['cases'] as List) {
    final n = i++;
    test('tighten case $n matches the web', () {
      final got = tighten([for (final b in c['boxes'] as List) rect(b as Map)]);
      final want = [for (final e in c['expected'] as List) rect(e as Map)];
      expect(got.length, want.length);
      for (var k = 0; k < got.length; k++) {
        expect([got[k].x, got[k].y, got[k].w, got[k].h], [want[k].x, want[k].y, want[k].w, want[k].h]);
      }
    });
  }

  test('a PDF box becomes fractions from the top left, and slivers are dropped', () {
    final r = fromPdfBox(50, 700, 150, 690, 500, 800)!;
    expect(r.x, closeTo(0.1, 1e-9));
    expect(r.y, closeTo(1 - 700 / 800, 1e-9));
    expect(r.w, closeTo(0.2, 1e-9));
    expect(r.h, closeTo(10 / 800, 1e-9));
    expect(fromPdfBox(50, 700, 50, 690, 500, 800), isNull);
    expect(fromPdfBox(50, 700, 150, 700, 500, 800), isNull);
    expect(fromPdfBox(0, 1, 1, 0, 0, 800), isNull);
  });
}
