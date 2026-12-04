import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/attempts_repository.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/questions_repository.dart';
import 'package:learivo/domain/grading.dart';
import 'package:learivo/sync/sync_engine.dart';

import 'fake_remote.dart';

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
  late AttemptsRepository attempts;
  var n = 0;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    remote = FakeRemote();
    engine = SyncEngine(db, remote);
    n = 0;
    questions = QuestionsRepository(db, idFactory: () => 'q${++n}');
    attempts = AttemptsRepository(db);
  });
  tearDown(() => db.close());

  Future<String> finishedSession() async {
    await questions.create(q('One'));
    await questions.create(q('Two'));
    final id = (await attempts.start(const PracticeSetup(count: 2)))!;
    await attempts.patchItem(id, 0, response: const Response.choices([0]), seconds: 5);
    await attempts.submit(id);
    return id;
  }

  test('submitting queues one change, written together with the grades', () async {
    final id = await finishedSession();
    final ops = await db.select(db.outbox).get();
    expect(ops.where((o) => o.entity == 'attempt').map((o) => o.op), ['submit']);
    expect(ops.firstWhere((o) => o.entity == 'attempt').entityId, id);
  });

  test('a finished session reaches the account once, after its questions', () async {
    final id = await finishedSession();
    final report = await engine.sync();
    expect(report.failed, 0);
    expect(remote.attempts[id], 'submitted');
    expect(remote.items[id]!.keys.toSet(), {0, 1});
    expect(remote.totals[id]!['correct_count'], 1);
    expect(remote.totals[id]!['unanswered_count'], 1);
    expect(remote.items[id]![0]!['is_correct'], isTrue);
    expect(remote.items[id]![0]!['seconds'], 5);
    expect(remote.rows.length, 2); // both questions were created first
    expect(await db.pendingChangeCount(), 0);
  });

  test('repeating the send does not create a second session', () async {
    final id = await finishedSession();
    await engine.sync();
    // Same change arrives again (for example the confirmation was lost).
    await db.into(db.outbox).insert(
          (await (db.select(db.outbox)..limit(1)).get()).isEmpty
              ? OutboxCompanion.insert(entity: 'attempt', entityId: id, op: 'submit', payload: '{}', createdAt: DateTime.utc(2026))
              : OutboxCompanion.insert(entity: 'attempt', entityId: id, op: 'submit', payload: '{}', createdAt: DateTime.utc(2026)),
        );
    final report = await engine.flush();
    expect(report.failed, 0);
    expect(remote.headInserts, 1);
    expect(remote.attempts.length, 1);
  });

  test('a send that stopped half way is completed without duplicates', () async {
    final id = await finishedSession();
    // The head and the first item already arrived before the connection dropped.
    remote.attempts[id] = 'in_progress';
    remote.items[id] = {
      0: {'position': 0, 'marker': 'early copy'}
    };
    await engine.sync();
    expect(remote.headInserts, 0);
    expect(remote.attempts[id], 'submitted');
    expect(remote.items[id]!.length, 2);
    expect(remote.items[id]![0]!['marker'], 'early copy');
  });

  test('a question deleted in the account is detached, the session still goes through', () async {
    final id = await finishedSession();
    await engine.sync();
    // New session referencing a question the account no longer has.
    final id2 = (await attempts.start(const PracticeSetup(count: 1)))!;
    final qid = (await attempts.get(id2))!.items.single.row.questionId!;
    await attempts.submit(id2);
    remote.rows.remove(qid);
    // Keep the local question so no delete is queued: only the missing-remote case is tested.
    await (db.delete(db.outbox)..where((t) => t.entityId.equals(qid))).go();
    await engine.flush();
    expect(remote.items[id2]![0]!['question_id'], isNull);
    expect(remote.attempts[id2], 'submitted');
    expect(id, isNotEmpty);
  });

  test('offline: the session waits and goes later', () async {
    final id = await finishedSession();
    remote.offline = true;
    expect((await engine.sync()).transient, isTrue);
    expect(remote.attempts.containsKey(id), isFalse);
    remote.offline = false;
    await engine.sync();
    expect(remote.attempts[id], 'submitted');
  });
}
