import 'dart:math';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/attempts_repository.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/exams_repository.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/data/questions_repository.dart';
import 'package:learivo/data/structure_repository.dart';
import 'package:learivo/domain/exam_rules.dart';
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:learivo/features/practice/exam_editor_screen.dart';
import 'package:learivo/sync/questions_remote.dart';
import 'package:learivo/sync/sync_controller.dart';
import 'package:learivo/sync/sync_engine.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_auth.dart';
import 'sync/fake_remote.dart';

QuestionDraft q(String stem, String? node) => QuestionDraft(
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
  late AttemptsRepository attempts;
  late ExamsRepository exams;
  late QuestionsRepository questions;
  late StructureRepository structure;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    remote = FakeRemote();
    engine = SyncEngine(db, remote);
    attempts = AttemptsRepository(db);
    exams = ExamsRepository(db, attempts);
    questions = QuestionsRepository(db);
    structure = StructureRepository(db);
  });
  tearDown(() => db.close());

  test('an exam is validated like the web, saved, sent, changed and removed', () async {
    await expectLater(exams.save(title: ' ', rules: const [ExamRule(null, 5)]), throwsA(isA<FormatException>().having((e) => e.message, 'm', 'Give the exam a title.')));
    await expectLater(exams.save(title: 'X', rules: const []), throwsA(isA<FormatException>()));
    await expectLater(exams.save(title: 'X', timeLimitSec: 30, rules: const [ExamRule(null, 5)]), throwsA(isA<FormatException>()));

    final id = await exams.save(title: ' Midterm ', timeLimitSec: 3600, marksWrong: 0.25, rules: const [ExamRule(null, 5)]);
    expect((await exams.exams()).single.title, 'Midterm');
    await engine.sync();
    expect(remote.examRows[id]!.title, 'Midterm');
    expect(remote.examRows[id]!.marksWrong, 0.25);

    await exams.save(id: id, title: 'Midterm 2', rules: const [ExamRule(null, 6)]);
    await engine.sync();
    expect(remote.examRows[id]!.rules.single['count'], 6);

    await exams.delete(id);
    await engine.sync();
    expect(remote.examRows, isEmpty);
    expect(await exams.exams(), isEmpty);
  });

  test('exams from another device come down; a waiting local change is kept', () async {
    remote.examRows['r1'] = RemoteExam(
        id: 'r1', title: 'Remote', instructions: 'Read', timeLimitSec: 600, marksCorrect: 2, marksWrong: 0.5, randomize: false,
        rules: [{'nodeId': null, 'count': 3}], updatedAt: DateTime.utc(2026, 12, 1));
    await engine.sync();
    final got = (await exams.exams()).single;
    expect([got.title, got.instructions, got.timeLimitSec, got.marksCorrect, got.randomize, got.total], ['Remote', 'Read', 600, 2.0, false, 3]);

    remote.offline = true;
    await exams.save(id: 'r1', title: 'Mine', rules: const [ExamRule(null, 3)]);
    remote.offline = false;
    await engine.pullExams();
    expect((await exams.exams()).single.title, 'Mine');

    await engine.sync();
    remote.examRows.remove('r1');
    await engine.pullExams();
    expect(await exams.exams(), isEmpty, reason: 'deleted elsewhere');
  });

  test('starting draws by the rules, links the session to the exam, and the link syncs', () async {
    final anatomy = await structure.addNode(null, 'Anatomy');
    final heart = await structure.addNode(anatomy, 'Heart');
    final physio = await structure.addNode(null, 'Physiology');
    for (var i = 0; i < 4; i++) {
      await questions.create(q('H$i', heart));
    }
    for (var i = 0; i < 3; i++) {
      await questions.create(q('P$i', physio));
    }
    await questions.create(q('Loose', null));

    final id = await exams.save(
        title: 'Mixed', timeLimitSec: 600, marksCorrect: 2, randomize: false, rules: [ExamRule(anatomy, 3), ExamRule(physio, 9)]);
    final checks = await exams.check([ExamRule(anatomy, 3), ExamRule(physio, 9)]);
    expect([checks[0].available, checks[1].short], [4, true]);

    final sid = await exams.start(id, rng: Random(1));
    final view = (await attempts.get(sid!))!;
    expect(view.attempt.kind, 'exam');
    expect(view.attempt.examId, id);
    expect(view.attempt.title, 'Mixed');
    expect(view.attempt.timeLimitSec, 600);
    expect(view.attempt.marksCorrect, 2);
    expect(view.items.length, 6, reason: '3 from Anatomy and the 3 Physiology questions that exist');
    expect(view.items.take(3).every((i) => i.stem.startsWith('H')), isTrue, reason: 'not shuffled, so rule order is kept');

    await attempts.submit(sid);
    await engine.sync();
    expect(remote.heads[sid]!['exam_id'], id);
  });

  test('a printable paper carries the exam details, its sections and an answer key', () async {
    final a = await structure.addNode(null, 'Anatomy');
    for (var i = 0; i < 3; i++) {
      await questions.create(q('Q$i', a));
    }
    final id = await exams.save(title: 'Final <1>', instructions: 'Be quick.', timeLimitSec: 1800, marksWrong: 0.5, randomize: false, rules: [ExamRule(a, 5)]);
    final exam = (await exams.get(id))!;
    final html = (await exams.paperFor(exam, key: true, explanations: false, rng: Random(1)))!;
    expect(html, contains('<h1>Final &lt;1&gt;</h1>'));
    expect(html, contains('Time: <b>30 minutes</b>'));
    expect(html, contains('Be quick.'));
    expect(html, contains('Answer key'));
    expect(html, contains('0.5 deducted for each wrong answer'));
    expect(RegExp('class="q live"').allMatches(html), hasLength(3), reason: 'only the 3 questions that exist');

    final empty = await exams.save(title: 'Empty', rules: const [ExamRule('nope', 2)]);
    expect(await exams.paperFor((await exams.get(empty))!, key: false, explanations: false), isNull);
  });

  test('a session of an exam deleted on this phone still syncs, without the link', () async {
    await questions.create(q('One', null));
    final id = await exams.save(title: 'Gone soon', rules: const [ExamRule(null, 1)]);
    final sid = (await exams.start(id))!;
    await attempts.submit(sid);
    await exams.delete(id);
    final r = await engine.sync();
    expect(r.failed, 0);
    expect(remote.heads[sid]!['exam_id'], isNull);
  });

  test('nothing to draw means no session', () async {
    final id = await exams.save(title: 'Empty bank', rules: const [ExamRule(null, 5)]);
    expect(await exams.start(id), isNull);
  });

  testWidgets('the editor adds a rule, warns when short, and saves', (tester) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await questions.create(q('Only', null));
    });
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')),
        databaseProvider.overrideWithValue(db),
        questionsRemoteProvider.overrideWithValue(FakeRemote()..offline = true),
      ],
      child: const MaterialApp(home: ExamEditorScreen()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save exam'));
    await tester.pumpAndSettle();
    expect(find.text('Give the exam a title.', skipOffstage: false), findsOneWidget);

    await tester.enterText(find.byType(EditableText).first, 'Quick quiz');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add rule'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Only 1 question available', skipOffstage: false), findsOneWidget);
    expect(find.textContaining('10 questions requested, 1 can be drawn', skipOffstage: false), findsOneWidget);

    await tester.pumpAndSettle();
    await tester.tap(find.text('Save exam'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    final saved = await tester.runAsync(() => exams.exams());
    expect(saved!.single.title, 'Quick quiz');
    expect(saved.single.total, 10);
  });
}
