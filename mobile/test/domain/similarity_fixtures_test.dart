import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/import_export.dart';
import 'package:learivo/domain/similarity.dart';

SimilarityItem item(Map<String, dynamic> j) => SimilarityItem(
      id: j['id'] as String,
      stem: j['stem'] as String,
      qtype: j['qtype'] as String,
      options: List<String>.from(j['options'] as List),
    );

void main() {
  final data = jsonDecode(File('test/fixtures/similarity.json').readAsStringSync()) as Map<String, dynamic>;

  final pairs = data['pairs'] as List;
  for (var i = 0; i < pairs.length; i++) {
    test('pair $i matches the web app', () {
      final p = pairs[i] as Map<String, dynamic>;
      final m = compareQuestions(item(p['a'] as Map<String, dynamic>), item(p['b'] as Map<String, dynamic>));
      final want = p['expected'] as Map<String, dynamic>?;
      if (want == null) {
        expect(m, isNull);
        return;
      }
      expect(m, isNotNull);
      expect(m!.kind, want['kind']);
      expect(m.why, want['why']);
      expect(m.score, closeTo((want['score'] as num).toDouble(), 1e-5));
      if (want['optionScore'] == null) {
        expect(m.optionScore, isNull);
      } else {
        expect(m.optionScore, closeTo((want['optionScore'] as num).toDouble(), 1e-5));
      }
    });
  }

  test('an import is compared with the bank and with earlier rows like the web app does', () {
    final bank = [for (final b in data['bank'] as List) item(b as Map<String, dynamic>)];
    final r = analyzeImport(data['importFile'] as String, 'json', <String>{}, bank);
    expect(r.ok, isTrue);
    final got = [
      for (final x in r.rows)
        {
          'row': x.row,
          'duplicate': x.duplicate,
          'similar': x.similar == null ? null : {'from': x.similar!.from, 'stem': x.similar!.stem, 'why': x.similar!.why},
        }
    ];
    expect(got, jsonDecode(jsonEncode(data['importExpected'])));
  });

  test('accent table lines up and common accents fold to their base letter', () {
    expect(canon('Café Crème Brûlée Ñandú'), 'cafe creme brulee nandu');
    expect(canon('ÉCOLE'), 'ecole');
    expect(canon('é'), 'e', reason: 'a combining accent is dropped');
    expect(canon('Straße'), 'straße', reason: 'like the web, ß has no accent to drop');
  });
}
