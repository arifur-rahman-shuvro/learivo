import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/goals.dart';

import 'insights_fixtures_test.dart' show fact, session;

void main() {
  final d = jsonDecode(File('test/fixtures/goals.json').readAsStringSync()) as Map<String, dynamic>;

  var n = 0;
  for (final c in d['achievements'] as List) {
    test('achievements case ${n++}', () {
      final got = achievements(
        [for (final f in c['facts'] as List) fact(f as Map<String, dynamic>)],
        [for (final s in c['sessions'] as List) session(s as Map<String, dynamic>)],
      );
      final want = c['expected'] as List;
      expect(got.length, want.length);
      for (var i = 0; i < want.length; i++) {
        expect(got[i].id, want[i]['id']);
        expect(got[i].title, want[i]['title']);
        expect(got[i].description, want[i]['description']);
        expect(got[i].target, want[i]['target']);
        expect(got[i].current, closeTo((want[i]['current'] as num).toDouble(), 1e-9), reason: got[i].id);
        expect(got[i].earned, want[i]['earned'], reason: got[i].id);
      }
    });
  }
  for (final c in d['longest'] as List) {
    test('longest streak ${c['days']}', () => expect(longestStreak(Set<String>.from(c['days'] as List)), c['expected']));
  }
  for (final c in d['targets'] as List) {
    test('exam target ${jsonEncode(c['input'])}', () {
      final got = cleanExamTarget(c['input'], DateTime(2026, 12, 5));
      final want = c['expected'] as Map<String, dynamic>;
      expect(got.title, want['title']);
      expect(got.date, want['date']);
      expect(got.subjectIds, want['subjectIds']);
    });
  }
  for (final c in d['daysUntil'] as List) {
    test('days until ${c['date']} from ${c['now']}', () => expect(daysUntil(c['date'] as String, DateTime.parse(c['now'] as String)), c['expected']));
  }
  for (final c in d['pace'] as List) {
    test('pace ${c['n']}/${c['d']}', () => expect(paceFor(c['n'] as int, c['d'] as int), c['expected']));
  }
  for (final c in d['studyPlans'] as List) {
    test('study plan ${jsonEncode(c)}', () {
      final p = studyPlan(c['total'] as int, c['seen'] as num, c['days'] as int);
      final w = c['expected'] as Map<String, dynamic>;
      expect([p.unseen, p.coverage, p.perDay], [w['unseen'], w['coverage'], w['perDay']]);
    });
  }
  test('live subjects', () {
    expect(liveSubjects(['a', 'b', 'c'], ['c', 'a', 'z']), d['live']['expected']);
  });
  var k = 0;
  for (final c in d['plans'] as List) {
    test('week plan case ${k++}', () {
      final got = weekPlan(
        c['date'] as String?,
        c['total'] as int,
        c['seen'] as num,
        [for (final r in c['due'] as List) (day: r['day'] as String, count: r['count'] as int)],
        DateTime.parse(c['now'] as String),
      );
      expect([for (final p in got) {'day': p.day, 'kind': p.kind, 'fresh': p.fresh, 'revise': p.revise}], jsonDecode(jsonEncode(c['expected'])));
    });
  }
}
