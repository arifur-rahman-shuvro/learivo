import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/exam_rules.dart';

void main() {
  final d = jsonDecode(File('test/fixtures/exam_rules.json').readAsStringSync()) as Map<String, dynamic>;
  final pool = List<String>.from(d['pool'] as List);
  final sets = {for (final e in (d['sets'] as Map<String, dynamic>).entries) e.key: Set<String>.from(e.value as List)};
  bool inside(String? n, String id) => n == null || (sets[n]?.contains(id) ?? false);

  var i = 0;
  for (final c in d['checks'] as List) {
    test('rule check case ${i++}', () {
      final rules = [for (final r in c['rules'] as List) ExamRule.fromJson(Map<String, dynamic>.from(r as Map))];
      final got = [for (final x in checkRules(rules, pool, inside)) {'nodeId': x.rule.nodeId, 'count': x.rule.count, 'available': x.available, 'short': x.short}];
      expect(got, jsonDecode(jsonEncode(c['expected'])));
    });
  }

  test('drawing follows the rules in order and never repeats', () {
    const rules = [ExamRule('anatomy', 3), ExamRule(null, 4), ExamRule('physio', 9)];
    for (var seed = 0; seed < 20; seed++) {
      final got = drawByRules(rules, pool, inside, Random(seed));
      expect(got.toSet().length, got.length);
      expect(got.take(3).every((id) => sets['anatomy']!.contains(id)), isTrue);
      expect(got.length, 3 + 4 + (3 - got.skip(3).take(4).where(sets['physio']!.contains).length));
    }
  });

  test('web messages for an exam that cannot be saved', () {
    expect(examProblem('  ', const [ExamRule(null, 1)]), 'Give the exam a title.');
    expect(examProblem('x', const []), 'Add at least one rule that takes 1 or more questions.');
    expect(examProblem('x', const [ExamRule(null, 0)]), 'Add at least one rule that takes 1 or more questions.');
    expect(examProblem('x', const [ExamRule(null, 300), ExamRule(null, 201)]), 'An exam can have at most 500 questions.');
    expect(examProblem('x', const [ExamRule(null, 300), ExamRule('a', 200)]), isNull);
  });
}
