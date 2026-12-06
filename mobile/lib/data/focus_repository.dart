import 'dart:convert';

import 'package:drift/drift.dart';

import '../core/ids.dart';
import '../domain/focus.dart';
import 'db/app_database.dart';

/// Focus sessions on this phone, and the timer that is running now. A finished session is saved
/// and queued to send in one step; saving the same session twice changes nothing.
class FocusRepository {
  FocusRepository(this.db, {DateTime Function()? now}) : _now = now ?? DateTime.now;
  final AppDatabase db;
  final DateTime Function() _now;

  static const _activeKey = 'focus.active';
  static const _planKey = 'focus.plan';

  /// Newest first.
  Future<List<FocusSession>> sessions({int limit = 3000}) =>
      (db.select(db.focusSessions)..orderBy([(t) => OrderingTerm.desc(t.startedAt)])..limit(limit)).get();

  Future<void> save(FocusRecord r) async {
    await db.transaction(() async {
      final inserted = await db.into(db.focusSessions).insert(
            FocusSessionsCompanion.insert(
              id: r.id,
              kind: r.kind.name,
              status: r.status,
              startedAt: r.startedAt,
              endedAt: r.endedAt,
              focusSeconds: r.focusSeconds,
              plannedSeconds: Value(r.plannedSeconds),
              localDay: r.localDay,
            ),
            mode: InsertMode.insertOrIgnore,
          );
      if (inserted == 0) return;
      await _queue(r.id, 'focus_save', {
        'kind': r.kind.name,
        'status': r.status,
        'started_at': r.startedAt.toUtc().toIso8601String(),
        'ended_at': r.endedAt.toUtc().toIso8601String(),
        'focus_seconds': r.focusSeconds,
        'planned_seconds': r.plannedSeconds,
        'local_day': r.localDay,
      });
    });
  }

  Future<void> remove(String id) async {
    await db.transaction(() async {
      await (db.delete(db.focusSessions)..where((t) => t.id.equals(id))).go();
      await _queue(id, 'focus_delete', {});
    });
  }

  Future<void> _queue(String id, String op, Map<String, dynamic> payload) async {
    await (db.delete(db.outbox)..where((t) => t.entity.equals('focus') & t.entityId.equals(id))).go();
    await db.into(db.outbox).insert(OutboxCompanion.insert(
          entity: 'focus',
          entityId: id,
          op: op,
          payload: jsonEncode(payload),
          createdAt: _now().toUtc(),
        ));
  }

  // ---------- the running timer and the chosen plan (this phone only) ----------

  Future<String?> _kv(String key) async => (await (db.select(db.kvEntries)..where((t) => t.key.equals(key))).getSingleOrNull())?.value;

  Future<ActiveTimer?> loadActive() async {
    final v = await _kv(_activeKey);
    if (v == null) return null;
    try {
      return cleanActive(jsonDecode(v));
    } catch (_) {
      return null;
    }
  }

  Future<void> saveActive(ActiveTimer? t) async {
    if (t == null) {
      await (db.delete(db.kvEntries)..where((r) => r.key.equals(_activeKey))).go();
    } else {
      await db.into(db.kvEntries).insertOnConflictUpdate(KvEntriesCompanion.insert(key: _activeKey, value: jsonEncode(t.toJson())));
    }
  }

  Future<TimerPlan> loadPlan() async {
    final v = await _kv(_planKey);
    if (v == null) return const TimerPlan();
    try {
      return cleanPlan(jsonDecode(v)) ?? const TimerPlan();
    } catch (_) {
      return const TimerPlan();
    }
  }

  Future<void> savePlan(TimerPlan p) =>
      db.into(db.kvEntries).insertOnConflictUpdate(KvEntriesCompanion.insert(key: _planKey, value: jsonEncode(p.toJson())));

  String newSessionId() => newId();
}
