import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/insights.dart';
import 'package:learivo/domain/streak.dart';

Fact fact(Map<String, dynamic> j) => Fact(
      at: DateTime.parse(j['at'] as String),
      path: List<String>.from(j['path'] as List),
      correct: j['correct'] as bool,
      reason: j['reason'] as String?,
      confidence: j['confidence'] as String?,
      seconds: j['seconds'] as int,
    );

SessionSummary session(Map<String, dynamic> j) => SessionSummary(
      kind: j['kind'] as String,
      title: j['title'] as String,
      submittedAt: DateTime.parse(j['submittedAt'] as String),
      questionCount: j['questionCount'] as int,
      marksCorrect: (j['marksCorrect'] as num).toDouble(),
      score: (j['score'] as num).toDouble(),
      secondsSpent: j['secondsSpent'] as int,
      answered: j['answered'] as int,
      correct: j['correct'] as int,
    );

Map<String, dynamic> area(AreaStat a) => {'name': a.name, 'correct': a.correct, 'total': a.total, 'accuracy': a.accuracy};

Map<String, dynamic> ready(Readiness r) => {
      'level': r.level,
      'answers': r.answers,
      'estimate': r.estimate,
      'low': r.low,
      'high': r.high,
      'areas': [
        for (final a in r.areas)
          {'name': a.name, 'answers': a.answers, 'estimate': a.estimate, 'low': a.low, 'high': a.high, 'daysSince': a.daysSince}
      ],
    };

/// Equal, with a tiny allowance for decimals.
void same(Object? actual, Object? want, String where) {
  if (want is num && actual is num) {
    expect(actual.toDouble(), closeTo(want.toDouble(), 1e-9), reason: where);
  } else if (want is List) {
    expect(actual, isA<List>(), reason: where);
    expect((actual as List).length, want.length, reason: '$where length');
    for (var i = 0; i < want.length; i++) {
      same(actual[i], want[i], '$where[$i]');
    }
  } else if (want is Map) {
    expect(actual, isA<Map>(), reason: where);
    expect((actual as Map).keys.toSet(), want.keys.toSet(), reason: '$where keys');
    for (final k in want.keys) {
      same(actual[k], want[k], '$where.$k');
    }
  } else {
    expect(actual, want, reason: where);
  }
}

void main() {
  final data = jsonDecode(File('test/fixtures/insights.json').readAsStringSync()) as Map<String, dynamic>;
  final facts = [for (final f in data['facts'] as List) fact(f as Map<String, dynamic>)];
  final sessions = [for (final s in data['sessions'] as List) session(s as Map<String, dynamic>)];
  final cards = [for (final c in data['cards'] as List) DateTime.parse(c as String)];
  final cases = data['cases'] as List;

  for (var i = 0; i < cases.length; i++) {
    final c = cases[i] as Map<String, dynamic>;
    final today = DateTime.parse(c['today'] as String);
    final want = c['expected'] as Map<String, dynamic>;
    test('insights case $i (${c['today']}) matches the web app', () {
      final o = overall(facts);
      final got = <String, Object?>{
        'overall': {'answered': o.answered, 'correct': o.correct, 'accuracy': o.accuracy},
        'byArea1': [for (final a in byArea(facts, 1)) area(a)],
        'byArea2': [for (final a in byArea(facts, 2)) area(a)],
        'weak': [for (final a in weakAreas(facts)) area(a)],
        'weakLoose': [for (final a in weakAreas(facts, minAnswers: 2, below: 0.9, depth: 1)) area(a)],
        'accuracy30': [for (final p in accuracyByDay(facts, today)) {'day': p.day, 'answered': p.answered, 'correct': p.correct, 'accuracy': p.accuracy}],
        'accuracy7': [for (final p in accuracyByDay(facts, today, 7)) {'day': p.day, 'answered': p.answered, 'correct': p.correct, 'accuracy': p.accuracy}],
        'answeredToday': answeredOn(facts, today),
        'activeDays': (activeDaySet(sessions, facts).toList()..sort()),
        'streak': streak(activeDaySet(sessions, facts), today),
        'exams': [for (final e in examHistory(sessions)) {'title': e.title, 'at': e.at.toIso8601String().substring(0, 19), 'percent': e.percent}],
        'studyTime': [for (final s in studyTimeByDay(sessions, today)) {'day': s.day, 'seconds': s.seconds}],
        'reasons': () {
          final r = byReason(facts);
          return {
            'rows': [for (final x in r.rows) {'reason': x.reason, 'count': x.count}],
            'tagged': r.tagged,
            'missed': r.missed,
            'untagged': r.untagged,
          };
        }(),
        'activity14': [for (final a in activityByDay(facts, today, 14)) {'day': a.day, 'count': a.count}],
        'activity84': [for (final a in activityByDay(facts, today, 84)) {'day': a.day, 'count': a.count}],
        'bestWorst': () {
          final b = bestAndWorst(facts);
          return {'best': b.best == null ? null : area(b.best!), 'worst': b.worst == null ? null : area(b.worst!)};
        }(),
        'forecast': [for (final f in dueForecast(cards, today)) {'day': f.day, 'count': f.count}],
        'speed': [for (final s in speedByArea(facts)) {'name': s.name, 'average': s.average, 'timed': s.timed}],
        'speedLoose': [for (final s in speedByArea(facts, 2, 2)) {'name': s.name, 'average': s.average, 'timed': s.timed}],
        'confidence': () {
          final b = byConfidence(facts);
          return {
            'rows': [
              for (final r in b.rows) {'confidence': r.confidence, 'answered': r.answered, 'correct': r.correct, 'accuracy': r.accuracy}
            ],
            'counts': {
              'rated': b.counts.rated,
              'solid': b.counts.solid,
              'overconfident': b.counts.overconfident,
              'shaky': b.counts.shaky,
              'gap': b.counts.gap,
            },
          };
        }(),
        'readiness1': ready(readiness(facts, today)),
        'readiness2': ready(readiness(facts, today, 2)),
        'readinessFew': ready(readiness(facts.take(12).toList(), today)),
        'readinessEarly': ready(readiness(facts.take(40).toList(), today)),
      };
      for (final k in want.keys) {
        same(jsonDecode(jsonEncode(got[k], toEncodable: (o) => o.toString())), jsonDecode(jsonEncode(want[k])), k);
      }
    });
  }
}
