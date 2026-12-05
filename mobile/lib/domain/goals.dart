// Port of achievements.ts, examTarget.ts and weekPlan.ts. Tested against fixtures made by the web code.
import 'dart:math' as math;

import 'grading.dart' show jsRound;
import 'insights.dart';
import 'streak.dart';

// ---------- achievements ----------

class Achievement {
  const Achievement(this.id, this.title, this.description, this.current, this.target, this.earned);
  final String id, title, description;
  final num current, target;
  final bool earned;
}

/// The longest run of consecutive active days ever.
int longestStreak(Set<String> days) {
  final sorted = days.toList()..sort();
  var best = 0, run = 0;
  String? prev;
  for (final d in sorted) {
    if (prev != null && shiftDay(prev, 1) == d) {
      run++;
    } else {
      run = 1;
    }
    best = math.max(best, run);
    prev = d;
  }
  return best;
}

Achievement _make(String id, String title, String description, num current, num target) =>
    Achievement(id, title, description, math.min(current, target), target, current >= target);

List<Achievement> achievements(List<Fact> facts, List<SessionSummary> sessions) {
  final total = overall(facts);
  final best = longestStreak(activeDaySet(sessions, facts));
  final exams = sessions.where((s) => s.kind == 'exam').length;
  final topExam = examHistory(sessions).fold<double>(0, (m, p) => math.max(m, p.percent));
  final perfect = sessions
      .where((s) => s.answered >= 10 && s.correct == s.answered)
      .fold<int>(0, (m, s) => math.max(m, s.answered));
  final accuracyBase = total.answered >= 100 ? jsRound(total.correct / total.answered * 100).toInt() : 0;
  return [
    _make('first', 'First step', 'Answer your first question.', total.answered, 1),
    _make('hundred', 'Hundred', 'Answer 100 questions.', total.answered, 100),
    _make('five-hundred', 'Five hundred', 'Answer 500 questions.', total.answered, 500),
    _make('thousand', 'One thousand', 'Answer 1,000 questions.', total.answered, 1000),
    _make('streak-3', 'Three days running', 'Study on 3 days in a row.', best, 3),
    _make('streak-7', 'A full week', 'Study on 7 days in a row.', best, 7),
    _make('streak-30', 'A full month', 'Study on 30 days in a row.', best, 30),
    _make('first-exam', 'First exam', 'Finish a timed exam.', exams, 1),
    _make('exam-80', 'Exam 80', 'Score 80% or more in an exam.', topExam, 80),
    _make('perfect', 'Clean sheet', 'Get every question right in a session of 10 or more.', perfect, 10),
    _make('accuracy-80', 'Steady hand', 'Keep 80% accuracy across 100 or more answers.', accuracyBase, 80),
  ];
}

// ---------- exam target ----------

const maxSubjects = 100;

class ExamTarget {
  const ExamTarget({this.title = '', this.date, this.subjectIds = const []});
  final String title;

  /// YYYY-MM-DD, or null when no exam is set.
  final String? date;

  /// Ids of the subjects the exam covers. Empty means every subject.
  final List<String> subjectIds;
}

final _date = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// Whole calendar days from today to the date: 0 is today, negative is the past. Null when not a date.
int? daysUntil(String date, DateTime now) {
  final m = _date.firstMatch(date);
  if (m == null) return null;
  final target = DateTime.utc(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  final today = DateTime.utc(now.year, now.month, now.day);
  return target.difference(today).inDays;
}

ExamTarget cleanExamTarget(Object? raw, [DateTime? now]) {
  final o = raw is Map ? raw : const {};
  final d = o['date'];
  final date = d is String && daysUntil(d, now ?? DateTime.now()) != null ? d : null;
  if (date == null) return const ExamTarget();
  final t = o['title'];
  var title = t is String ? t.trim() : '';
  if (title.length > 120) title = title.substring(0, 120);
  final s = o['subjectIds'];
  final ids = s is List
      ? <String>{for (final x in s) if (x is String && x != '') x}.take(maxSubjects).toList()
      : <String>[];
  return ExamTarget(title: title, date: date, subjectIds: ids);
}

/// The chosen subjects that still exist. Empty means the exam covers every subject.
List<String> liveSubjects(List<String> chosen, List<String> existing) {
  final have = existing.toSet();
  return [for (final id in chosen) if (have.contains(id)) id];
}

/// About how many questions a day it takes to go through [count] questions in [days].
int? paceFor(int count, int days) => count <= 0 || days <= 0 ? null : (count / days).ceil();

class StudyPlan {
  const StudyPlan(this.unseen, this.coverage, this.perDay);
  final int unseen, coverage;
  final int? perDay;
}

StudyPlan studyPlan(int total, num seen, int days) {
  final done = math.max(0, math.min(total, seen.floor()));
  final unseen = math.max(0, total - done);
  return StudyPlan(unseen, total > 0 ? jsRound(done / total * 100).toInt() : 0, paceFor(unseen, days));
}

// ---------- week plan ----------

class PlanDay {
  const PlanDay(this.day, this.kind, this.fresh, this.revise);
  final String day;

  /// 'study', 'light' (the day before the exam, revision only) or 'exam'.
  final String kind;
  final int fresh, revise;
}

/// The next days up to the exam (at most 7). A rule of thumb, not a promise.
List<PlanDay> weekPlan(String? examDate, int total, num seen, List<({String day, int count})> due, DateTime now) {
  if (examDate == null) return [];
  final left = daysUntil(examDate, now);
  if (left == null || left <= 0) return [];
  final usable = math.max(1, left - 1);
  final perDay = studyPlan(total, seen, usable).perDay ?? 0;
  final count = math.min(7, left + 1);
  final start = dayKey(now);
  return [
    for (var i = 0; i < count; i++)
      () {
        final day = shiftDay(start, i);
        final revise = due.where((x) => x.day == day).map((x) => x.count).firstOrNull ?? 0;
        if (i == left) return PlanDay(day, 'exam', 0, 0);
        if (i == left - 1) return PlanDay(day, 'light', 0, revise);
        return PlanDay(day, 'study', perDay, revise);
      }()
  ];
}
