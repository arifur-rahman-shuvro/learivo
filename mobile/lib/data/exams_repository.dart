import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';

import '../core/ids.dart';
import '../domain/exam_rules.dart';
import '../domain/paper.dart';
import 'attempts_repository.dart';
import 'db/app_database.dart';

/// A saved exam: a title, marking, a time limit and rules for drawing its questions.
class SavedExam {
  const SavedExam({
    required this.id,
    required this.title,
    required this.instructions,
    required this.timeLimitSec,
    required this.marksCorrect,
    required this.marksWrong,
    required this.randomize,
    required this.rules,
  });
  final String id, title, instructions;
  final int? timeLimitSec;
  final double marksCorrect, marksWrong;
  final bool randomize;
  final List<ExamRule> rules;

  int get total => rules.fold(0, (n, r) => n + r.count);
}

/// Saved exams on this phone. The last change wins, like the web.
class ExamsRepository {
  ExamsRepository(this.db, this.attempts, {DateTime Function()? now}) : _now = now ?? DateTime.now;
  final AppDatabase db;
  final AttemptsRepository attempts;
  final DateTime Function() _now;

  SavedExam _from(Exam e) => SavedExam(
        id: e.id,
        title: e.title,
        instructions: e.instructions,
        timeLimitSec: e.timeLimitSec,
        marksCorrect: e.marksCorrect,
        marksWrong: e.marksWrong,
        randomize: e.randomize,
        rules: [for (final r in jsonDecode(e.rules) as List) ExamRule.fromJson(Map<String, dynamic>.from(r as Map))],
      );

  Future<List<SavedExam>> exams() async {
    final rows = await (db.select(db.exams)
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt), (t) => OrderingTerm.asc(t.title)]))
        .get();
    return [for (final r in rows) _from(r)];
  }

  Future<SavedExam?> get(String id) async {
    final r = await (db.select(db.exams)..where((t) => t.id.equals(id))).getSingleOrNull();
    return r == null ? null : _from(r);
  }

  /// Makes a new exam (id null) or changes one. Throws [FormatException] with the web's message.
  Future<String> save({
    String? id,
    required String title,
    String instructions = '',
    int? timeLimitSec,
    double marksCorrect = 1,
    double marksWrong = 0,
    bool randomize = true,
    required List<ExamRule> rules,
  }) async {
    final problem = examProblem(title, rules);
    if (problem != null) throw FormatException(problem);
    if (instructions.length > 5000) throw const FormatException('The instructions are too long.');
    if (timeLimitSec != null && (timeLimitSec < 60 || timeLimitSec > 86400)) {
      throw const FormatException('The time limit must be from 1 minute to 24 hours.');
    }
    if (marksCorrect < 0 || marksCorrect > 100 || marksWrong < 0 || marksWrong > 100) {
      throw const FormatException('Marks must be from 0 to 100.');
    }
    final examId = id ?? newId();
    final t = title.trim();
    await db.transaction(() async {
      await db.into(db.exams).insertOnConflictUpdate(ExamsCompanion.insert(
            id: examId,
            title: t,
            timeLimitSec: Value(timeLimitSec),
            marksCorrect: Value(marksCorrect),
            marksWrong: Value(marksWrong),
            randomize: Value(randomize),
            rules: Value(jsonEncode([for (final r in rules) r.toJson()])),
            instructions: Value(instructions),
            updatedAt: Value(_now().toUtc()),
          ));
      await _queue(examId, 'examdef_save', {
        'title': t,
        'instructions': instructions,
        'time_limit_sec': timeLimitSec,
        'marks_correct': marksCorrect,
        'marks_wrong': marksWrong,
        'randomize': randomize,
        'rules': [for (final r in rules) r.toJson()],
      });
    });
    return examId;
  }

  Future<void> delete(String id) async {
    await db.transaction(() async {
      await (db.delete(db.exams)..where((t) => t.id.equals(id))).go();
      await _queue(id, 'examdef_delete', {});
    });
  }

  Future<void> _queue(String id, String op, Map<String, dynamic> payload) async {
    await (db.delete(db.outbox)..where((t) => t.entity.equals('examdef') & t.entityId.equals(id))).go();
    await db.into(db.outbox).insert(OutboxCompanion.insert(
          entity: 'examdef',
          entityId: id,
          op: op,
          payload: jsonEncode(payload),
          createdAt: _now().toUtc(),
        ));
  }

  // ---------- drawing ----------

  Future<({List<Question> pool, bool Function(String?, String) inside})> _scope() async {
    final nodes = await db.select(db.taxonomyNodes).get();
    final questions = await (db.select(db.questions)..where((t) => t.status.equals('active'))).get();
    final byId = {for (final q in questions) q.id: q};
    final cache = <String, Set<String>>{};
    Set<String> subtree(String id) => cache.putIfAbsent(id, () {
          final out = <String>{};
          void walk(String x) {
            if (!out.add(x)) return;
            for (final n in nodes.where((n) => n.parentId == x)) {
              walk(n.id);
            }
          }

          walk(id);
          return out;
        });
    bool inside(String? nodeId, String qid) {
      if (nodeId == null) return true;
      final node = byId[qid]?.taxonomyNodeId;
      return node != null && subtree(nodeId).contains(node);
    }

    return (pool: questions, inside: inside);
  }

  /// How many questions each rule can get from the bank right now.
  Future<List<RuleCheck>> check(List<ExamRule> rules) async {
    final s = await _scope();
    return checkRules(rules, [for (final q in s.pool) q.id], s.inside);
  }

  /// Draws the exam's questions by its rules and starts the session. Null when nothing could be drawn.
  Future<String?> start(String examId, {Random? rng}) async {
    final exam = await get(examId);
    if (exam == null) return null;
    final r = rng ?? Random();
    final s = await _scope();
    final ids = drawByRules(exam.rules, [for (final q in s.pool) q.id], s.inside, r);
    if (ids.isEmpty) return null;
    final byId = {for (final q in s.pool) q.id: q};
    final picked = [for (final id in ids) byId[id]!];
    if (exam.randomize) picked.shuffle(r);
    return attempts.start(
      PracticeSetup(
        exam: true,
        title: exam.title,
        count: picked.length,
        timeLimitSec: exam.timeLimitSec,
        marksCorrect: exam.marksCorrect,
        marksWrong: exam.marksWrong,
        shuffleOptions: exam.randomize,
      ),
      rng: r,
      picked: picked,
      examId: examId,
    );
  }

  /// A printable page for a saved exam: its details, then questions drawn by its rules.
  /// Null when nothing could be drawn.
  Future<String?> paperFor(SavedExam exam, {required bool key, required bool explanations, Random? rng}) async {
    final r = rng ?? Random();
    final s = await _scope();
    final ids = drawByRules(exam.rules, [for (final q in s.pool) q.id], s.inside, r);
    if (ids.isEmpty) return null;
    final byId = {for (final q in s.pool) q.id: q};
    final picked = [for (final id in ids) byId[id]!];
    if (exam.randomize) picked.shuffle(r);
    return paperHtml(
      [for (final q in picked) PaperQuestion.fromRow(q.qtype, q.stem, q.explanation, q.answerSpec)],
      PaperOptions(
        title: exam.title,
        key: key,
        explanations: explanations,
        exam: ExamMeta(
          instructions: exam.instructions,
          minutes: exam.timeLimitSec == null ? null : (exam.timeLimitSec! / 60).round(),
          marksCorrect: exam.marksCorrect,
          marksWrong: exam.marksWrong,
        ),
      ),
    );
  }
}
