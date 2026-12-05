import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/attempts_repository.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/questions_repository.dart';
import 'package:learivo/data/review_repository.dart';
import 'package:learivo/domain/grading.dart';
import 'package:learivo/sync/sync_engine.dart';

import 'sync/fake_remote.dart';

QuestionDraft q(String stem) => QuestionDraft(
      qtype: 'single_choice',
      stem: stem,
      answerSpec: {
        'options': [
          {'text': 'A', 'correct': true},
          {'text': 'B', 'correct': false},
        ],
      },
    );

void main() {
  late AppDatabase db;
  late FakeRemote remote;
  late SyncEngine engine;
  late QuestionsRepository questions;
  late ReviewRepository review;
  late DateTime clock;
  var n = 0;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    remote = FakeRemote();
    engine = SyncEngine(db, remote);
    n = 0;
    clock = DateTime.utc(2026, 12, 5, 8);
    questions = QuestionsRepository(db, idFactory: () => 'q${++n}');
    review = ReviewRepository(db, now: () => clock);
  });
  tearDown(() => db.close());

  test('a new card is due now; rating it moves it out by the web scheduler\'s interval', () async {
    final id = await questions.create(q('One'));
    expect(await review.addCards([id]), 1);
    expect(await review.addCards([id]), 0); // already has a card
    expect((await review.due()).single.questionId, id);

    await review.rate(id, 3);
    expect(await review.due(), isEmpty);
    final row = (await review.card(id))!;
    expect(row.state, 'review');
    expect(row.reps, 1);
    // First Good on a new card: FSRS-4.5 default stability 3.7145 -> 4 days.
    expect(row.due!.difference(clock).inDays, 4);

    clock = clock.add(const Duration(days: 5));
    expect(await review.due(), hasLength(1));
  });

  test('Again brings the card back in 10 minutes and counts a lapse once it is a review card', () async {
    final id = await questions.create(q('One'));
    await review.addCards([id]);
    await review.rate(id, 3);
    clock = clock.add(const Duration(days: 5));
    await review.rate(id, 1);
    final row = (await review.card(id))!;
    expect(row.lapses, 1);
    expect(row.due!.difference(clock).inMinutes, 10);
  });

  test('repeated ratings while offline collapse into the latest one', () async {
    final id = await questions.create(q('One'));
    await review.addCards([id]);
    await review.rate(id, 3);
    clock = clock.add(const Duration(days: 5));
    await review.rate(id, 4);
    final ops = (await db.select(db.outbox).get()).where((o) => o.entity == 'card').toList();
    expect(ops, hasLength(1));
    expect(ops.single.op, 'card_save');
  });

  test('cards and bookmarks reach the account after their question, and come back on pull', () async {
    final id = await questions.create(q('One'));
    await review.addCards([id]);
    await review.rate(id, 3);
    await review.setBookmark(id, true);
    final report = await engine.sync();
    expect(report.failed, 0);
    expect(remote.rows.containsKey(id), isTrue);
    expect(remote.cards[id]!.card.reps, 1);
    expect(remote.marks, {id});
    expect(await db.pendingChangeCount(), 0);

    // Unbookmark and remove the card elsewhere, then pull.
    remote.marks.clear();
    remote.cards.clear();
    await engine.sync();
    expect(await review.bookmarks(), isEmpty);
    expect(await review.cardCount(), 0);
  });

  test('a bookmark set and cleared offline ends as the last change', () async {
    final id = await questions.create(q('One'));
    await engine.sync();
    await review.setBookmark(id, true);
    await review.setBookmark(id, false);
    expect((await db.select(db.outbox).get()).where((o) => o.entity == 'bookmark'), hasLength(1));
    await engine.sync();
    expect(remote.marks, isEmpty);
  });

  test('a card for a question deleted in the account is dropped without an error', () async {
    final id = await questions.create(q('One'));
    await engine.sync();
    await review.addCards([id]);
    remote.rows.remove(id);
    remote.cardWrites = 0;
    final report = await engine.flush();
    expect(report.failed, 0);
    expect(await db.pendingChangeCount(), 0);
  });

  test('deleting a question also removes its card and bookmark', () async {
    final id = await questions.create(q('One'));
    await engine.sync();
    await review.addCards([id]);
    await review.setBookmark(id, true);
    await questions.delete(id);
    expect(await review.cardCount(), 0);
    expect(await review.bookmarks(), isEmpty);
    expect((await db.select(db.outbox).get()).map((o) => o.entity).toSet(), {'question'});
  });

  test('mistakes lists questions whose latest answer was not fully correct', () async {
    final a = await questions.create(q('Easy one'));
    final b = await questions.create(q('Hard one'));
    final attempts = AttemptsRepository(db);
    final sid = (await attempts.start(const PracticeSetup(count: 2)))!;
    final items = (await attempts.get(sid))!.items;
    for (final it in items) {
      final wrong = it.stem == 'Hard one';
      await attempts.patchItem(sid, it.row.position, response: Response.choices([wrong ? 1 : 0]));
    }
    await attempts.submit(sid);
    final list = await review.mistakes();
    expect(list.map((x) => x.stem), ['Hard one']);
    expect(a, isNot(b));
  });
}
