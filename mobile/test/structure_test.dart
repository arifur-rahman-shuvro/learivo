import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/questions_repository.dart';
import 'package:learivo/data/structure_repository.dart';
import 'package:learivo/sync/sync_engine.dart';

import 'sync/fake_remote.dart';

QuestionDraft q(String stem, {String? node}) => QuestionDraft(
      qtype: 'single_choice',
      stem: stem,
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
  late FakeRemote remote;
  late SyncEngine engine;
  late StructureRepository st;
  late QuestionsRepository questions;
  var n = 0;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    remote = FakeRemote();
    engine = SyncEngine(db, remote);
    n = 0;
    st = StructureRepository(db, idFactory: () => 's${++n}');
    questions = QuestionsRepository(db, idFactory: () => 'q${++n}');
  });
  tearDown(() => db.close());

  test('subjects: four levels, unique among siblings, validated', () async {
    final a = await st.addNode(null, 'Anatomy');
    final b = await st.addNode(a, 'Thorax');
    final c = await st.addNode(b, 'Heart');
    final d = await st.addNode(c, 'Valves');
    expect((await st.nodes()).map((x) => x.kind), containsAll(['subject', 'chapter', 'topic', 'subtopic']));
    expect(() => st.addNode(d, 'Too deep'), throwsArgumentError);
    expect(() => st.addNode(null, 'anatomy'), throwsArgumentError);
    expect(() => st.addNode(null, '   '), throwsArgumentError);
    expect(() => st.addNode(null, 'x' * 121), throwsArgumentError);
    expect(await st.addNode(b, 'Lungs'), isNotEmpty); // same name allowed under another parent
    expect(await st.subtreeIds(b), hasLength(4));
  });

  test('deleting a subject removes its children and leaves questions unclassified', () async {
    final a = await st.addNode(null, 'Anatomy');
    final b = await st.addNode(a, 'Thorax');
    final id = await questions.create(q('One', node: b));
    await st.deleteNode(a);
    expect(await st.nodes(), isEmpty);
    expect((await questions.get(id))!.taxonomyNodeId, isNull);
  });

  test('tags: unique, linked to questions, counted, removed with the tag', () async {
    final id = await questions.create(q('One'));
    final t = await st.addTag('High yield');
    expect(() => st.addTag('high YIELD'), throwsArgumentError);
    expect(() => st.addTag('t' * 41), throwsArgumentError);
    await st.setQuestionTag(id, t, true);
    expect(await st.tagIdsFor(id), {t});
    expect((await st.tags()).single.count, 1);
    await st.deleteTag(t);
    expect(await st.tagIdsFor(id), isEmpty);
  });

  test('collections: unique, membership, filter', () async {
    final a = await questions.create(q('One'));
    await questions.create(q('Two'));
    final c = await st.addCollection('Exam week');
    expect(() => st.addCollection('exam WEEK'), throwsArgumentError);
    await st.setQuestionCollection(a, c, true);
    final inColl = await questions.list(QuestionFilter(collectionId: c));
    expect(inColl.map((x) => x.id), [a]);
    await st.setQuestionCollection(a, c, false);
    expect(await questions.list(QuestionFilter(collectionId: c)), isEmpty);
  });

  test('filters: subject with children, unclassified, tag', () async {
    final a = await st.addNode(null, 'Anatomy');
    final b = await st.addNode(a, 'Thorax');
    final x = await questions.create(q('In chapter', node: b));
    final y = await questions.create(q('Loose'));
    final t = await st.addTag('Hard');
    await st.setQuestionTag(y, t, true);
    expect((await questions.list(QuestionFilter(nodeIds: await st.subtreeIds(a)))).map((e) => e.id), [x]);
    expect((await questions.list(const QuestionFilter(unclassified: true))).map((e) => e.id), [y]);
    expect((await questions.list(QuestionFilter(tagId: t))).map((e) => e.id), [y]);
  });

  test('everything syncs: parents before children, links after the question exists', () async {
    final a = await st.addNode(null, 'Anatomy');
    final b = await st.addNode(a, 'Thorax');
    await st.renameNode(a, 'Anatomy 2'); // newer change on the parent must still go before the child
    final id = await questions.create(q('One'));
    await st.setQuestionNode(id, b);
    final t = await st.addTag('Hard');
    await st.setQuestionTag(id, t, true);
    final c = await st.addCollection('Week 1');
    await st.setQuestionCollection(id, c, true);

    final report = await engine.flush();
    expect(report.failed, 0);
    expect(remote.nodes[a]!['name'], 'Anatomy 2');
    expect(remote.nodes[b]!['parent_id'], a);
    expect(remote.nodeOf[id], b);
    expect(remote.tagNames[t], 'Hard');
    expect(remote.tagLinks, {'$id:$t'});
    expect(remote.collLinks, {'$c:$id'});
    expect(await db.pendingChangeCount(), 0);
  });

  test('a tag removed from a question offline is removed in the account', () async {
    final id = await questions.create(q('One'));
    final t = await st.addTag('Hard');
    await st.setQuestionTag(id, t, true);
    await engine.sync();
    expect(remote.tagLinks, hasLength(1));
    await st.setQuestionTag(id, t, false);
    await engine.sync();
    expect(remote.tagLinks, isEmpty);
  });

  test('structure from another device arrives, and items deleted there disappear here', () async {
    remote.nodes['n1'] = {'id': 'n1', 'parent_id': null, 'kind': 'subject', 'name': 'Physiology', 'position': 0};
    remote.tagNames['t1'] = 'Web tag';
    remote.collNames['c1'] = (name: 'Web set', position: 0);
    await engine.sync();
    expect((await st.nodes()).single.name, 'Physiology');
    expect((await st.tags()).single.tag.name, 'Web tag');
    expect((await st.collections()).single.collection.name, 'Web set');

    remote.tagNames.clear();
    remote.nodes.clear();
    await engine.sync();
    expect(await st.tags(), isEmpty);
    expect(await st.nodes(), isEmpty);
  });

  test('a subject chosen here is not overwritten by a pull before it is sent', () async {
    final a = await st.addNode(null, 'Anatomy');
    final id = await questions.create(q('One'));
    await engine.sync();
    remote.offline = true;
    await st.setQuestionNode(id, a);
    remote.offline = false;
    await engine.pullStructure();
    await engine.pull();
    await engine.pullStructure();
    expect((await questions.get(id))!.taxonomyNodeId, a);
    await engine.sync();
    expect(remote.nodeOf[id], a);
  });

  test('a tag with the same name made on two devices is reported as failed, not lost', () async {
    remote.tagNames['other'] = 'Hard';
    final t = await st.addTag('Hard');
    final report = await engine.flush();
    expect(report.failed, 1);
    expect((await st.tags()).any((x) => x.tag.id == t), isTrue);
  });
}
