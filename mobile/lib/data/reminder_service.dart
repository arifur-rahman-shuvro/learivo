import 'dart:convert';


import '../domain/reminder.dart';
import '../platform/notifier.dart';
import 'db/app_database.dart';

/// The daily study reminder. A week of alerts is scheduled ahead and renewed whenever the app opens,
/// so it keeps going without any background work.
class ReminderService {
  ReminderService(this.db, this.alerts, {DateTime Function()? now}) : _now = now ?? DateTime.now;
  final AppDatabase db;
  final AlertService alerts;
  final DateTime Function() _now;

  static const _key = 'pref.reminder';
  static const firstId = 7400;
  static const days = 7;

  Future<ReminderSettings> load() async {
    final row = await (db.select(db.kvEntries)..where((t) => t.key.equals(_key))).getSingleOrNull();
    if (row == null) return const ReminderSettings();
    try {
      return ReminderSettings.clean(jsonDecode(row.value));
    } catch (_) {
      return const ReminderSettings();
    }
  }

  Future<void> save(ReminderSettings s) =>
      db.into(db.kvEntries).insertOnConflictUpdate(KvEntriesCompanion.insert(key: _key, value: jsonEncode(s.toJson())));

  /// Cancels every reminder alert, for example when signing out. Never throws.
  Future<void> clearAlerts() async {
    try {
      for (var i = 0; i < days; i++) {
        await alerts.cancel(firstId + i);
      }
      await alerts.cancel(7301); // the focus timer's alert (see focus_screen.dart)
    } catch (_) {}
  }

  /// Replaces the scheduled alerts with the right ones. Never throws: a reminder that cannot be set
  /// must not break the screen.
  Future<void> refresh(ReminderSettings s, {required bool practisedToday}) async {
    try {
      for (var i = 0; i < days; i++) {
        await alerts.cancel(firstId + i);
      }
      final times = nextReminders(_now(), s, practisedToday: practisedToday, days: days);
      for (final t in times) {
        // The slot is the day's distance from today, so each day keeps its own alert.
        final slot = DateTime(t.year, t.month, t.day).difference(DateTime(_now().year, _now().month, _now().day)).inDays;
        await alerts.schedule(
          id: firstId + slot,
          title: 'Time to study',
          body: 'A few questions today keep your streak and your memory going.',
          at: t,
        );
      }
    } catch (_) {}
  }
}
