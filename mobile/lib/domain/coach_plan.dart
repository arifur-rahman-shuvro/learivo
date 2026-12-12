import 'coach.dart';

/// What the student chose for the Coach. Kept on this phone.
class CoachSettings {
  const CoachSettings({
    this.enabled = false,
    this.tone = 'mix',
    this.studyTime = '18:00',
    this.quietStart = '22:00',
    this.quietEnd = '07:00',
    this.kinds = const {},
    this.maxPerDay = 2,
  });
  final bool enabled;
  final String tone; // mix, motivating, funny, firm
  final String studyTime, quietStart, quietEnd; // HH:MM
  final Map<String, bool> kinds; // only the ones switched off are stored
  final int maxPerDay;

  CoachSettings copyWith({bool? enabled, String? tone, String? studyTime, String? quietStart, String? quietEnd, Map<String, bool>? kinds, int? maxPerDay}) => CoachSettings(
        enabled: enabled ?? this.enabled,
        tone: tone ?? this.tone,
        studyTime: studyTime ?? this.studyTime,
        quietStart: quietStart ?? this.quietStart,
        quietEnd: quietEnd ?? this.quietEnd,
        kinds: kinds ?? this.kinds,
        maxPerDay: maxPerDay ?? this.maxPerDay,
      );

  bool kindOn(String k) => kinds[k] != false;

  Map<String, dynamic> toJson() => {'enabled': enabled, 'tone': tone, 'studyTime': studyTime, 'quietStart': quietStart, 'quietEnd': quietEnd, 'kinds': kinds, 'maxPerDay': maxPerDay};

  /// Checks stored data before trusting it.
  static CoachSettings clean(Object? raw) {
    if (raw is! Map) return const CoachSettings();
    String time(Object? v, String d) => v is String && RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(v) ? v : d;
    final tone = raw['tone'];
    final off = <String, bool>{};
    final k = raw['kinds'];
    if (k is Map) {
      for (final e in k.entries) {
        if (e.value == false && coachKinds.contains(e.key)) off['${e.key}'] = false;
      }
    }
    final max = raw['maxPerDay'];
    return CoachSettings(
      enabled: raw['enabled'] == true,
      tone: tone is String && const ['mix', 'motivating', 'funny', 'firm'].contains(tone) ? tone : 'mix',
      studyTime: time(raw['studyTime'], '18:00'),
      quietStart: time(raw['quietStart'], '22:00'),
      quietEnd: time(raw['quietEnd'], '07:00'),
      kinds: off,
      maxPerDay: max is int && max >= 1 && max <= 3 ? max : 2,
    );
  }

  /// True when the quiet hours cover the study time, which would silence the daily message.
  bool get studyTimeIsQuiet {
    int m(String t) => int.parse(t.substring(0, 2)) * 60 + int.parse(t.substring(3, 5));
    final t = m(studyTime), a = m(quietStart), b = m(quietEnd);
    if (a == b) return false;
    return a < b ? t >= a && t < b : t >= a || t < b;
  }
}

const coachKinds = ['daily', 'streak', 'revision', 'exam', 'weak', 'comeback', 'weekly'];

/// The student's real numbers right now, from this phone's data.
class CoachSnapshot {
  const CoachSnapshot({
    required this.userId,
    required this.displayName,
    required this.dailyGoal,
    required this.answeredToday,
    required this.streak,
    required this.daysSinceLastAnswer,
    required this.dueCards,
    required this.examDate,
    required this.examTitle,
    required this.weakSubject,
    required this.weakPercent,
    required this.weekAnswered,
    required this.weekPercent,
    required this.prevWeekPercent,
    required this.totalAnswers,
  });
  final String userId, displayName;
  final int dailyGoal, answeredToday, streak;

  /// 0 when the student answered today; null when there is no answer at all.
  final int? daysSinceLastAnswer;
  final int dueCards;
  final String? examDate;
  final String examTitle;
  final String? weakSubject;
  final int? weakPercent;
  final int weekAnswered;
  final int? weekPercent, prevWeekPercent;
  final int totalAnswers;
}

/// A message already scheduled earlier (so today's cap and gap count it).
class CoachSent {
  const CoachSent(this.at, this.kind);
  final DateTime at;
  final String kind;
}

class PlannedAlert {
  const PlannedAlert(this.at, this.decision);
  final DateTime at;
  final CoachDecision decision;
}

String _two(int n) => n.toString().padLeft(2, '0');
String _date(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';
int _min(String t) => int.parse(t.substring(0, 2)) * 60 + int.parse(t.substring(3, 5));

/// Works out which Coach messages to schedule for the next [days] days.
///
/// A phone cannot ask a server what to say later, so the plan is made now from the real numbers and
/// remade every time the app opens or finishes a session. To keep every message true, the plan only
/// assumes what is certain: tomorrow's streak message exists only if today already counted, later
/// days assume nothing was practised, and "days away" counts up from the last answer.
List<PlannedAlert> planCoach(CoachSettings s, CoachSnapshot snap, DateTime now, {List<CoachSent> alreadySent = const [], int days = 4}) {
  if (!s.enabled) return const [];
  final out = <PlannedAlert>[];
  final study = _min(s.studyTime);
  final quietStart = _min(s.quietStart);
  // Like the website's server, look every 30 minutes from the study time until shortly before quiet hours.
  final slots = <int>[for (var m = study; m < 24 * 60 && (quietStart <= study || m < quietStart); m += 30) m];

  for (var d = 0; d < days; d++) {
    final day = DateTime(now.year, now.month, now.day + d);
    final dateText = _date(day);
    final sentKinds = <String>[];
    var sentToday = 0;
    DateTime? last;
    for (final x in alreadySent) {
      if (_date(x.at) == dateText) {
        sentKinds.add(x.kind);
        sentToday++;
        if (last == null || x.at.isAfter(last)) last = x.at;
      }
    }
    for (final slot in slots) {
      final at = DateTime(day.year, day.month, day.day, slot ~/ 60, slot % 60);
      if (!at.isAfter(now.add(const Duration(minutes: 1)))) continue;
      final practisedToday = snap.answeredToday > 0;
      final since = snap.daysSinceLastAnswer;
      final facts = CoachFacts(
        userId: snap.userId,
        localNow: '${dateText}T${_two(slot ~/ 60)}:${_two(slot % 60)}:00',
        tone: s.tone,
        studyTime: s.studyTime,
        quietStart: s.quietStart,
        quietEnd: s.quietEnd,
        kinds: {for (final e in s.kinds.entries) e.key: e.value},
        maxPerDay: s.maxPerDay,
        snoozeUntil: null,
        displayName: snap.displayName,
        dailyGoal: snap.dailyGoal,
        answeredToday: d == 0 ? snap.answeredToday : 0,
        streak: d == 0 ? snap.streak : (d == 1 && practisedToday ? snap.streak : 0),
        daysAway: since == null ? null : since + d,
        dueCards: snap.dueCards,
        examDate: snap.examDate,
        examTitle: snap.examTitle,
        weakSubject: snap.weakSubject,
        weakPercent: snap.weakPercent,
        weekAnswered: snap.weekAnswered,
        weekPercent: snap.weekPercent,
        prevWeekPercent: snap.prevWeekPercent,
        sentToday: sentToday,
        sentKindsToday: List.of(sentKinds),
        lastSentAt: last?.toUtc().toIso8601String(),
        ignoredInARow: 0,
        totalAnswers: snap.totalAnswers,
      );
      final dec = decideCoach(facts, at.toUtc());
      if (dec == null) continue;
      out.add(PlannedAlert(at, dec));
      sentKinds.add(dec.kind);
      sentToday++;
      last = at;
    }
  }
  return out;
}
