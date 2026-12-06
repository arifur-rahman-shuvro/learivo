import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/attempts_repository.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/practice_picker.dart';
import 'package:learivo/data/questions_repository.dart';
import 'package:learivo/data/review_repository.dart';
import 'package:learivo/data/structure_repository.dart';
import 'package:learivo/data/workspace_repository.dart';
import 'package:learivo/domain/grading.dart';

void main() {
  late AppDatabase db;
  late QuestionsRepository questions;
  late AttemptsRepository attempts;
  late StructureRepository structure;
  late PracticePicker picker;
  final now = DateTime.utc(2026, 12, 6, 12);
  var n = 0;
  var tick = 0;

  QuestionDraft draft(String stem, {String? node}) => QuestionDraft(
        qtype: 'single_choice',
        stem: stem,
        taxonomyNodeId: node,
        answerSpec: {
          'options': [
            {'text': 'Right', 'correct': true},
            {'text': 'Wrong', 'correct': false},
          ],
        },
      );

  /// Runs a one-question session answering [right] (or leaving it blank when null).
  Future<void> answer(String questionId, bool? right) async {
    final qs = await (db.select(db.questions)..where((t) => t.id.equals(questionId))).getSingle();
    final id = (await attempts.start(const PracticeSetup(count: 1), picked: [qs]))!;
    if (right != null) {
      await attempts.patchItem(id, 0, response: Response.choices([right ? 0 : 1]));
    }
    await attempts.submit(id);
  }

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    n = 0;
    questions = QuestionsRepository(db, idFactory: () => 'q${++n}');
    tick = 0;
    // Sessions are stored to the second, so each one gets its own second.
    attempts = AttemptsRepository(db, now: () => now.add(Duration(seconds: ++tick)));
    structure = StructureRepository(db);
    picker = PracticePicker(db, now: () => now);
  });
  tearDown(() => db.close());

  test('subject choice includes its chapters; tag and collection narrow further', () async {
    final math = await structure.addNode(null, 'Maths');
    final algebra = await structure.addNode(math, 'Algebra');
    final art = await structure.addNode(null, 'Art');
    final a = await questions.create(draft('A', node: math));
    final b = await questions.create(draft('B', node: algebra));
    await questions.create(draft('C', node: art));
    final tag = await structure.addTag('hard');
    await structure.setQuestionTag(b, tag, true);
    final col = await structure.addCollection('Week 1');
    await structure.setQuestionCollection(a, col, true);

    expect((await picker.pool(nodeId: math)).map((e) => e.id).toSet(), {a, b});
    expect((await picker.pool(nodeId: math, tagId: tag)).map((e) => e.id), [b]);
    expect((await picker.pool(collectionId: col)).map((e) => e.id), [a]);
    expect(await picker.countAvailable(nodeId: art), 1);
  });

  test('filters use the latest finished answer, skips and bookmarks', () async {
    final x = await questions.create(draft('X'));
    final y = await questions.create(draft('Y'));
    final z = await questions.create(draft('Z'));
    await questions.create(draft('Fresh'));
    await answer(x, false);
    await answer(x, true); // latest is right
    await answer(y, false);
    await answer(z, null); // skipped
    await ReviewRepository(db).setBookmark(z, true);

    Future<Set<String>> ids(String f) async => (await picker.eligible(filter: f)).map((e) => e.id).toSet();
    expect(await ids('all'), hasLength(4));
    // A skipped question was never answered, so it counts as not tried as well as skipped.
    expect(await ids('unattempted'), hasLength(2));
    expect(await ids('incorrect'), {y});
    expect(await ids('skipped'), {z});
    expect(await ids('bookmarked'), {z});
    final past = await picker.past();
    expect(past[x]!.times, 2);
    expect(past[x]!.lastCorrect, isTrue);
    expect(past.containsKey(z), isFalse);
  });

  test('with an exam coming, an open draw leans towards its subjects; a chosen subject does not', () async {
    final bio = await structure.addNode(null, 'Biology');
    final art = await structure.addNode(null, 'Art');
    final bioIds = [for (var i = 0; i < 10; i++) await questions.create(draft('B$i', node: bio))];
    for (var i = 0; i < 40; i++) {
      await questions.create(draft('A$i', node: art));
    }
    await WorkspaceRepository(db, now: () => now).setExamTarget(title: 'Finals', date: '2026-12-20', subjectIds: [bio]);

    final drawn = await picker.pick(count: 10, rng: Random(3));
    expect(drawn, hasLength(10));
    expect(drawn.where((q) => bioIds.contains(q.id)).length, 5);

    final onlyArt = await picker.pick(nodeId: art, count: 10, rng: Random(3));
    expect(onlyArt.every((q) => !bioIds.contains(q.id)), isTrue);

    // No date, no leaning.
    await WorkspaceRepository(db, now: () => now).setExamTarget(title: '', date: null, subjectIds: [bio]);
    expect(await picker.examFocus(), isNull);
  });

  test('smart mix puts due reviews first and falls back to the whole bank', () async {
    final ids = [for (var i = 0; i < 30; i++) await questions.create(draft('Q$i'))];
    await ReviewRepository(db).addCards([ids[0], ids[1]]);
    await (db.update(db.reviewCards)).write(ReviewCardsCompanion(due: Value(now.subtract(const Duration(days: 1)))));
    await answer(ids[5], true);

    final preview = await picker.smartPreview();
    expect(preview.due, 2);
    expect(preview.focus, isFalse);
    final mix = await picker.smartPick(rng: Random(1));
    expect(mix, hasLength(PracticePicker.smartSize));
    expect(mix.map((q) => q.id).toSet(), hasLength(PracticePicker.smartSize));
    expect(mix.map((q) => q.id), containsAll([ids[0], ids[1]]));
  });

  test('start honours subject and filter and returns null when nothing matches', () async {
    final a = await structure.addNode(null, 'A');
    final qa = await questions.create(draft('In A', node: a));
    await questions.create(draft('Elsewhere'));
    final id = await attempts.start(PracticeSetup(count: 5, nodeId: a));
    expect((await attempts.get(id!))!.items.map((i) => i.row.questionId), [qa]);
    expect(await attempts.start(const PracticeSetup(filter: 'incorrect')), isNull);
  });

  test('a Progress label finds its chapter, and a renamed one finds nothing', () async {
    final math = await structure.addNode(null, 'Maths');
    final algebra = await structure.addNode(math, 'Algebra');
    expect(await picker.nodeForLabel('Maths › Algebra'), algebra);
    expect(await picker.nodeForLabel('Maths'), math);
    expect(await picker.nodeForLabel('Maths › Geometry'), isNull);
  });
}
