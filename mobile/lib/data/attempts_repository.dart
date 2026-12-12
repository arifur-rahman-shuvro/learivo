import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';

import '../core/ids.dart';
import '../domain/grading.dart';
import 'db/app_database.dart';
import 'practice_picker.dart';

class PracticeSetup {
  const PracticeSetup({
    this.count = 10,
    this.difficulty,
    this.instantFeedback = true,
    this.shuffleOptions = false,
    this.exam = false,
    this.title = '',
    this.timeLimitSec,
    this.marksCorrect = 1,
    this.marksWrong = 0,
    this.nodeId,
    this.tagId,
    this.collectionId,
    this.filter = 'all',
  });
  final String? nodeId, tagId, collectionId;

  /// One of the filters in practice_pick.dart; 'all' draws from everything chosen.
  final String filter;
  final bool exam;
  final String title;
  final int? timeLimitSec;
  final double marksCorrect, marksWrong;
  final int count;
  final int? difficulty;
  final bool instantFeedback;
  final bool shuffleOptions;
}

/// One question in a session, as it was shown (a frozen copy).
/// The web's limits for a timed exam. Returns null when the setup is fine.
String? validateExamSetup(PracticeSetup s) {
  if (s.title.trim().length > 120) return 'The title is too long (120 characters at most).';
  final t = s.timeLimitSec;
  if (t != null && (t < 60 || t > 86400)) return 'The time limit must be from 1 minute to 24 hours.';
  if (s.marksCorrect < 0 || s.marksCorrect > 100 || s.marksWrong < 0 || s.marksWrong > 100) {
    return 'Marks must be from 0 to 100.';
  }
  return null;
}

/// Seconds left on a timed session, never below zero. Null when there is no limit.
int? remainingSeconds(DateTime? startedAt, int? limitSec, DateTime now) {
  if (limitSec == null || startedAt == null) return null;
  final left = limitSec - now.difference(startedAt).inSeconds;
  return left < 0 ? 0 : left;
}

String clock(int seconds) {
  final h = seconds ~/ 3600, m = (seconds % 3600) ~/ 60, s = seconds % 60;
  String p(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${p(m)}:${p(s)}' : '${p(m)}:${p(s)}';
}

class SessionItem {
  SessionItem(this.row);
  final AttemptItem row;

  Map<String, dynamic> get snapshot => jsonDecode(row.snapshot) as Map<String, dynamic>;
  QuestionType get qtype => questionTypeFromName(snapshot['qtype'] as String);
  String get stem => snapshot['stem'] as String;
  String get explanation => (snapshot['explanation'] as String?) ?? '';
  Map<String, dynamic> get answerJson => Map<String, dynamic>.from(snapshot['answer'] as Map);
  AnswerSpec get answer => AnswerSpec.fromJson(answerJson);
  Response? get response =>
      row.response == null ? null : Response.fromJson(jsonDecode(row.response!) as Map<String, dynamic>);
  bool get answered => isAnswered(response);

  /// Live marking (used for instant feedback and for the final result).
  Outcome get outcome => grade(qtype, answer, response);

  /// Verdict as stored after submit (credit), falling back to live marking.
  Verdict get verdict {
    if (!answered) return Verdict.unanswered;
    final c = row.credit;
    if (c == null) return outcome.verdict;
    return c >= 1
        ? Verdict.correct
        : c > 0
            ? Verdict.partial
            : Verdict.wrong;
  }
}

class SessionView {
  SessionView(this.attempt, this.items);
  final Attempt attempt;
  final List<SessionItem> items;
}

/// Practice sessions on this phone. Everything is written at once, so a killed app resumes exactly
/// where the student was.
class AttemptsRepository {
  AttemptsRepository(this.db, {DateTime Function()? now}) : _now = now ?? DateTime.now;
  final AppDatabase db;
  final DateTime Function() _now;

  /// Draws questions from the bank and starts a session. Returns null when no question matches.
  Future<String?> start(PracticeSetup setup, {Random? rng, List<Question>? picked, String? examId}) async {
    final r = rng ?? Random();
    if (setup.exam) {
      final problem = validateExamSetup(setup);
      if (problem != null) throw ArgumentError(problem);
    }
    final List<Question> chosen;
    if (picked != null) {
      if (picked.isEmpty) return null;
      chosen = picked;
    } else {
      final drawn = await PracticePicker(db, now: _now).pick(
        nodeId: setup.nodeId,
        tagId: setup.tagId,
        collectionId: setup.collectionId,
        difficulty: setup.difficulty,
        filter: setup.filter,
        count: setup.count,
        rng: r,
      );
      if (drawn.isEmpty) return null;
      chosen = drawn;
    }
    final id = newId();
    final now = _now().toUtc();
    // The subject path is frozen into each question's copy, so Progress can group by subject.
    final nodes = {for (final n in await db.select(db.taxonomyNodes).get()) n.id: n};
    List<String> pathOf(String? nodeId) {
      final out = <String>[];
      var cur = nodeId == null ? null : nodes[nodeId];
      while (cur != null) {
        out.insert(0, cur.name);
        cur = cur.parentId == null ? null : nodes[cur.parentId];
      }
      return out;
    }

    await db.transaction(() async {
      await db.into(db.attempts).insert(AttemptsCompanion.insert(
            id: id,
            kind: setup.exam ? 'exam' : 'practice',
            status: 'in_progress',
            questionCount: chosen.length,
            title: Value(setup.title.trim().isNotEmpty ? setup.title.trim() : (setup.exam ? 'Exam' : 'Practice')),
            instantFeedback: Value(setup.exam ? false : setup.instantFeedback),
            timeLimitSec: Value(setup.timeLimitSec),
            marksCorrect: Value(setup.marksCorrect),
            marksWrong: Value(setup.marksWrong),
            startedAt: Value(now),
            examId: Value(examId),
          ));
      for (var i = 0; i < chosen.length; i++) {
        final spec = jsonDecode(chosen[i].answerSpec) as Map<String, dynamic>;
        if (setup.shuffleOptions && spec['options'] is List) {
          spec['options'] = ([...(spec['options'] as List)]..shuffle(r));
        }
        await db.into(db.attemptItems).insert(AttemptItemsCompanion.insert(
              id: newId(),
              attemptId: id,
              position: i,
              questionId: Value(chosen[i].id),
              snapshot: jsonEncode({
                'qtype': chosen[i].qtype,
                'stem': chosen[i].stem,
                'explanation': chosen[i].explanation ?? '',
                'answer': spec,
                'difficulty': chosen[i].difficulty,
                'path': pathOf(chosen[i].taxonomyNodeId),
              }),
            ));
      }
    });
    return id;
  }

  Future<SessionView?> get(String id) async {
    final a = await (db.select(db.attempts)..where((t) => t.id.equals(id))).getSingleOrNull();
    if (a == null) return null;
    final items = await (db.select(db.attemptItems)
          ..where((t) => t.attemptId.equals(id))
          ..orderBy([(t) => OrderingTerm.asc(t.position)]))
        .get();
    return SessionView(a, [for (final i in items) SessionItem(i)]);
  }

  /// The newest unfinished session, for "Resume".
  Future<Attempt?> inProgress() => (db.select(db.attempts)
        ..where((t) => t.status.equals('in_progress'))
        ..orderBy([(t) => OrderingTerm.desc(t.startedAt)])
        ..limit(1))
      .getSingleOrNull();

  Future<List<Attempt>> recent({int limit = 10}) => (db.select(db.attempts)
        ..where((t) => t.status.equals('submitted'))
        ..orderBy([(t) => OrderingTerm.desc(t.startedAt)])
        ..limit(limit))
      .get();

  /// Saves an answer, flag, time or confidence for one question. Pass [clearResponse] to remove an answer.
  Future<void> patchItem(
    String attemptId,
    int position, {
    Response? response,
    bool clearResponse = false,
    bool? flagged,
    int? seconds,
    String? confidence,
    bool clearConfidence = false,
  }) {
    return (db.update(db.attemptItems)
          ..where((t) => t.attemptId.equals(attemptId) & t.position.equals(position)))
        .write(AttemptItemsCompanion(
      response: clearResponse
          ? const Value(null)
          : response != null
              ? Value(jsonEncode(response.toJson()))
              : const Value.absent(),
      flagged: flagged == null ? const Value.absent() : Value(flagged),
      seconds: seconds == null ? const Value.absent() : Value(seconds.clamp(0, 86400)),
      confidence: clearConfidence
          ? const Value(null)
          : confidence == null
              ? const Value.absent()
              : Value(confidence),
    ));
  }

  /// Marks every question, stores the grades and totals, and closes the session.
  Future<void> submit(String attemptId) async {
    final view = await get(attemptId);
    if (view == null) throw StateError('Session not found');
    final a = view.attempt;
    final outcomes = [for (final i in view.items) i.outcome];
    final t = tally(outcomes, a.marksCorrect, a.marksWrong);
    final seconds = view.items.fold<int>(0, (s, i) => s + (i.row.seconds ?? 0));
    final submittedAt = _now().toUtc();
    await db.transaction(() async {
      for (var k = 0; k < view.items.length; k++) {
        final o = outcomes[k];
        await (db.update(db.attemptItems)..where((x) => x.id.equals(view.items[k].row.id))).write(
          AttemptItemsCompanion(
            isCorrect: Value(o.verdict == Verdict.correct),
            credit: Value(o.credit),
            marks: Value(marksFor(o, a.marksCorrect, a.marksWrong)),
          ),
        );
      }
      await (db.update(db.attempts)..where((x) => x.id.equals(attemptId))).write(AttemptsCompanion(
        status: const Value('submitted'),
        score: Value(t.score),
        correctCount: Value(t.correct),
        partialCount: Value(t.partial),
        wrongCount: Value(t.wrong),
        unansweredCount: Value(t.unanswered),
        secondsSpent: Value(seconds),
        submittedAt: Value(submittedAt),
      ));
      await db.into(db.outbox).insert(OutboxCompanion.insert(
            entity: 'attempt',
            entityId: attemptId,
            op: 'submit',
            payload: jsonEncode({
              'attempt': {
                'id': attemptId,
                'exam_id': a.examId,
                'kind': a.kind,
                'title': a.title.trim().isEmpty ? 'Practice' : a.title,
                'instant_feedback': a.instantFeedback,
                'time_limit_sec': a.timeLimitSec,
                'marks_correct': a.marksCorrect,
                'marks_wrong': a.marksWrong,
                'question_count': a.questionCount,
                'started_at': (a.startedAt ?? submittedAt).toUtc().toIso8601String(),
              },
              'totals': {
                'score': t.score,
                'correct_count': t.correct,
                'partial_count': t.partial,
                'wrong_count': t.wrong,
                'unanswered_count': t.unanswered,
                'seconds_spent': seconds,
                'submitted_at': submittedAt.toIso8601String(),
              },
              'items': [
                for (var k = 0; k < view.items.length; k++)
                  {
                    'position': view.items[k].row.position,
                    'question_id': view.items[k].row.questionId,
                    'snapshot': view.items[k].snapshot,
                    'response': view.items[k].response?.toJson(),
                    'flagged': view.items[k].row.flagged,
                    'is_correct': outcomes[k].verdict == Verdict.correct,
                    'credit': outcomes[k].credit,
                    'marks': marksFor(outcomes[k], a.marksCorrect, a.marksWrong),
                    'seconds': (view.items[k].row.seconds ?? 0).clamp(0, 86400),
                    'confidence': view.items[k].row.confidence,
                  },
              ],
            }),
            createdAt: submittedAt,
          ));
    });
  }

  /// Puts a finished session back from a backup and queues it for the account, like a session finished
  /// here. [items] carry the frozen question and what the student did.
  Future<String> restoreFinished({
    required String kind,
    required String title,
    required String? examId,
    required bool instantFeedback,
    required int? timeLimitSec,
    required double marksCorrect,
    required double marksWrong,
    required DateTime startedAt,
    required DateTime submittedAt,
    required int secondsSpent,
    required List<
            ({
              String? questionId,
              Map<String, dynamic> snapshot,
              Map<String, dynamic>? response,
              bool flagged,
              int seconds,
              String? mistakeReason,
              String? confidence,
              String verdict,
              double credit,
              double marks,
            })>
        items,
  }) async {
    final id = newId();
    int count(String v) => items.where((x) => x.verdict == v).length;
    final score = (items.fold<double>(0, (n, x) => n + x.marks) * 100).round() / 100;
    final safeTitle = title.trim().isEmpty ? 'Practice' : title;
    await db.transaction(() async {
      await db.into(db.attempts).insert(AttemptsCompanion.insert(
            id: id,
            kind: kind,
            status: 'submitted',
            questionCount: items.length,
            title: Value(safeTitle),
            instantFeedback: Value(instantFeedback),
            timeLimitSec: Value(timeLimitSec),
            marksCorrect: Value(marksCorrect),
            marksWrong: Value(marksWrong),
            startedAt: Value(startedAt.toUtc()),
            examId: Value(examId),
            score: Value(score),
            correctCount: Value(count('correct')),
            partialCount: Value(count('partial')),
            wrongCount: Value(count('wrong')),
            unansweredCount: Value(count('unanswered')),
            secondsSpent: Value(secondsSpent),
            submittedAt: Value(submittedAt.toUtc()),
          ));
      for (var i = 0; i < items.length; i++) {
        final x = items[i];
        await db.into(db.attemptItems).insert(AttemptItemsCompanion.insert(
              id: newId(),
              attemptId: id,
              position: i,
              questionId: Value(x.questionId),
              snapshot: jsonEncode(x.snapshot),
              response: Value(x.response == null ? null : jsonEncode(x.response)),
              flagged: Value(x.flagged),
              isCorrect: Value(x.verdict == 'correct'),
              marks: Value(x.marks),
              credit: Value(x.credit),
              mistakeReason: Value(x.mistakeReason),
              seconds: Value(x.seconds),
              confidence: Value(x.confidence),
            ));
      }
      await db.into(db.outbox).insert(OutboxCompanion.insert(
            entity: 'attempt',
            entityId: id,
            op: 'submit',
            payload: jsonEncode({
              'attempt': {
                'id': id,
                'exam_id': examId,
                'kind': kind,
                'title': safeTitle,
                'instant_feedback': instantFeedback,
                'time_limit_sec': timeLimitSec,
                'marks_correct': marksCorrect,
                'marks_wrong': marksWrong,
                'question_count': items.length,
                'started_at': startedAt.toUtc().toIso8601String(),
              },
              'totals': {
                'score': score,
                'correct_count': count('correct'),
                'partial_count': count('partial'),
                'wrong_count': count('wrong'),
                'unanswered_count': count('unanswered'),
                'seconds_spent': secondsSpent,
                'submitted_at': submittedAt.toUtc().toIso8601String(),
              },
              'items': [
                for (var i = 0; i < items.length; i++)
                  {
                    'position': i,
                    'question_id': items[i].questionId,
                    'snapshot': items[i].snapshot,
                    'response': items[i].response,
                    'flagged': items[i].flagged,
                    'is_correct': items[i].verdict == 'correct',
                    'credit': items[i].credit,
                    'marks': items[i].marks,
                    'seconds': items[i].seconds.clamp(0, 86400),
                    'confidence': items[i].confidence,
                  },
              ],
            }),
            createdAt: submittedAt.toUtc(),
          ));
      // The reason for a mistake travels as its own change, as when it is set here.
      for (var i = 0; i < items.length; i++) {
        final r = items[i].mistakeReason;
        if (r != null) await setMistakeReason(id, i, r);
      }
    });
    return id;
  }

  /// The student's own reason for a missed question. Pass null to clear it. Last change wins.
  Future<void> setMistakeReason(String attemptId, int position, String? reason) async {
    const allowed = {'careless', 'not_known', 'mixed_up', 'guessed'};
    if (reason != null && !allowed.contains(reason)) throw ArgumentError('Unknown reason');
    await db.transaction(() async {
      await (db.update(db.attemptItems)..where((t) => t.attemptId.equals(attemptId) & t.position.equals(position)))
          .write(AttemptItemsCompanion(mistakeReason: Value(reason)));
      final key = '$attemptId:$position';
      await (db.delete(db.outbox)..where((t) => t.entity.equals('attempt_item') & t.entityId.equals(key))).go();
      await db.into(db.outbox).insert(OutboxCompanion.insert(
            entity: 'attempt_item',
            entityId: key,
            op: 'reason_set',
            payload: jsonEncode({'attempt_id': attemptId, 'position': position, 'mistake_reason': reason}),
            createdAt: _now().toUtc(),
          ));
    });
  }

  Future<void> discard(String attemptId) async {
    await db.transaction(() async {
      await (db.delete(db.attemptItems)..where((t) => t.attemptId.equals(attemptId))).go();
      await (db.delete(db.attempts)..where((t) => t.id.equals(attemptId))).go();
    });
  }
}
