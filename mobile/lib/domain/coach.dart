import 'coach_bank.g.dart';

/// The Coach: decides whether to message the student and what to say. A direct port of the website's
/// `supabase/functions/push/coach.ts` and `messages.ts`; shared fixtures keep both in step.
/// Only true statements (real numbers), one message per kind per day, never in quiet hours, a daily cap,
/// a gap between messages, fewer messages when they are being ignored.

const coachVoices = ['motivating', 'funny', 'firm'];
const minGapHours = 3;
const studyWindowMinutes = 180;
const examMilestones = [30, 14, 7, 3, 1, 0];
const comebackDays = [3, 7, 14];

class Words {
  const Words(this.title, this.body, this.voice);
  final String title, body, voice;
}

/// A small stable number from text (FNV-1a, 32 bit), the same as the website's.
int coachHash(String text) {
  var h = 2166136261;
  for (final c in text.codeUnits) {
    h ^= c;
    h = (h * 16777619) & 0xFFFFFFFF;
  }
  return h;
}

String _fill(String template, Map<String, String> t) => template.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) {
      final v = t[m[1]];
      if (v == null) throw StateError('Unknown token {${m[1]}}');
      return v;
    });

/// Picks the words. In "mix" the voice changes day by day, and so does the variant.
Words composeCoach(String kind, String tone, Map<String, String> tokens, String seed, int dayNumber) {
  final base = coachHash(seed);
  final voice = tone == 'mix' ? coachVoices[(base + dayNumber) % coachVoices.length] : tone;
  final list = coachBank[kind]![voice]!;
  final pick = list[((base ~/ 7) + dayNumber) % list.length];
  return Words(_fill(pick.$1, tokens), _fill(pick.$2, tokens), voice);
}

class CoachFacts {
  const CoachFacts({
    required this.userId,
    required this.localNow,
    required this.tone,
    required this.studyTime,
    required this.quietStart,
    required this.quietEnd,
    required this.kinds,
    required this.maxPerDay,
    required this.snoozeUntil,
    required this.displayName,
    required this.dailyGoal,
    required this.answeredToday,
    required this.streak,
    required this.daysAway,
    required this.dueCards,
    required this.examDate,
    required this.examTitle,
    required this.weakSubject,
    required this.weakPercent,
    required this.weekAnswered,
    required this.weekPercent,
    required this.prevWeekPercent,
    required this.sentToday,
    required this.sentKindsToday,
    required this.lastSentAt,
    required this.ignoredInARow,
    required this.totalAnswers,
  });

  final String userId;
  final String localNow; // 2026-11-25T18:00:00, the student's own time
  final String tone;
  final String studyTime, quietStart, quietEnd; // HH:MM or HH:MM:SS
  final Map<String, Object?> kinds;
  final int maxPerDay;
  final String? snoozeUntil; // ISO instant
  final String displayName;
  final int dailyGoal, answeredToday, streak;
  final int? daysAway;
  final int dueCards;
  final String? examDate; // 2026-12-02
  final String examTitle;
  final String? weakSubject;
  final int? weakPercent;
  final int weekAnswered;
  final int? weekPercent, prevWeekPercent;
  final int sentToday;
  final List<String> sentKindsToday;
  final String? lastSentAt; // ISO instant
  final int ignoredInARow, totalAnswers;

  factory CoachFacts.fromJson(Map<String, dynamic> j) => CoachFacts(
        userId: j['userId'] as String,
        localNow: j['localNow'] as String,
        tone: j['tone'] as String,
        studyTime: j['studyTime'] as String,
        quietStart: j['quietStart'] as String,
        quietEnd: j['quietEnd'] as String,
        kinds: Map<String, Object?>.from(j['kinds'] as Map),
        maxPerDay: j['maxPerDay'] as int,
        snoozeUntil: j['snoozeUntil'] as String?,
        displayName: j['displayName'] as String,
        dailyGoal: j['dailyGoal'] as int,
        answeredToday: j['answeredToday'] as int,
        streak: j['streak'] as int,
        daysAway: j['daysAway'] as int?,
        dueCards: j['dueCards'] as int,
        examDate: j['examDate'] as String?,
        examTitle: j['examTitle'] as String,
        weakSubject: j['weakSubject'] as String?,
        weakPercent: j['weakPercent'] as int?,
        weekAnswered: j['weekAnswered'] as int,
        weekPercent: j['weekPercent'] as int?,
        prevWeekPercent: j['prevWeekPercent'] as int?,
        sentToday: j['sentToday'] as int,
        sentKindsToday: List<String>.from(j['sentKindsToday'] as List),
        lastSentAt: j['lastSentAt'] as String?,
        ignoredInARow: j['ignoredInARow'] as int,
        totalAnswers: j['totalAnswers'] as int,
      );
}

class CoachButton {
  const CoachButton(this.action, this.title);
  final String action, title;
  @override
  bool operator ==(Object o) => o is CoachButton && o.action == action && o.title == title;
  @override
  int get hashCode => Object.hash(action, title);
  @override
  String toString() => '$action:$title';
}

class CoachDecision {
  const CoachDecision({required this.kind, required this.go, required this.title, required this.body, required this.voice, required this.tag, required this.buttons});
  final String kind;

  /// Where a tap goes: quick, revision, insights or weak:<subject>.
  final String go;
  final String title, body, voice, tag;
  final List<CoachButton> buttons;
}

int _minutes(String hhmm) {
  final p = hhmm.split(':');
  return int.parse(p[0]) * 60 + int.parse(p[1]);
}

class _Local {
  const _Local(this.date, this.minute, this.weekday, this.dayNumber);
  final String date;
  final int minute, weekday, dayNumber;
}

_Local _parseLocal(String local) {
  final parts = local.split('T');
  final date = parts[0];
  final minute = _minutes((parts.length > 1 ? parts[1] : '00:00').substring(0, 5));
  final d = date.split('-').map(int.parse).toList();
  final ms = DateTime.utc(d[0], d[1], d[2]).millisecondsSinceEpoch;
  // JavaScript: Sunday is 0. Dart: Sunday is 7.
  final weekday = DateTime.utc(d[0], d[1], d[2]).weekday % 7;
  return _Local(date, minute, weekday, ms ~/ 86400000);
}

bool _inQuiet(int minute, int start, int end) {
  if (start == end) return false;
  return start < end ? minute >= start && minute < end : minute >= start || minute < end;
}

int _daysUntil(String examDate, String localDate) =>
    ((DateTime.parse('${examDate}T00:00:00Z').millisecondsSinceEpoch - DateTime.parse('${localDate}T00:00:00Z').millisecondsSinceEpoch) / 86400000).round();

String _plural(int n, String one) => '$n ${n == 1 ? one : '${one}s'}';

Map<String, String> _tokens(CoachFacts f, _Local local) {
  final left = (f.dailyGoal - f.answeredToday) < 1 ? 1 : f.dailyGoal - f.answeredToday;
  final days = f.examDate != null ? _daysUntil(f.examDate!, local.date) : 0;
  final diff = (f.weekPercent == null || f.prevWeekPercent == null) ? 0 : f.weekPercent! - f.prevWeekPercent!;
  final first = f.displayName.trim().split(RegExp(r'\s+')).first;
  return {
    'name': first.isEmpty ? 'there' : first,
    'left': _plural(left, 'question'),
    'goal': _plural(f.dailyGoal, 'question'),
    'streak': '${f.streak}-day',
    'streakN': '${f.streak}',
    'due': _plural(f.dueCards, 'card'),
    'days': days == 0 ? 'today' : (days == 1 ? 'tomorrow' : '$days days'),
    'exam': f.examTitle.trim().isEmpty ? 'your exam' : f.examTitle.trim(),
    'subject': f.weakSubject ?? 'your weakest subject',
    'pct': f.weakPercent == null ? 'low' : '${f.weakPercent}%',
    'wkN': _plural(f.weekAnswered, 'question'),
    'wkPct': f.weekPercent == null ? '-' : '${f.weekPercent}%',
    'trend': (f.weekPercent == null || f.prevWeekPercent == null || diff.abs() < 1) ? 'steady' : '${diff > 0 ? 'up' : 'down'} ${diff.abs()} point${diff.abs() == 1 ? '' : 's'}',
    'away': _plural(f.daysAway ?? 0, 'day'),
  };
}

/// Today's cap, lowered while messages are being ignored.
int effectiveCap(CoachFacts f) {
  if (f.ignoredInARow >= 10) return 0;
  if (f.ignoredInARow >= 5) {
    final half = f.maxPerDay ~/ 2;
    return half < 1 ? 1 : half;
  }
  return f.maxPerDay;
}

/// What to send to this student right now, or null. [now] is the real instant (snooze and gap checks).
CoachDecision? decideCoach(CoachFacts f, DateTime now) {
  if (f.totalAnswers == 0 && f.streak == 0 && f.examDate == null) return null;
  if (f.snoozeUntil != null && DateTime.parse(f.snoozeUntil!).millisecondsSinceEpoch > now.millisecondsSinceEpoch) return null;

  final local = _parseLocal(f.localNow);
  if (_inQuiet(local.minute, _minutes(f.quietStart), _minutes(f.quietEnd))) return null;
  if (f.sentToday >= effectiveCap(f)) return null;
  if (f.lastSentAt != null && now.millisecondsSinceEpoch - DateTime.parse(f.lastSentAt!).millisecondsSinceEpoch < minGapHours * 3600000) return null;

  final sent = f.sentKindsToday.toSet();
  const studyFamily = ['daily', 'revision', 'weak', 'comeback'];
  final studyDone = studyFamily.any(sent.contains);
  final goalDone = f.answeredToday >= f.dailyGoal;
  final quietStart = _minutes(f.quietStart);
  final toks = _tokens(f, local);
  bool on(String k) => f.kinds[k] != false;
  bool inStudyWindow() {
    final s = _minutes(f.studyTime);
    return local.minute >= s && local.minute < s + studyWindowMinutes;
  }

  CoachDecision make(String kind, String go, List<CoachButton> buttons) {
    final w = composeCoach(kind, f.tone, toks, '${f.userId}:$kind', local.dayNumber);
    return CoachDecision(kind: kind, go: go, title: w.title, body: w.body, voice: w.voice, tag: kind, buttons: buttons);
  }

  const start = CoachButton('start', 'Start 5');
  const later = CoachButton('later', 'Later');

  // 1. Exam countdown on its milestone days, in the study window.
  if (on('exam') && f.examDate != null && !sent.contains('exam') && inStudyWindow()) {
    final d = _daysUntil(f.examDate!, local.date);
    if (examMilestones.contains(d) && !goalDone && f.weakSubject != null) {
      return make('exam', 'weak:${f.weakSubject}', const [CoachButton('start', 'Practise it'), later]);
    }
    if (examMilestones.contains(d) && !goalDone) return make('exam', 'quick', const [start, later]);
  }

  // 2. Streak guard in the evening.
  final streakStart = [19 * 60, _minutes(f.studyTime) + 120].reduce((a, b) => a > b ? a : b);
  if (on('streak') && !sent.contains('streak') && f.streak >= 2 && f.answeredToday == 0 && local.minute >= streakStart && local.minute < quietStart - 30) {
    return make('streak', 'quick', const [CoachButton('start', 'Save my streak'), later]);
  }

  // 3. One study message a day, at the study time, while the goal is not done.
  if (!studyDone && !goalDone && inStudyWindow()) {
    if (on('comeback') && f.daysAway != null && comebackDays.contains(f.daysAway)) {
      return make('comeback', 'quick', const [start, later]);
    }
    if (f.daysAway == null || f.daysAway! < 3) {
      if (on('revision') && f.dueCards >= 8) {
        return make('revision', 'revision', const [CoachButton('start', 'Revise now'), later]);
      }
      if (on('weak') && f.weakSubject != null && f.weakPercent != null && f.weakPercent! < 60 && local.dayNumber % 2 == 0) {
        return make('weak', 'weak:${f.weakSubject}', const [CoachButton('start', 'Try 8'), later]);
      }
      if (on('daily')) return make('daily', 'quick', const [start, later]);
    }
  }

  // 4. Sunday summary, once, in the evening.
  final weeklyFrom = [18 * 60, _minutes(f.studyTime)].reduce((a, b) => a > b ? a : b);
  if (on('weekly') && !sent.contains('weekly') && local.weekday == 0 && f.weekAnswered > 0 && local.minute >= weeklyFrom && local.minute < quietStart - 30) {
    return make('weekly', 'insights', const [CoachButton('start', 'See Insights'), later]);
  }
  return null;
}
