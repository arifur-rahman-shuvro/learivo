import 'dart:math' as math;

import 'js_math.dart';
import 'streak.dart';

// Port of src/modules/workspace/domain/insights.ts and readiness.ts (numbers for Progress).
// Tested against fixtures made by the web code. Ties are broken the way JavaScript's stable
// sort does, so the same areas come out in the same order.

/// One answered question from a finished session.
class Fact {
  const Fact({
    required this.at,
    required this.path,
    required this.correct,
    this.reason,
    this.confidence,
    this.seconds = 0,
  });
  final DateTime at;
  final List<String> path;
  final bool correct;
  final String? reason, confidence;
  final int seconds;
}

class SessionSummary {
  const SessionSummary({
    required this.kind,
    required this.title,
    required this.submittedAt,
    required this.questionCount,
    required this.marksCorrect,
    required this.score,
    required this.secondsSpent,
    required this.answered,
    required this.correct,
  });
  final String kind, title;
  final DateTime submittedAt;
  final int questionCount, secondsSpent, answered, correct;
  final double marksCorrect, score;
}

/// Stable sort (Dart's List.sort is not).
List<T> sortedStable<T>(Iterable<T> items, int Function(T a, T b) cmp) {
  final indexed = [for (var i = 0; i < items.length; i++) (i, items.elementAt(i))];
  indexed.sort((a, b) {
    final c = cmp(a.$2, b.$2);
    return c != 0 ? c : a.$1.compareTo(b.$1);
  });
  return [for (final e in indexed) e.$2];
}

String _areaName(Fact f, int depth) {
  final name = f.path.take(depth).join(' › ');
  return name.isEmpty ? 'Unclassified' : name;
}

class AreaStat {
  const AreaStat(this.name, this.correct, this.total) : accuracy = correct / total;
  final String name;
  final int correct, total;
  final double accuracy;
}

/// Accuracy per subject (depth 1) or per subject and chapter (depth 2), weakest first.
List<AreaStat> byArea(List<Fact> facts, [int depth = 1]) {
  final map = <String, List<int>>{};
  for (final f in facts) {
    final row = map.putIfAbsent(_areaName(f, depth), () => [0, 0]);
    row[1]++;
    if (f.correct) row[0]++;
  }
  final list = [for (final e in map.entries) AreaStat(e.key, e.value[0], e.value[1])];
  return sortedStable(list, (a, b) {
    final x = a.accuracy.compareTo(b.accuracy);
    if (x != 0) return x;
    final y = b.total.compareTo(a.total);
    return y != 0 ? y : a.name.compareTo(b.name);
  });
}

List<AreaStat> weakAreas(List<Fact> facts, {int minAnswers = 5, double below = 0.7, int depth = 2}) =>
    byArea(facts, depth).where((a) => a.total >= minAnswers && a.accuracy < below).toList();

class DayPoint {
  const DayPoint(this.day, this.answered, this.correct) : accuracy = correct / answered;
  final String day;
  final int answered, correct;
  final double accuracy;
}

/// One point per day with activity, oldest first, for the last [days] days.
List<DayPoint> accuracyByDay(List<Fact> facts, DateTime today, [int days = 30]) {
  final from = shiftDay(dayKey(today), -(days - 1));
  final map = <String, List<int>>{};
  for (final f in facts) {
    final day = dayKey(f.at);
    if (day.compareTo(from) < 0) continue;
    final row = map.putIfAbsent(day, () => [0, 0]);
    row[0]++;
    if (f.correct) row[1]++;
  }
  final keys = map.keys.toList()..sort();
  return [for (final k in keys) DayPoint(k, map[k]![0], map[k]![1])];
}

int answeredOn(List<Fact> facts, DateTime day) {
  final key = dayKey(day);
  return facts.where((f) => dayKey(f.at) == key).length;
}

Set<String> activeDaySet(List<SessionSummary> sessions, List<Fact> facts) => {
      for (final f in facts) dayKey(f.at),
      for (final s in sessions) if (s.answered > 0) dayKey(s.submittedAt),
    };

class ExamPoint {
  const ExamPoint(this.title, this.at, this.percent);
  final String title;
  final DateTime at;
  final double percent;
}

/// Exam scores as a percentage of full marks, oldest first.
List<ExamPoint> examHistory(List<SessionSummary> sessions) {
  final list = [
    for (final s in sessions)
      if (s.kind == 'exam' && s.questionCount > 0)
        ExamPoint(s.title, s.submittedAt, jsRound(s.score / (s.questionCount * s.marksCorrect) * 1000) / 10)
  ];
  return sortedStable(list, (a, b) => a.at.compareTo(b.at));
}

List<({String day, int seconds})> studyTimeByDay(List<SessionSummary> sessions, DateTime today, [int days = 14]) {
  final start = shiftDay(dayKey(today), -(days - 1));
  final sums = <String, int>{};
  for (final s in sessions) {
    final k = dayKey(s.submittedAt);
    sums[k] = (sums[k] ?? 0) + s.secondsSpent;
  }
  return [
    for (var i = 0; i < days; i++)
      (day: shiftDay(start, i), seconds: sums[shiftDay(start, i)] ?? 0),
  ];
}

({int answered, int correct, double? accuracy}) overall(List<Fact> facts) {
  final correct = facts.where((f) => f.correct).length;
  return (answered: facts.length, correct: correct, accuracy: facts.isEmpty ? null : correct / facts.length);
}

/// Why missed questions were missed, from the reasons the student tagged.
({List<({String reason, int count})> rows, int tagged, int missed, int untagged}) byReason(List<Fact> facts) {
  final counts = <String, int>{};
  var missed = 0;
  for (final f in facts) {
    if (f.correct) continue;
    missed++;
    if (f.reason != null) counts[f.reason!] = (counts[f.reason!] ?? 0) + 1;
  }
  final rows = sortedStable([for (final e in counts.entries) (reason: e.key, count: e.value)], (a, b) => b.count.compareTo(a.count));
  final tagged = rows.fold<int>(0, (n, r) => n + r.count);
  return (rows: rows, tagged: tagged, missed: missed, untagged: missed - tagged);
}

/// Answers per day for the last [days] days, oldest first, ending today.
List<({String day, int count})> activityByDay(List<Fact> facts, DateTime today, int days) {
  final counts = <String, int>{};
  for (final f in facts) {
    final k = dayKey(f.at);
    counts[k] = (counts[k] ?? 0) + 1;
  }
  final start = shiftDay(dayKey(today), -(days - 1));
  return [
    for (var i = 0; i < days; i++) (day: shiftDay(start, i), count: counts[shiftDay(start, i)] ?? 0),
  ];
}

/// Strongest and weakest area among those with enough answers to judge.
({AreaStat? best, AreaStat? worst}) bestAndWorst(List<Fact> facts, [int minAnswers = 3]) {
  final areas = byArea(facts, 1).where((a) => a.total >= minAnswers).toList();
  if (areas.length < 2) return (best: null, worst: null);
  return (best: areas.last, worst: areas.first);
}

/// Cards coming due on each of the next [days] days, starting today. Overdue cards count today.
List<({String day, int count})> dueForecast(List<DateTime> dues, DateTime today, [int days = 7]) {
  final start = dayKey(today);
  final counts = {for (var i = 0; i < days; i++) shiftDay(start, i): 0};
  for (final d in dues) {
    var k = dayKey(d);
    if (k.compareTo(start) < 0) k = start;
    if (counts.containsKey(k)) counts[k] = counts[k]! + 1;
  }
  return [for (final e in counts.entries) (day: e.key, count: e.value)];
}

/// Seconds per question by subject (or chapter), slowest first. Areas with few timed answers are left out.
List<({String name, double average, int timed})> speedByArea(List<Fact> facts, [int depth = 1, int minTimed = 5]) {
  final map = <String, List<int>>{};
  for (final f in facts) {
    if (f.seconds <= 0) continue;
    final row = map.putIfAbsent(_areaName(f, depth), () => [0, 0]);
    row[0] += f.seconds;
    row[1]++;
  }
  final list = [
    for (final e in map.entries)
      if (e.value[1] >= minTimed) (name: e.key, average: e.value[0] / e.value[1], timed: e.value[1])
  ];
  return sortedStable(list, (a, b) {
    final x = b.average.compareTo(a.average);
    return x != 0 ? x : a.name.compareTo(b.name);
  });
}

/// How an answer's result and the student's confidence together read.
String? calibration(bool correct, String? confidence) {
  if (confidence == null) return null;
  if (confidence == 'sure') return correct ? 'solid' : 'overconfident';
  return correct ? 'shaky' : 'gap';
}

({int rated, int solid, int overconfident, int shaky, int gap}) countCalibration(List<Fact> answers) {
  var rated = 0, solid = 0, over = 0, shaky = 0, gap = 0;
  for (final a in answers) {
    final k = calibration(a.correct, a.confidence);
    if (k == null) continue;
    rated++;
    switch (k) {
      case 'solid':
        solid++;
      case 'overconfident':
        over++;
      case 'shaky':
        shaky++;
      default:
        gap++;
    }
  }
  return (rated: rated, solid: solid, overconfident: over, shaky: shaky, gap: gap);
}

({List<({String confidence, int answered, int correct, double accuracy})> rows, ({int rated, int solid, int overconfident, int shaky, int gap}) counts})
    byConfidence(List<Fact> facts) {
  final rows = [
    for (final c in const ['sure', 'unsure', 'guess'])
      () {
        final mine = facts.where((f) => f.confidence == c).toList();
        final correct = mine.where((f) => f.correct).length;
        return (confidence: c, answered: mine.length, correct: correct, accuracy: mine.isEmpty ? 0.0 : correct / mine.length);
      }()
  ];
  return (rows: rows, counts: countCalibration(facts));
}

// ---------- readiness ----------

const halfLifeDays = 21;
const minAnswers = 20;
const minAreaAnswers = 5;
const _day = 86400000;
const _z = 1.28;

({double p, double low, double high}) _range(double correct, double total) {
  if (total <= 0) return (p: 0, low: 0, high: 1);
  final p = correct / total;
  final z2 = _z * _z;
  final centre = (p + z2 / (2 * total)) / (1 + z2 / total);
  final half = (_z * math.sqrt((p * (1 - p)) / total + z2 / (4 * total * total))) / (1 + z2 / total);
  return (p: p, low: math.max(0, centre - half), high: math.min(1, centre + half));
}

class AreaReadiness {
  const AreaReadiness(this.name, this.answers, this.estimate, this.low, this.high, this.daysSince);
  final String name;
  final int answers, daysSince;
  final double estimate, low, high;
}

class Readiness {
  const Readiness(this.level, this.answers, this.estimate, this.low, this.high, this.areas);
  /// 'none', 'early' or 'fair'.
  final String level;
  final int answers;
  final double? estimate, low, high;
  final List<AreaReadiness> areas;
}

double _weightOf(DateTime at, DateTime now) {
  final age = math.max(0, (now.millisecondsSinceEpoch - at.millisecondsSinceEpoch) / _day);
  return math.pow(0.5, age / halfLifeDays).toDouble();
}

/// An estimate of how likely the student is to answer a question from their own bank correctly today.
/// Not a prediction of an exam mark; it is quiet when there are too few answers.
Readiness readiness(List<Fact> facts, DateTime now, [int depth = 1]) {
  final map = <String, ({double c, double t, int n, int last})>{};
  var c = 0.0, t = 0.0;
  for (final f in facts) {
    final w = _weightOf(f.at, now);
    final name = _areaName(f, depth);
    final row = map[name] ?? (c: 0.0, t: 0.0, n: 0, last: 0);
    map[name] = (
      c: row.c + (f.correct ? w : 0),
      t: row.t + w,
      n: row.n + 1,
      last: math.max(row.last, f.at.millisecondsSinceEpoch),
    );
    t += w;
    if (f.correct) c += w;
  }
  final areas = sortedStable([
    for (final e in map.entries)
      () {
        final x = _range(e.value.c, e.value.t);
        return AreaReadiness(e.key, e.value.n, x.p, x.low, x.high,
            math.max(0, ((now.millisecondsSinceEpoch - e.value.last) / _day).floor()));
      }()
  ], (a, b) {
    final x = a.estimate.compareTo(b.estimate);
    return x != 0 ? x : b.answers.compareTo(a.answers);
  });
  final answers = facts.length;
  if (answers < minAnswers) return Readiness('none', answers, null, null, null, areas);
  final x = _range(c, t);
  return Readiness(answers < 60 ? 'early' : 'fair', answers, x.p, x.low, x.high, areas);
}
