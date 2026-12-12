import 'dart:convert';

import '../domain/coach_plan.dart';
import '../domain/insights.dart';
import '../platform/notifier.dart';
import 'db/app_database.dart';
import 'review_repository.dart';
import 'stats_repository.dart';
import 'workspace_repository.dart';

/// The Coach on this phone: keeps the student's choices, works out the real numbers from the local
/// data, and schedules the next few days of messages. Remade whenever the app opens or a session ends.
class CoachService {
  CoachService({required this.db, required this.alerts, required this.workspace, required this.review, required this.stats, DateTime Function()? now})
      : _now = now ?? DateTime.now;
  final AppDatabase db;
  final AlertService alerts;
  final WorkspaceRepository workspace;
  final ReviewRepository review;
  final StatsRepository stats;
  final DateTime Function() _now;

  static const _settingsKey = 'pref.coach';
  static const _logKey = 'pref.coach.log';
  static const firstId = 7500;
  static const maxAlerts = 40;

  Future<CoachSettings> load() async {
    final row = await (db.select(db.kvEntries)..where((t) => t.key.equals(_settingsKey))).getSingleOrNull();
    if (row == null) return const CoachSettings();
    try {
      return CoachSettings.clean(jsonDecode(row.value));
    } catch (_) {
      return const CoachSettings();
    }
  }

  Future<void> save(CoachSettings s) => db.into(db.kvEntries).insertOnConflictUpdate(KvEntriesCompanion.insert(key: _settingsKey, value: jsonEncode(s.toJson())));

  Future<List<CoachSent>> _log() async {
    final row = await (db.select(db.kvEntries)..where((t) => t.key.equals(_logKey))).getSingleOrNull();
    if (row == null) return [];
    try {
      return [
        for (final e in jsonDecode(row.value) as List) CoachSent(DateTime.parse((e as Map)['at'] as String).toLocal(), e['kind'] as String),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveLog(List<CoachSent> log) => db.into(db.kvEntries).insertOnConflictUpdate(
        KvEntriesCompanion.insert(key: _logKey, value: jsonEncode([for (final e in log) {'at': e.at.toUtc().toIso8601String(), 'kind': e.kind}])),
      );

  Future<void> _cancelAll() async {
    for (var i = 0; i < maxAlerts; i++) {
      await alerts.cancel(firstId + i);
    }
  }

  /// Cancels every Coach alert and forgets the log, for example when signing out. Never throws.
  Future<void> clearAll() async {
    try {
      await _cancelAll();
      await (db.delete(db.kvEntries)..where((t) => t.key.equals(_logKey))).go();
    } catch (_) {}
  }

  /// The student's real numbers from this phone.
  Future<CoachSnapshot> snapshot(String userId) async {
    final now = _now();
    final today = DateTime(now.year, now.month, now.day);
    final exam = await workspace.examTarget();
    final data = await stats.load();
    final facts = data.facts;

    int daysBetween(DateTime a, DateTime b) => DateTime(b.year, b.month, b.day).difference(DateTime(a.year, a.month, a.day)).inDays;
    final newest = facts.isEmpty ? null : facts.map((f) => f.at).reduce((a, b) => a.isAfter(b) ? a : b);

    final last60 = facts.where((f) => now.difference(f.at).inDays < 60);
    final byTop = <String, List<Fact>>{};
    for (final f in last60) {
      byTop.putIfAbsent(f.path.isEmpty ? 'Unclassified' : f.path.first, () => []).add(f);
    }
    var allowed = byTop.keys.toSet();
    if (exam.subjectIds.isNotEmpty) {
      final names = {for (final t in await workspace.topSubjects()) if (exam.subjectIds.contains(t.id)) t.name};
      allowed = allowed.intersection(names);
    }
    String? weak;
    int? weakPct;
    double? best;
    int bestN = 0;
    for (final e in byTop.entries) {
      if (!allowed.contains(e.key) || e.value.length < 10) continue;
      final acc = e.value.where((f) => f.correct).length / e.value.length;
      if (best == null || acc < best || (acc == best && e.value.length > bestN)) {
        best = acc;
        bestN = e.value.length;
        weak = e.key;
      }
    }
    if (best != null) weakPct = (best * 100).round();

    List<Fact> within(int fromDays, int toDays) => facts.where((f) {
          final d = now.difference(f.at);
          return d.inMinutes >= fromDays * 1440 && d.inMinutes < toDays * 1440;
        }).toList();
    int? pct(List<Fact> l) => l.isEmpty ? null : (l.where((f) => f.correct).length * 100 / l.length).round();
    final week = within(0, 7);
    final prev = within(7, 14);

    return CoachSnapshot(
      userId: userId,
      displayName: '',
      dailyGoal: await workspace.dailyGoal(),
      answeredToday: await workspace.answeredToday(),
      streak: await workspace.currentStreak(),
      daysSinceLastAnswer: newest == null ? null : daysBetween(newest, today),
      dueCards: (await review.due()).length,
      examDate: exam.date == null || exam.date!.compareTo(_dateText(today)) < 0 ? null : exam.date,
      examTitle: exam.title,
      weakSubject: weak,
      weakPercent: weakPct,
      weekAnswered: week.length,
      weekPercent: pct(week),
      prevWeekPercent: pct(prev),
      totalAnswers: facts.length,
    );
  }

  static String _dateText(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Replaces the scheduled Coach messages with the right ones. Never throws: a message that cannot be
  /// scheduled must not break a screen.
  Future<void> refresh(String? userId) async {
    try {
      await _cancelAll();
      final s = await load();
      final now = _now();
      final past = (await _log()).where((e) => !e.at.isAfter(now) && now.difference(e.at).inDays < 3).toList();
      if (!s.enabled || userId == null) {
        await _saveLog(past);
        return;
      }
      final plan = planCoach(s, await snapshot(userId), now, alreadySent: past);
      final shown = plan.take(maxAlerts).toList();
      for (var i = 0; i < shown.length; i++) {
        final a = shown[i];
        await alerts.schedule(id: firstId + i, title: a.decision.title, body: a.decision.body, at: a.at, payload: a.decision.go);
      }
      await _saveLog([...past, for (final a in shown) CoachSent(a.at, a.decision.kind)]);
    } catch (_) {}
  }

  /// A test message a few seconds from now.
  Future<void> sendTest() async {
    await alerts.schedule(id: firstId + maxAlerts, title: 'Coach test', body: 'This is how your Coach messages will look. Tap to open Practice.', at: _now().add(const Duration(seconds: 5)), payload: 'quick');
  }
}
