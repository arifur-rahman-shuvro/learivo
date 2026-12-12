import 'dart:convert';

import 'package:drift/drift.dart';

import '../domain/scheduler.dart';
import 'db/app_database.dart';

FsrsCard cardFromRow(ReviewCard r, DateTime now) => FsrsCard(
      state: r.state,
      due: (r.due ?? now).toUtc(),
      stability: r.stability ?? 0,
      difficulty: r.difficulty ?? 0,
      reps: r.reps,
      lapses: r.lapses,
      lastReview: r.lastReview?.toUtc(),
    );

Map<String, dynamic> cardPayload(String questionId, FsrsCard c) => {
      'question_id': questionId,
      'state': c.state,
      'due': c.due.toUtc().toIso8601String(),
      'stability': c.stability,
      'difficulty': c.difficulty,
      'reps': c.reps,
      'lapses': c.lapses,
      'last_review': c.lastReview?.toUtc().toIso8601String(),
    };

/// Revision cards, bookmarks and the mistakes list. Here the last change wins, like the web:
/// a newer change to the same card replaces an older one that is still waiting.
class ReviewRepository {
  ReviewRepository(this.db, {DateTime Function()? now}) : _now = now ?? DateTime.now;
  final AppDatabase db;
  final DateTime Function() _now;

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

  // ---------- cards ----------

  Future<List<ReviewCard>> due({int limit = 200}) => (db.select(db.reviewCards)
        ..where((t) => t.due.isSmallerOrEqualValue(_now().toUtc()))
        ..orderBy([(t) => OrderingTerm.asc(t.due), (t) => OrderingTerm.asc(t.questionId)])
        ..limit(limit))
      .get();

  Future<int> cardCount() async {
    final c = db.reviewCards.questionId.count();
    return (await (db.selectOnly(db.reviewCards)..addColumns([c])).getSingle()).read(c) ?? 0;
  }

  Future<ReviewCard?> card(String questionId) =>
      (db.select(db.reviewCards)..where((t) => t.questionId.equals(questionId))).getSingleOrNull();

  /// Adds cards that are due now. Questions that already have a card are left alone.
  Future<int> addCards(Iterable<String> questionIds) async {
    var added = 0;
    await db.transaction(() async {
      for (final id in questionIds.toSet()) {
        if (await card(id) != null) continue;
        await db.into(db.reviewCards).insert(ReviewCardsCompanion.insert(
              questionId: id,
              due: Value(_now().toUtc()),
              stability: const Value(0),
              difficulty: const Value(0),
            ));
        await _queue('card', id, 'card_add', {'question_id': id});
        added++;
      }
    });
    return added;
  }

  /// Records how the student rated a card (1 Again, 2 Hard, 3 Good, 4 Easy).
  Future<FsrsCard> rate(String questionId, int rating) async {
    late FsrsCard next;
    await db.transaction(() async {
      final row = await card(questionId);
      if (row == null) throw StateError('No card for this question');
      final now = _now().toUtc();
      next = review(cardFromRow(row, now), rating, now);
      await (db.update(db.reviewCards)..where((t) => t.questionId.equals(questionId))).write(ReviewCardsCompanion(
        state: Value(next.state),
        due: Value(next.due),
        stability: Value(next.stability),
        difficulty: Value(next.difficulty),
        reps: Value(next.reps),
        lapses: Value(next.lapses),
        lastReview: Value(next.lastReview),
      ));
      await _queue('card', questionId, 'card_save', cardPayload(questionId, next));
    });
    return next;
  }

  /// Puts a card back from a backup. A question that already has a card keeps its own. Returns true when added.
  Future<bool> restoreCard(String questionId, FsrsCard c) async {
    var added = false;
    await db.transaction(() async {
      if (await card(questionId) != null) return;
      await db.into(db.reviewCards).insert(ReviewCardsCompanion.insert(
            questionId: questionId,
            state: Value(c.state),
            due: Value(c.due.toUtc()),
            stability: Value(c.stability),
            difficulty: Value(c.difficulty),
            reps: Value(c.reps),
            lapses: Value(c.lapses),
            lastReview: Value(c.lastReview?.toUtc()),
          ));
      await _queue('card', questionId, 'card_save', cardPayload(questionId, c));
      added = true;
    });
    return added;
  }

  Future<void> removeCard(String questionId) async {
    await db.transaction(() async {
      await (db.delete(db.reviewCards)..where((t) => t.questionId.equals(questionId))).go();
      await _queue('card', questionId, 'card_remove', {'question_id': questionId});
    });
  }

  // ---------- bookmarks ----------

  Future<Set<String>> bookmarks() async =>
      {for (final b in await db.select(db.bookmarks).get()) b.questionId};

  Future<void> setBookmark(String questionId, bool on) async {
    await db.transaction(() async {
      if (on) {
        await db.into(db.bookmarks).insertOnConflictUpdate(
            BookmarksCompanion.insert(questionId: questionId, createdAt: Value(_now().toUtc())));
      } else {
        await (db.delete(db.bookmarks)..where((t) => t.questionId.equals(questionId))).go();
      }
      await _queue('bookmark', questionId, 'bookmark_set', {'question_id': questionId, 'on': on});
    });
  }

  Future<List<Question>> bookmarkedQuestions() async {
    final ids = await bookmarks();
    if (ids.isEmpty) return [];
    return (db.select(db.questions)
          ..where((t) => t.id.isIn(ids))
          ..orderBy([(t) => OrderingTerm.asc(t.stem)]))
        .get();
  }

  // ---------- mistakes ----------

  /// Questions whose latest answer in a finished session was given but not fully correct.
  Future<List<Question>> mistakes() async {
    final attempts = await (db.select(db.attempts)
          ..where((t) => t.status.equals('submitted'))
          ..orderBy([(t) => OrderingTerm.desc(t.submittedAt)]))
        .get();
    final latest = <String, bool>{}; // question id -> latest answer was a mistake
    for (final a in attempts) {
      final items = await (db.select(db.attemptItems)..where((t) => t.attemptId.equals(a.id))).get();
      for (final i in items) {
        final qid = i.questionId;
        if (qid == null || i.response == null || latest.containsKey(qid)) continue;
        latest[qid] = i.isCorrect != true;
      }
    }
    final ids = [for (final e in latest.entries) if (e.value) e.key];
    if (ids.isEmpty) return [];
    return (db.select(db.questions)
          ..where((t) => t.id.isIn(ids))
          ..orderBy([(t) => OrderingTerm.asc(t.stem)]))
        .get();
  }
}
