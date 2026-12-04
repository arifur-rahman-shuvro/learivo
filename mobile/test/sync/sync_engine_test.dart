import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/questions_repository.dart';
import 'package:learivo/sync/questions_remote.dart';
import 'package:learivo/sync/sync_engine.dart';

import 'fake_remote.dart';

QuestionDraft draft(String stem, {String? explanation, int difficulty = 3}) => QuestionDraft(
      qtype: 'single_choice',
      stem: stem,
      explanation: explanation,
      difficulty: difficulty,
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
  late QuestionsRepository repo;
  var n = 0;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    remote = FakeRemote();
    engine = SyncEngine(db, remote, now: () => DateTime.utc(2026, 12, 4));
    n = 0;
    repo = QuestionsRepository(db, idFactory: () => 'q${++n}');
  });
  tearDown(() => db.close());

  test('a new question reaches the account once, even if sync runs twice', () async {
    final id = await repo.create(draft('Hello'));
    await engine.sync();
    await engine.sync();
    expect(remote.rows[id]!.stem, 'Hello');
    expect(remote.inserts, 1);
    expect(await db.pendingChangeCount(), 0);
  });

  test('create is not repeated when the account already has the id', () async {
    final id = await repo.create(draft('Hello'));
    remote.put(id, stem: 'Hello');
    await engine.flush();
    expect(remote.inserts, 0);
    expect(await db.pendingChangeCount(), 0);
  });

  test('an edit with no change elsewhere is sent and the new version comes back', () async {
    remote.put('r1', stem: 'Old', version: 1);
    await engine.pull();
    await repo.update('r1', draft('New'));
    final report = await engine.sync();
    expect(report.sent, 1);
    expect(remote.rows['r1']!.stem, 'New');
    expect((await repo.get('r1'))!.version, 2);
    expect(await db.pendingChangeCount(), 0);
  });

  test('edits to different fields on two devices are merged', () async {
    remote.put('r1', stem: 'Old', explanation: 'E', version: 1);
    await engine.pull();
    await repo.update('r1', draft('Mine stem', explanation: 'E'));
    remote.rows['r1'] = RemoteQuestion(
      id: 'r1', qtype: 'single_choice', stem: 'Old', explanation: 'Changed elsewhere',
      answerSpec: remote.rows['r1']!.answerSpec, difficulty: 3, taxonomyNodeId: null, source: '', status: 'active',
      version: 2, contentHash: 'h', createdAt: null, updatedAt: null,
    );
    final report = await engine.sync();
    expect(report.merged, 1);
    expect(report.conflicts, 0);
    expect(remote.rows['r1']!.stem, 'Mine stem');
    expect(remote.rows['r1']!.explanation, 'Changed elsewhere');
  });

  test('the same field edited on both sides is held, nothing is overwritten', () async {
    remote.put('r1', stem: 'Old', version: 1);
    await engine.pull();
    await repo.update('r1', draft('Mine'));
    remote.rows['r1'] = RemoteQuestion(
      id: 'r1', qtype: 'single_choice', stem: 'Theirs', explanation: '',
      answerSpec: remote.rows['r1']!.answerSpec, difficulty: 3, taxonomyNodeId: null, source: '', status: 'active',
      version: 2, contentHash: 'h', createdAt: null, updatedAt: null,
    );
    final report = await engine.sync();
    expect(report.conflicts, 1);
    expect(remote.rows['r1']!.stem, 'Theirs');
    final held = await engine.conflicts();
    expect(held.single.clashes, ['stem']);
    expect(held.single.kind, 'edited');
    expect(await db.pendingChangeCount(), 0);
    // The student's edit stays on the phone and a later pull does not erase it.
    await engine.pull();
    expect((await repo.get('r1'))!.stem, 'Mine');
  });

  test('an edit to a question deleted elsewhere is held as a deletion conflict', () async {
    remote.put('r1', stem: 'Old');
    await engine.pull();
    await repo.update('r1', draft('Mine'));
    remote.rows.remove('r1');
    final report = await engine.sync();
    expect(report.conflicts, 1);
    expect((await engine.conflicts()).single.kind, 'deleted');
    expect((await repo.get('r1'))!.stem, 'Mine');
  });

  test('offline: changes stay queued, then go when the network is back', () async {
    final id = await repo.create(draft('Offline one'));
    remote.offline = true;
    final report = await engine.sync();
    expect(report.transient, isTrue);
    expect(await db.pendingChangeCount(), 1);
    expect(remote.rows, isEmpty);
    remote.offline = false;
    final again = await engine.sync();
    expect(again.transient, isFalse);
    expect(remote.rows[id]!.stem, 'Offline one');
    expect(await db.pendingChangeCount(), 0);
  });

  test('pull adds new account questions and removes ones deleted elsewhere, but keeps waiting ones', () async {
    remote.put('r1');
    remote.put('r2');
    await engine.pull();
    expect(await repo.count(const QuestionFilter()), 2);
    final mine = await repo.create(draft('Not sent yet'));
    remote.rows.remove('r1');
    await engine.pull();
    expect(await repo.get('r1'), isNull);
    expect(await repo.get('r2'), isNotNull);
    expect(await repo.get(mine), isNotNull);
  });

  test('order is kept: create, archive, then delete', () async {
    final id = await repo.create(draft('Soon gone'));
    await repo.setArchived(id, true);
    await engine.flush();
    expect(remote.rows[id]!.status, 'archived');
    await repo.delete(id);
    await engine.flush();
    expect(remote.rows.containsKey(id), isFalse);
  });

  test('several edits while offline collapse into one change', () async {
    remote.put('r1', stem: 'Old');
    await engine.pull();
    await repo.update('r1', draft('First'));
    await repo.update('r1', draft('Second'));
    await repo.update('r1', draft('Third'));
    expect(await db.pendingChangeCount(), 1);
    await engine.sync();
    expect(remote.rows['r1']!.stem, 'Third');
  });

  test('edits to a question that is still unsent fold into its create', () async {
    final id = await repo.create(draft('Draft'));
    await repo.update(id, draft('Final'));
    expect(await db.pendingChangeCount(), 1);
    await engine.sync();
    expect(remote.rows[id]!.stem, 'Final');
  });

  test('a question made and deleted offline never reaches the account', () async {
    final id = await repo.create(draft('Oops'));
    await repo.delete(id);
    expect(await db.pendingChangeCount(), 0);
    await engine.sync();
    expect(remote.inserts, 0);
    expect(remote.rows, isEmpty);
  });

  Future<void> makeStemClash() async {
    remote.put('r1', stem: 'Old', version: 1);
    await engine.pull();
    await repo.update('r1', draft('Mine'));
    remote.rows['r1'] = RemoteQuestion(
      id: 'r1', qtype: 'single_choice', stem: 'Theirs', explanation: '',
      answerSpec: remote.rows['r1']!.answerSpec, difficulty: 3, taxonomyNodeId: null, source: '', status: 'active',
      version: 2, contentHash: 'h', createdAt: null, updatedAt: null,
    );
    await engine.sync();
  }

  test('resolving a clash with "mine" writes the student\'s text to the account', () async {
    await makeStemClash();
    await engine.resolve('r1', choices: {'stem': 'mine'});
    expect(remote.rows['r1']!.stem, 'Mine');
    expect(await engine.conflicts(), isEmpty);
    expect((await repo.get('r1'))!.stem, 'Mine');
  });

  test('resolving a clash with "theirs" keeps the account text and drops the local edit', () async {
    await makeStemClash();
    await engine.resolve('r1', choices: {'stem': 'theirs'});
    expect(remote.rows['r1']!.stem, 'Theirs');
    expect((await repo.get('r1'))!.stem, 'Theirs');
    expect(await engine.conflicts(), isEmpty);
  });

  test('a deletion conflict: keep mine puts the question back, accept removes it here', () async {
    remote.put('r1', stem: 'Old');
    await engine.pull();
    await repo.update('r1', draft('Mine'));
    remote.rows.remove('r1');
    await engine.sync();
    await engine.resolve('r1');
    expect(remote.rows['r1']!.stem, 'Mine');

    remote.put('r2', stem: 'Old2');
    await engine.pull();
    await repo.update('r2', draft('Mine2'));
    remote.rows.remove('r2');
    await engine.sync();
    await engine.resolve('r2', keepMine: false);
    expect(remote.rows.containsKey('r2'), isFalse);
    expect(await repo.get('r2'), isNull);
    expect(await engine.conflicts(), isEmpty);
  });

  test('offline: resolving fails and the conflict stays held', () async {
    await makeStemClash();
    remote.offline = true;
    await expectLater(engine.resolve('r1', choices: {'stem': 'mine'}), throwsA(anything));
    expect(await engine.conflicts(), hasLength(1));
  });
}
