import 'dart:convert';

import 'package:drift/drift.dart';

import '../core/ids.dart';
import '../domain/cards.dart';
import '../domain/scheduler.dart';
import 'db/app_database.dart';

FsrsCard flashcardState(Flashcard r, DateTime now) => FsrsCard(
      state: r.state,
      due: (r.due ?? now).toUtc(),
      stability: r.stability ?? 0,
      difficulty: r.difficulty ?? 0,
      reps: r.reps,
      lapses: r.lapses,
      lastReview: r.lastReview?.toUtc(),
    );

Map<String, dynamic> flashcardSchedule(FsrsCard c) => {
      'state': c.state,
      'due': c.due.toUtc().toIso8601String(),
      'stability': c.stability,
      'difficulty': c.difficulty,
      'reps': c.reps,
      'lapses': c.lapses,
      'last_review': c.lastReview?.toUtc().toIso8601String(),
    };

/// The student's own flashcards and glossary. The last change to a card or term wins, like the web.
/// Text and schedule are queued separately so studying on one device never overwrites an edit from another.
class CardsRepository {
  CardsRepository(this.db, {DateTime Function()? now}) : _now = now ?? DateTime.now;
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

  // ---------- flashcards ----------

  Future<List<Flashcard>> flashcards({String query = '', bool dueOnly = false}) async {
    final now = _now().toUtc();
    final all = await db.select(db.flashcards).get();
    final needle = query.trim().toLowerCase();
    final out = [
      for (final c in all)
        if ((needle.isEmpty || '${c.front}\n${c.back}'.toLowerCase().contains(needle)) &&
            (!dueOnly || (c.due ?? now).toUtc().compareTo(now) <= 0))
          c
    ];
    out.sort((a, b) {
      final d = (a.due ?? now).compareTo(b.due ?? now);
      return d != 0 ? d : a.id.compareTo(b.id);
    });
    return out;
  }

  Future<int> dueCount() async => (await flashcards(dueOnly: true)).length;
  Future<int> flashcardCount() async {
    final c = db.flashcards.id.count();
    return (await (db.selectOnly(db.flashcards)..addColumns([c])).getSingle()).read(c) ?? 0;
  }

  /// Makes a new card (id null) or edits the text of one. Throws [FormatException] with the web's message.
  Future<String> saveFlashcard({String? id, required String front, required String back}) async {
    final c = cleanFlashcard(front, back);
    final cardId = id ?? newId();
    await db.transaction(() async {
      if (id == null) {
        final now = _now().toUtc();
        await db.into(db.flashcards).insert(FlashcardsCompanion.insert(
              id: cardId,
              front: c.front,
              back: c.back,
              due: Value(now),
              stability: const Value(0),
              difficulty: const Value(0),
            ));
      } else {
        await (db.update(db.flashcards)..where((t) => t.id.equals(id)))
            .write(FlashcardsCompanion(front: Value(c.front), back: Value(c.back)));
      }
      await _queue('flashcard', cardId, 'fc_save', {'front': c.front, 'back': c.back});
    });
    return cardId;
  }

  /// 1 Again, 2 Hard, 3 Good, 4 Easy.
  Future<FsrsCard> rateFlashcard(String id, int rating) async {
    late FsrsCard next;
    await db.transaction(() async {
      final row = await (db.select(db.flashcards)..where((t) => t.id.equals(id))).getSingleOrNull();
      if (row == null) throw StateError('No such card');
      final now = _now().toUtc();
      next = review(flashcardState(row, now), rating, now);
      await (db.update(db.flashcards)..where((t) => t.id.equals(id))).write(FlashcardsCompanion(
        state: Value(next.state),
        due: Value(next.due),
        stability: Value(next.stability),
        difficulty: Value(next.difficulty),
        reps: Value(next.reps),
        lapses: Value(next.lapses),
        lastReview: Value(next.lastReview),
      ));
      await _queue('flashcard_card', id, 'fc_rate', flashcardSchedule(next));
    });
    return next;
  }

  Future<void> deleteFlashcard(String id) async {
    await db.transaction(() async {
      await (db.delete(db.flashcards)..where((t) => t.id.equals(id))).go();
      await (db.delete(db.outbox)..where((t) => t.entity.equals('flashcard_card') & t.entityId.equals(id))).go();
      await _queue('flashcard', id, 'fc_delete', {});
    });
  }

  // ---------- glossary ----------

  Future<List<Term>> terms({String query = ''}) async {
    final all = [for (final t in await db.select(db.glossaryTerms).get()) Term(t.id, t.term, t.definition)];
    return sortTerms(searchTerms(all, query));
  }

  /// Adds (id null) or edits a term. Names are unique ignoring case, like the account.
  Future<String> saveTerm({String? id, required String term, required String definition}) async {
    final c = cleanTerm(term, definition);
    final key = c.term.toLowerCase();
    for (final t in await db.select(db.glossaryTerms).get()) {
      if (t.id != id && t.term.trim().toLowerCase() == key) {
        throw const FormatException('You already have a term with that name.');
      }
    }
    final termId = id ?? newId();
    await db.transaction(() async {
      await db.into(db.glossaryTerms).insertOnConflictUpdate(
          GlossaryTermsCompanion.insert(id: termId, term: c.term, definition: c.definition));
      await _queue('term', termId, 'term_save', {'term': c.term, 'definition': c.definition});
    });
    return termId;
  }

  Future<void> deleteTerm(String id) async {
    await db.transaction(() async {
      await (db.delete(db.glossaryTerms)..where((t) => t.id.equals(id))).go();
      await _queue('term', id, 'term_delete', {});
    });
  }
}
