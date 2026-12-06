import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/paper.dart';

void main() {
  final d = jsonDecode(File('test/fixtures/paper.json').readAsStringSync()) as Map<String, dynamic>;
  for (final c in d['cases'] as List) {
    test('paper: ${c['name']} matches the web page exactly', () {
      final qs = [
        for (final q in c['questions'] as List)
          PaperQuestion(
            qtype: q['qtype'] as String,
            stem: q['stem'] as String,
            explanation: q['explanation'] as String,
            answer: Map<String, dynamic>.from(q['answer'] as Map),
          )
      ];
      final o = c['opts'] as Map<String, dynamic>;
      final e = o['exam'] as Map<String, dynamic>?;
      final html = paperHtml(
        qs,
        PaperOptions(
          title: o['title'] as String,
          key: o['key'] as bool,
          explanations: o['explanations'] as bool,
          exam: e == null
              ? null
              : ExamMeta(
                  instructions: e['instructions'] as String,
                  minutes: e['minutes'] as int?,
                  marksCorrect: (e['marksCorrect'] as num).toDouble(),
                  marksWrong: (e['marksWrong'] as num).toDouble(),
                ),
        ),
      );
      expect(html, c['expected']);
    });
  }
}
