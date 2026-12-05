import 'dart:convert';

import 'package:drift/drift.dart';

import '../core/ids.dart';
import '../domain/streak.dart';
import 'db/app_database.dart';

const defaultDailyGoal = 20;

/// Notes, the daily goal and the numbers shown on Home. Notes and the goal follow "last change wins".
class WorkspaceRepository {
  WorkspaceRepository(this.db, {DateTime Function()? now, String Function()? idFactory})
      : _now = now ?? DateTime.now,
        _newId = idFactory ?? newId;
  final AppDatabase db;
  final DateTime Function() _now;
  final String Function() _newId;

  Future<void> _queue(String entity, String id, String op, Map<String, dynamic> payload) async {
    await (db.delete(db.outbox)..where((t) => t.entity.equals(entity) & t.entityId.equals(id))).go();
    await db.into(db.outbox).insert(OutboxCompanion.insert(
          entity: entity,
          entityId: id,
          op: op,
          payload: jsonEncode(payload),
          createdAt: _now().toUtc(),
        ));
  }

  // ---------- notes ----------

  /// The web's rules: something must be written, at most 10,000 characters, title at most 120.
  static String? validateNote(String title, String body) {
    if (body.trim().isEmpty) return 'Write something in the note.';
    if (body.trim().length > 10000) return 'The note is too long.';
    if (title.trim().length > 120) return 'The title is too long (120 characters at most).';
    return null;
  }

  Future<List<Note>> notes() =>
      (db.select(db.notes)..orderBy([(t) => OrderingTerm.desc(t.updatedAt), (t) => OrderingTerm.asc(t.id)])).get();

  Future<Note?> noteForQuestion(String questionId) =>
      (db.select(db.notes)..where((t) => t.questionId.equals(questionId))).getSingleOrNull();

  /// Saves a note. A question has one note: writing again replaces it.
  Future<String> saveNote({String? id, String? questionId, required String title, required String body}) async {
    final problem = validateNote(title, body);
    if (problem != null) throw ArgumentError(problem);
    late String noteId;
    await db.transaction(() async {
      noteId = id ?? (questionId == null ? null : (await noteForQuestion(questionId))?.id) ?? _newId();
      final now = _now().toUtc();
      await db.into(db.notes).insertOnConflictUpdate(NotesCompanion.insert(
            id: noteId,
            questionId: Value(questionId),
            title: Value(title.trim()),
            body: body.trim(),
            updatedAt: Value(now),
          ));
      await _queue('note', noteId, 'note_save',
          {'id': noteId, 'question_id': questionId, 'title': title.trim(), 'body': body.trim()});
    });
    return noteId;
  }

  Future<void> deleteNote(String id) async {
    await db.transaction(() async {
      await (db.delete(db.notes)..where((t) => t.id.equals(id))).go();
      await _queue('note', id, 'note_delete', {'id': id});
    });
  }

  // ---------- daily goal ----------

  Future<int> dailyGoal() async {
    final row = await (db.select(db.kvEntries)..where((t) => t.key.equals('pref.daily_goal'))).getSingleOrNull();
    return int.tryParse(row?.value ?? '') ?? defaultDailyGoal;
  }

  Future<void> setDailyGoal(int n) async {
    if (n < 1 || n > 500) throw ArgumentError('Choose a goal from 1 to 500.');
    await db.transaction(() async {
      await db.into(db.kvEntries).insertOnConflictUpdate(KvEntriesCompanion.insert(key: 'pref.daily_goal', value: '$n'));
      await _queue('prefs', 'daily_goal', 'goal_set', {'daily_goal': n});
    });
  }

  // ---------- numbers for Home ----------

  /// For each finished session: the local day it finished and how many questions were answered.
  Future<List<({String day, int answered})>> _sessions() async {
    final out = <({String day, int answered})>[];
    final attempts = await (db.select(db.attempts)..where((t) => t.status.equals('submitted'))).get();
    for (final a in attempts) {
      if (a.submittedAt == null) continue;
      final count = a.questionCount - a.unansweredCount;
      out.add((day: dayKey(a.submittedAt!), answered: count));
    }
    return out;
  }

  Future<int> answeredToday() async {
    final today = dayKey(_now());
    return (await _sessions()).where((s) => s.day == today).fold<int>(0, (sum, s) => sum + s.answered);
  }

  Future<int> currentStreak() async {
    final days = {for (final s in await _sessions()) if (s.answered > 0) s.day};
    return streak(days, _now());
  }
}
