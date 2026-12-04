import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/question_validation.dart';

void main() {
  final cases = jsonDecode(File('test/fixtures/validation.json').readAsStringSync()) as List;

  for (var i = 0; i < cases.length; i++) {
    final c = cases[i] as Map<String, dynamic>;
    final input = c['input'] as Map<String, dynamic>;
    test('validation case $i matches the web app', () {
      final r = validateQuestion(input);
      expect(r.isOk, c['ok'], reason: 'issues: ${r.issues}');
      if (c['ok'] == true) {
        final v = r.value!;
        expect(v.stem, c['stem']);
        expect(v.explanation, c['explanation']);
        expect(v.difficulty, c['difficulty']);
        expect(v.source, c['source']);
        expect(jsonEncode(v.answer), jsonEncode(c['answer']));
      } else {
        final want = c['issues'] as List;
        expect(r.issues.map((e) => e.field).toList(), [for (final w in want) (w as Map)['field']]);
        for (var k = 0; k < want.length; k++) {
          final msg = (want[k] as Map)['message'] as String;
          // Messages that come from the zod library itself ("Too big: ...") are not copied word for word.
          if (!msg.startsWith('Too ')) expect(r.issues[k].message, msg);
        }
      }
    });
  }
}
