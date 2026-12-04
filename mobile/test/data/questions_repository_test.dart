import 'dart:convert';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/questions_repository.dart';

QuestionDraft draft(String stem, {int difficulty = 3, String? explanation, String? node}) => QuestionDraft(
      qtype: 'single_choice',
      stem: stem,
      explanation: explanation,
      difficulty: difficulty,
      taxonomyNodeId: node,
      answerSpec: {
        'options': [
          {'text': 'A', 'correct': true},
          {'text': 'B', 'correct': false},
        ],
      },
    );

void main() {
  late AppDatabase db;
  late QuestionsRepository repo;
  var clock = DateTime.utc(2026, 12, 4, 8);
  var n = 0;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    clock = DateTime.utc(2026, 12, 4, 8);
    n = 0;
    repo = QuestionsRepository(db, now: () => clock = clock.add(const Duration(minutes: 1)), idFactory: () => 'q${++n}');
  });
  tearDown(() => db.close());

  test('create saves the row and queues one change together', () async {
    final id = await repo.create(draft('What is the aorta?'));
    expect(id, 'q1');
    final q = await repo.get(id);
    expect(q!.stem, 'What is the aorta?');
    expect(q.version, 1);
    final out = await db.select(db.outbox).get();
    expect(out, hasLength(1));
    expect(out.single.op, 'create');
    expect(out.single.entityId, 'q1');
    expect((jsonDecode(out.single.payload) as Map)['stem'], 'What is the aorta?');
  });

  test('list is newest first and pages without gaps', () async {
    for (var i = 1; i <= 5; i++) {
      await repo.create(draft('Question $i'));
    }
    final first = await repo.list(const QuestionFilter(), limit: 2);
    final second = await repo.list(const QuestionFilter(), limit: 2, offset: 2);
    expect(first.map((q) => q.stem), ['Question 5', 'Question 4']);
    expect(second.map((q) => q.stem), ['Question 3', 'Question 2']);
    expect(await repo.count(const QuestionFilter()), 5);
  });

  test('search finds text in stem or explanation, including Bangla', () async {
    await repo.create(draft('Which vessel leaves the heart?', explanation: 'The Aorta carries blood'));
    await repo.create(draft('বাংলাদেশের রাজধানী কোনটি?'));
    await repo.create(draft('Unrelated'));
    expect(await repo.count(const QuestionFilter(query: 'aorta')), 1);
    expect(await repo.count(const QuestionFilter(query: 'রাজধানী')), 1);
    expect(await repo.count(const QuestionFilter(query: 'zzz')), 0);
  });

  test('search treats % and _ as plain characters', () async {
    await repo.create(draft('Dose is 50% of total'));
    await repo.create(draft('Plain text'));
    expect(await repo.count(const QuestionFilter(query: '50%')), 1);
    expect(await repo.count(const QuestionFilter(query: '%')), 1);
    expect(await repo.count(const QuestionFilter(query: '_')), 0);
  });

  test('filters by difficulty and subject', () async {
    await repo.create(draft('Easy', difficulty: 1, node: 'anatomy'));
    await repo.create(draft('Hard', difficulty: 5, node: 'anatomy'));
    await repo.create(draft('Other', difficulty: 5, node: 'physio'));
    expect(await repo.count(const QuestionFilter(difficulty: 5)), 2);
    expect(await repo.count(const QuestionFilter(taxonomyNodeId: 'anatomy')), 2);
    expect(await repo.count(const QuestionFilter(difficulty: 5, taxonomyNodeId: 'anatomy')), 1);
  });

  Future<void> syncedRow(String id, String stem) => db.into(db.questions).insert(QuestionsCompanion.insert(
        id: id,
        qtype: 'single_choice',
        stem: stem,
        answerSpec: '{"options":[{"text":"A","correct":true},{"text":"B","correct":false}]}',
      ));

  test('update of a synced question keeps the server version and queues base plus changes', () async {
    await syncedRow('s1', 'Old stem');
    await repo.update('s1', draft('New stem', difficulty: 4));
    final q = await repo.get('s1');
    expect(q!.stem, 'New stem');
    expect(q.difficulty, 4);
    expect(q.version, 1);
    final out = await db.select(db.outbox).get();
    expect(out.map((o) => o.op), ['update']);
    final p = jsonDecode(out.single.payload) as Map<String, dynamic>;
    expect(p['baseVersion'], 1);
    expect((p['base'] as Map)['stem'], 'Old stem');
    expect((p['fields'] as Map)['stem'], 'New stem');
  });

  test('a second edit keeps the first edit base so a later merge compares against the right version', () async {
    await syncedRow('s1', 'Old stem');
    await repo.update('s1', draft('First'));
    await repo.update('s1', draft('Second'));
    final out = await db.select(db.outbox).get();
    expect(out, hasLength(1));
    final p = jsonDecode(out.single.payload) as Map<String, dynamic>;
    expect((p['base'] as Map)['stem'], 'Old stem');
    expect((p['fields'] as Map)['stem'], 'Second');
  });

  test('an edit to a question not yet sent changes the queued create', () async {
    final id = await repo.create(draft('Old stem'));
    await repo.update(id, draft('New stem'));
    final out = await db.select(db.outbox).get();
    expect(out.map((o) => o.op), ['create']);
    expect((jsonDecode(out.single.payload) as Map)['stem'], 'New stem');
  });

  test('archive hides a question from the active list; delete removes it and queues', () async {
    await syncedRow('s1', 'To archive');
    await repo.setArchived('s1', true);
    expect(await repo.count(const QuestionFilter()), 0);
    expect(await repo.count(const QuestionFilter(status: 'archived')), 1);
    await repo.setArchived('s1', false);
    expect(await repo.count(const QuestionFilter()), 1);
    await repo.delete('s1');
    expect(await repo.get('s1'), isNull);
    final ops = (await db.select(db.outbox).get()).map((o) => o.op).toList();
    expect(ops, ['status', 'status', 'delete'].where((o) => o == 'delete').toList());
  });

  test('a failed write leaves nothing half saved', () async {
    await expectLater(repo.update('missing', draft('x')), throwsStateError);
    expect(await db.pendingChangeCount(), 0);
  });
}
