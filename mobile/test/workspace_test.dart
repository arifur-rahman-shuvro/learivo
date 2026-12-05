import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/attempts_repository.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/questions_repository.dart';
import 'package:learivo/data/workspace_repository.dart';
import 'package:learivo/sync/questions_remote.dart';
import 'package:learivo/sync/sync_engine.dart';

import 'sync/fake_remote.dart';

void main() {
  late AppDatabase db;
  late FakeRemote remote;
  late SyncEngine engine;
  late WorkspaceRepository ws;
  late DateTime clock;
  var n = 0;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    remote = FakeRemote();
    engine = SyncEngine(db, remote);
    n = 0;
    clock = DateTime(2026, 12, 5, 12);
    ws = WorkspaceRepository(db, now: () => clock, idFactory: () => 'n${++n}');
  });
  tearDown(() => db.close());

  test('validation follows the web rules', () {
    expect(WorkspaceRepository.validateNote('', '   '), isNotNull);
    expect(WorkspaceRepository.validateNote('', 'x' * 10001), isNotNull);
    expect(WorkspaceRepository.validateNote('t' * 121, 'ok'), isNotNull);
    expect(WorkspaceRepository.validateNote('Title', 'ok'), isNull);
  });

  test('a free note syncs, edits, and deletes', () async {
    final id = await ws.saveNote(title: 'Plan', body: 'Revise anatomy');
    await engine.sync();
    expect(remote.notes[id]!.body, 'Revise anatomy');

    await ws.saveNote(id: id, title: 'Plan', body: 'Revise anatomy and physiology');
    await engine.sync();
    expect(remote.notes[id]!.body, 'Revise anatomy and physiology');

    await ws.deleteNote(id);
    await engine.sync();
    expect(remote.notes, isEmpty);
    expect(await ws.notes(), isEmpty);
  });

  test('a question has one note: writing again replaces it', () async {
    final questions = QuestionsRepository(db, idFactory: () => 'q1');
    final qid = await questions.create(const QuestionDraft(qtype: 'short_answer', stem: 'Why?', answerSpec: {'accepted': ['x']}));
    final a = await ws.saveNote(questionId: qid, title: '', body: 'first');
    final b = await ws.saveNote(questionId: qid, title: '', body: 'second');
    expect(b, a);
    expect((await ws.notes()).single.body, 'second');
    await engine.sync();
    expect(remote.notes.values.single.body, 'second');
  });

  test('a pending local note is not overwritten by a pull, a removed remote note is dropped', () async {
    final id = await ws.saveNote(title: '', body: 'local draft');
    remote.notes[id] = RemoteNote(id: id, questionId: null, title: '', body: 'older remote', updatedAt: null);
    remote.offline = true;
    try {
      await engine.sync();
    } catch (_) {}
    remote.offline = false;
    await engine.pullWorkspace();
    expect((await ws.notes()).single.body, 'local draft');

    await engine.sync();
    remote.notes.clear();
    await engine.pullWorkspace();
    expect(await ws.notes(), isEmpty);
  });

  test('notes written on another device arrive', () async {
    remote.notes['x1'] = RemoteNote(id: 'x1', questionId: null, title: 'Hi', body: 'From the web', updatedAt: null);
    await engine.sync();
    expect((await ws.notes()).single.body, 'From the web');
  });

  test('daily goal: range, sync and pull', () async {
    expect(await ws.dailyGoal(), 20);
    expect(() => ws.setDailyGoal(0), throwsArgumentError);
    expect(() => ws.setDailyGoal(501), throwsArgumentError);
    await ws.setDailyGoal(35);
    await engine.sync();
    expect(remote.dailyGoal, 35);

    remote.dailyGoal = 50;
    await engine.sync();
    expect(await ws.dailyGoal(), 50);
  });

  test('answered today and streak come from finished sessions in local days', () async {
    Future<void> session(String id, DateTime at, int count, int unanswered) async {
      await db.into(db.attempts).insert(AttemptsCompanion.insert(
            id: id,
            status: 'submitted',
            kind: 'practice',
            questionCount: count,
            startedAt: Value(at),
            unansweredCount: Value(unanswered),
            submittedAt: Value(at),
          ));
    }

    await session('a1', DateTime(2026, 12, 5, 9), 10, 2);
    await session('a2', DateTime(2026, 12, 5, 10), 5, 0);
    await session('a3', DateTime(2026, 12, 4, 20), 4, 0);
    await session('a4', DateTime(2026, 12, 2, 20), 4, 0);
    expect(await ws.answeredToday(), 13);
    expect(await ws.currentStreak(), 2);
  });
}
