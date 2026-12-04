import 'dart:math' as math;

import 'js_math.dart';

/// Port of src/modules/workspace/domain/scheduler.ts (FSRS-4.5, default parameters).

class FsrsCard {
  const FsrsCard({
    required this.state,
    required this.due,
    required this.stability,
    required this.difficulty,
    required this.reps,
    required this.lapses,
    required this.lastReview,
  });
  final String state; // 'new' or 'review'
  final DateTime due;
  final double stability;
  final double difficulty;
  final int reps;
  final int lapses;
  final DateTime? lastReview;

  factory FsrsCard.fromJson(Map<String, dynamic> j) => FsrsCard(
        state: j['state'] as String,
        due: DateTime.parse(j['due'] as String).toUtc(),
        stability: (j['stability'] as num).toDouble(),
        difficulty: (j['difficulty'] as num).toDouble(),
        reps: (j['reps'] as num).toInt(),
        lapses: (j['lapses'] as num).toInt(),
        lastReview: j['lastReview'] == null ? null : DateTime.parse(j['lastReview'] as String).toUtc(),
      );
}

/// Either a number of minutes (after "Again") or a number of days.
class Interval {
  const Interval.minutes(int this.minutes) : days = null;
  const Interval.days(int this.days) : minutes = null;
  final int? minutes;
  final int? days;
}

const _w = <double>[
  0.4872, 1.4003, 3.7145, 13.8206, 5.1618, 1.2298, 0.8975, 0.031, 1.6474, 0.1367, 1.0461, 2.1072,
  0.0793, 0.3246, 1.587, 0.2272, 2.8755,
];
const _decay = -0.5;
const _factor = 19 / 81;
const _defaultRetention = 0.9;
const _maxDays = 36500;
const _dayMs = 86400000;
const relearnMinutes = 10;

double _clamp(double n, double lo, double hi) => math.min(hi, math.max(lo, n));

FsrsCard newCard(DateTime now) => FsrsCard(
      state: 'new',
      due: now.toUtc(),
      stability: 0,
      difficulty: 0,
      reps: 0,
      lapses: 0,
      lastReview: null,
    );

double retrievability(double days, double stability) =>
    math.pow(1 + (_factor * math.max(0, days)) / stability, _decay).toDouble();

double _initialDifficulty(int g) => _clamp(_w[4] - (g - 3) * _w[5], 1, 10);

double _nextDifficulty(double d, int g) {
  final moved = d - _w[6] * (g - 3);
  return _clamp(_w[7] * _initialDifficulty(3) + (1 - _w[7]) * moved, 1, 10);
}

double _recallStability(double d, double s, double r, int g) {
  final hard = g == 2 ? _w[15] : 1.0;
  final easy = g == 4 ? _w[16] : 1.0;
  return s *
      (1 +
          math.exp(_w[8]) *
              (11 - d) *
              math.pow(s, -_w[9]).toDouble() *
              (math.exp(_w[10] * (1 - r)) - 1) *
              hard *
              easy);
}

double _forgetStability(double d, double s, double r) => math.min(
      s,
      _w[11] *
          math.pow(d, -_w[12]).toDouble() *
          (math.pow(s + 1, _w[13]).toDouble() - 1) *
          math.exp(_w[14] * (1 - r)),
    );

/// Days until recall falls to [retention], at least 1.
int intervalDays(double stability, [double retention = _defaultRetention]) {
  final days = (stability / _factor) * (math.pow(retention, 1 / _decay).toDouble() - 1);
  return _clamp(jsRound(days), 1, _maxDays.toDouble()).toInt();
}

({double stability, double difficulty}) _memoryAfter(FsrsCard card, int g, DateTime now) {
  if (card.state == 'new') {
    return (stability: math.max(0.01, _w[g - 1]), difficulty: _initialDifficulty(g));
  }
  final elapsed = card.lastReview == null
      ? 0.0
      : math.max(0, (now.millisecondsSinceEpoch - card.lastReview!.millisecondsSinceEpoch) / _dayMs).toDouble();
  final r = retrievability(elapsed, card.stability);
  final difficulty = _nextDifficulty(card.difficulty, g);
  final stability = g == 1
      ? _forgetStability(card.difficulty, card.stability, r)
      : _recallStability(card.difficulty, card.stability, r, g);
  return (stability: math.max(0.01, stability), difficulty: difficulty);
}

/// Days for Hard (2), Good (3) and Easy (4). They always rise in that order.
Map<int, int> _passIntervals(FsrsCard card, DateTime now) {
  final hard = intervalDays(_memoryAfter(card, 2, now).stability);
  final good = math.max(intervalDays(_memoryAfter(card, 3, now).stability), hard + 1);
  final easy = math.max(intervalDays(_memoryAfter(card, 4, now).stability), good + 1);
  return {2: math.min(hard, good - 1), 3: good, 4: easy};
}

/// What each button would do: minutes for Again, days for the rest.
Map<int, Interval> preview(FsrsCard card, DateTime now) {
  final p = _passIntervals(card, now);
  return {
    1: const Interval.minutes(relearnMinutes),
    2: Interval.days(p[2]!),
    3: Interval.days(p[3]!),
    4: Interval.days(p[4]!),
  };
}

String describeInterval(Interval i) {
  if (i.minutes != null) return '${i.minutes} min';
  final d = i.days!;
  if (d < 30) return '$d day${d == 1 ? '' : 's'}';
  if (d < 365) return '${jsRound(d / 30).toInt()} mo';
  return '${(d / 365).toStringAsFixed(1)} yr';
}

/// The card after the student rated it (1 Again, 2 Hard, 3 Good, 4 Easy).
FsrsCard review(FsrsCard card, int rating, DateTime now) {
  final next = _memoryAfter(card, rating, now);
  final due = rating == 1
      ? now.add(const Duration(minutes: relearnMinutes))
      : now.add(Duration(milliseconds: _passIntervals(card, now)[rating]! * _dayMs));
  return FsrsCard(
    state: 'review',
    due: due.toUtc(),
    stability: next.stability,
    difficulty: next.difficulty,
    reps: card.reps + 1,
    lapses: card.lapses + (rating == 1 && card.state == 'review' ? 1 : 0),
    lastReview: now.toUtc(),
  );
}

bool isDue(FsrsCard card, DateTime now) => !card.due.isAfter(now);
