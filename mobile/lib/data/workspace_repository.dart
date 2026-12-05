import 'dart:convert';

import 'package:drift/drift.dart';

import '../core/ids.dart';
import '../domain/goals.dart';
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

  // ---------- exam target ----------

  Future<ExamTarget> examTarget() async {
    final row = await (db.select(db.kvEntries)..where((t) => t.key.equals('pref.exam_target'))).getSingleOrNull();
    if (row == null) return const ExamTarget();
    try {
      return cleanExamTarget(jsonDecode(row.value), _now());
    } catch (_) {
      return const ExamTarget();
    }
  }

  /// Sets the next exam, or clears it when [date] is null. Last change wins, like the web.
  Future<ExamTarget> setExamTarget({required String title, required String? date, required List<String> subjectIds}) async {
    final t = cleanExamTarget({'title': title, 'date': date, 'subjectIds': subjectIds}, _now());
    await db.transaction(() async {
      await db.into(db.kvEntries).insertOnConflictUpdate(KvEntriesCompanion.insert(
          key: 'pref.exam_target', value: jsonEncode({'title': t.title, 'date': t.date, 'subjectIds': t.subjectIds})));
      await _queue('exam', 'target', 'exam_set', {'title': t.title, 'date': t.date, 'subject_ids': t.subjectIds});
    });
    return t;
  }

  /// Top-level subjects, for choosing what an exam covers.
  Future<List<TaxonomyNode>> topSubjects() => (db.select(db.taxonomyNodes)
        ..where((t) => t.parentId.isNull() & t.kind.equals('subject'))
        ..orderBy([(t) => OrderingTerm.asc(t.position), (t) => OrderingTerm.asc(t.name)]))
      .get();

  /// Active questions an exam covers, and how many of them were answered at least once in a
  /// finished session. No chosen subjects means the whole bank.
  Future<({int total, int seen})> examScope(List<String> subjectIds) async {
    final nodes = await db.select(db.taxonomyNodes).get();
    final inScope = <String>{};
    void walk(String id) {
      if (!inScope.add(id)) return;
      for (final n in nodes.where((n) => n.parentId == id)) {
        walk(n.id);
      }
    }

    for (final id in subjectIds) {
      walk(id);
    }
    final questions = await (db.select(db.questions)..where((t) => t.status.equals('active'))).get();
    final ids = {
      for (final q in questions)
        if (subjectIds.isEmpty || (q.taxonomyNodeId != null && inScope.contains(q.taxonomyNodeId))) q.id
    };
    final rows = await (db.select(db.attemptItems).join([
      innerJoin(db.attempts, db.attempts.id.equalsExp(db.attemptItems.attemptId)),
    ])
          ..where(db.attempts.status.equals('submitted') &
              db.attemptItems.isCorrect.isNotNull() &
              db.attemptItems.response.isNotNull() &
              db.attemptItems.questionId.isNotNull()))
        .get();
    final practised = {for (final r in rows) r.readTable(db.attemptItems).questionId!};
    return (total: ids.length, seen: ids.where(practised.contains).length);
  }
}
