import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/grading.dart';
import 'package:learivo/domain/scheduler.dart';

Map<String, dynamic> load(String name) =>
    jsonDecode(File('test/fixtures/$name').readAsStringSync()) as Map<String, dynamic>;

Outcome outcomeFrom(Map<String, dynamic> j) => Outcome(
      Verdict.values.byName(j['verdict'] as String),
      (j['credit'] as num).toDouble(),
      (j['penalty'] as num).toDouble(),
    );

void main() {
  final g = load('grading.json');

  group('grading matches the web app', () {
    final cases = g['grade'] as List;
    for (var i = 0; i < cases.length; i++) {
      final c = cases[i] as Map<String, dynamic>;
      test('case $i: ${c['qtype']} ${jsonEncode(c['response'])}', () {
        final got = grade(
          questionTypeFromName(c['qtype'] as String),
          AnswerSpec.fromJson(c['answer'] as Map<String, dynamic>),
          Response.fromJson(c['response'] as Map<String, dynamic>?),
        );
        final want = outcomeFrom(c['expected'] as Map<String, dynamic>);
        expect(got.verdict, want.verdict);
        expect(got.credit, closeTo(want.credit, 1e-9));
        expect(got.penalty, closeTo(want.penalty, 1e-9));
      });
    }

    test('tally and marks per question', () {
      for (final t in g['tally'] as List) {
        final m = t as Map<String, dynamic>;
        final outcomes = [for (final o in m['outcomes'] as List) outcomeFrom(o as Map<String, dynamic>)];
        final mc = (m['marksCorrect'] as num).toDouble();
        final mw = (m['marksWrong'] as num).toDouble();
        final got = tally(outcomes, mc, mw);
        final want = m['expected'] as Map<String, dynamic>;
        expect(got.correct, want['correct']);
        expect(got.partial, want['partial']);
        expect(got.wrong, want['wrong']);
        expect(got.unanswered, want['unanswered']);
        expect(got.score, closeTo((want['score'] as num).toDouble(), 1e-9));
        expect(got.maxScore, closeTo((want['maxScore'] as num).toDouble(), 1e-9));
        expect(got.accuracy, closeTo((want['accuracy'] as num).toDouble(), 1e-9));
        final each = m['marksEach'] as List;
        for (var i = 0; i < outcomes.length; i++) {
          expect(marksFor(outcomes[i], mc, mw), closeTo((each[i] as num).toDouble(), 1e-9));
        }
      }
    });

    test('normalizeAnswer, formatMarks, percentOfTotal', () {
      for (final c in g['normalize'] as List) {
        expect(normalizeAnswer((c as Map)['input'] as String), c['expected']);
      }
      for (final c in g['formatMarks'] as List) {
        expect(formatMarks((c as Map)['input'] as num?), c['expected']);
      }
      for (final c in g['percentOfTotal'] as List) {
        final m = c as Map<String, dynamic>;
        expect(
          percentOfTotal(m['score'] as num?, (m['count'] as num).toInt(), m['marksEach'] as num),
          closeTo((m['expected'] as num).toDouble(), 1e-9),
        );
      }
    });
  });

  group('FSRS scheduler matches the web app', () {
    final s = load('scheduler.json');

    test('review sequences', () {
      for (final seq in s['sequences'] as List) {
        final m = seq as Map<String, dynamic>;
        var card = FsrsCard.fromJson(m['start'] as Map<String, dynamic>);
        for (final st in m['steps'] as List) {
          final step = st as Map<String, dynamic>;
          final now = DateTime.parse(step['now'] as String).toUtc();
          final label = '${m['name']} @ ${step['now']}';
          final prev = preview(card, now);
          final wantPrev = step['preview'] as Map<String, dynamic>;
          expect(prev[1]!.minutes, (wantPrev['1'] as Map)['minutes'], reason: label);
          for (final k in [2, 3, 4]) {
            expect(prev[k]!.days, (wantPrev['$k'] as Map)['days'], reason: '$label preview $k');
          }
          card = review(card, (step['rating'] as num).toInt(), now);
          final want = FsrsCard.fromJson(step['card'] as Map<String, dynamic>);
          expect(card.state, want.state, reason: label);
          expect(card.stability, closeTo(want.stability, 1e-9), reason: label);
          expect(card.difficulty, closeTo(want.difficulty, 1e-9), reason: label);
          expect(card.reps, want.reps, reason: label);
          expect(card.lapses, want.lapses, reason: label);
          expect(card.due, want.due, reason: label);
          expect(card.lastReview, want.lastReview, reason: label);
          expect(isDue(card, now), step['due'], reason: label);
        }
      }
    });

    test('interval, retrievability and labels', () {
      for (final c in s['intervalDays'] as List) {
        expect(intervalDays(((c as Map)['stability'] as num).toDouble()), c['expected']);
      }
      for (final c in s['retrievability'] as List) {
        final m = c as Map<String, dynamic>;
        expect(
          retrievability((m['days'] as num).toDouble(), (m['stability'] as num).toDouble()),
          closeTo((m['expected'] as num).toDouble(), 1e-9),
        );
      }
      for (final c in s['describeInterval'] as List) {
        final i = (c as Map)['input'] as Map<String, dynamic>;
        final interval = i.containsKey('minutes')
            ? Interval.minutes((i['minutes'] as num).toInt())
            : Interval.days((i['days'] as num).toInt());
        expect(describeInterval(interval), c['expected']);
      }
    });
  });
}
