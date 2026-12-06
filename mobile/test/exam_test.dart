import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart' show Size;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/app/app.dart';
import 'package:learivo/data/attempts_repository.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/data/questions_repository.dart';
import 'package:learivo/domain/grading.dart';
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:learivo/sync/sync_controller.dart';
import 'package:learivo/sync/sync_engine.dart';

import 'fake_auth.dart';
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
  late AttemptsRepository attempts;
  var n = 0;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    n = 0;
    attempts = AttemptsRepository(db);
  });
  tearDown(() => db.close());

  test('clock and remainingSeconds', () {
    expect(clock(65), '01:05');
    expect(clock(3725), '1:02:05');
    final start = DateTime.utc(2026, 12, 5, 8);
    expect(remainingSeconds(start, 600, start.add(const Duration(seconds: 100))), 500);
    expect(remainingSeconds(start, 600, start.add(const Duration(hours: 1))), 0);
    expect(remainingSeconds(start, null, start), isNull);
  });

  test('exam setup follows the web limits', () {
    expect(validateExamSetup(const PracticeSetup(exam: true, timeLimitSec: 59)), isNotNull);
    expect(validateExamSetup(const PracticeSetup(exam: true, timeLimitSec: 86401)), isNotNull);
    expect(validateExamSetup(const PracticeSetup(exam: true, marksWrong: 101)), isNotNull);
    expect(validateExamSetup(PracticeSetup(exam: true, title: 'x' * 121)), isNotNull);
    expect(validateExamSetup(const PracticeSetup(exam: true, timeLimitSec: 600, marksWrong: 0.25)), isNull);
  });

  test('an exam keeps its title, limit and marks, hides instant feedback, and takes marks off', () async {
    final qs = QuestionsRepository(db, idFactory: () => 'q${++n}');
    await qs.create(q('One'));
    await qs.create(q('Two'));
    final id = (await attempts.start(const PracticeSetup(
        count: 2, exam: true, title: 'Mock 1', timeLimitSec: 600, marksCorrect: 4, marksWrong: 1, instantFeedback: true)))!;
    final v = (await attempts.get(id))!;
    expect(v.attempt.kind, 'exam');
    expect(v.attempt.title, 'Mock 1');
    expect(v.attempt.timeLimitSec, 600);
    expect(v.attempt.instantFeedback, isFalse);

    await attempts.patchItem(id, 0, response: const Response.choices([0]), confidence: 'sure');
    await attempts.patchItem(id, 1, response: const Response.choices([1]));
    await attempts.submit(id);
    final a = (await attempts.get(id))!.attempt;
    // One right (+4) and one wrong (-1) = 3 of 8.
    expect(a.score, 3);
    expect(a.marksCorrect, 4);
    expect((await attempts.get(id))!.items[0].row.confidence, 'sure');
  });

  test('a mistake reason is saved, replaces an earlier one, can be cleared, and syncs', () async {
    final remote = FakeRemote();
    final engine = SyncEngine(db, remote);
    final qs = QuestionsRepository(db, idFactory: () => 'q${++n}');
    await qs.create(q('One'));
    final id = (await attempts.start(const PracticeSetup(count: 1)))!;
    await attempts.patchItem(id, 0, response: const Response.choices([1]));
    await attempts.submit(id);

    await attempts.setMistakeReason(id, 0, 'careless');
    await attempts.setMistakeReason(id, 0, 'mixed_up');
    expect((await attempts.get(id))!.items.single.row.mistakeReason, 'mixed_up');
    expect(() => attempts.setMistakeReason(id, 0, 'lazy'), throwsArgumentError);

    await engine.sync();
    expect(remote.items[id]![0]!['mistake_reason'], 'mixed_up');

    await attempts.setMistakeReason(id, 0, null);
    await engine.sync();
    expect(remote.items[id]![0]!['mistake_reason'], isNull);
  });

  test('confidence can be cleared locally', () async {
    final qs = QuestionsRepository(db, idFactory: () => 'q${++n}');
    await qs.create(q('One'));
    final id = (await attempts.start(const PracticeSetup(count: 1)))!;
    await attempts.patchItem(id, 0, confidence: 'guess');
    await attempts.patchItem(id, 0, clearConfidence: true);
    expect((await attempts.get(id))!.items.single.row.confidence, isNull);
  });

  testWidgets('an exam whose time ran out is submitted when it is opened', (tester) async {
    final qs = QuestionsRepository(db, idFactory: () => 'q${++n}');
    late String id;
    await tester.runAsync(() async {
      await qs.create(q('Which?'));
      id = (await attempts.start(const PracticeSetup(count: 1, exam: true, timeLimitSec: 60)))!;
      await (db.update(db.attempts)..where((t) => t.id.equals(id)))
          .write(AttemptsCompanion(startedAt: Value(DateTime.now().toUtc().subtract(const Duration(hours: 2)))));
    });
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')),
        databaseProvider.overrideWithValue(db),
        questionsRemoteProvider.overrideWithValue(FakeRemote()..offline = true),
      ],
      child: const LearivoApp(),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Home').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resume your session'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Results'), findsOneWidget);
    expect((await tester.runAsync(() => attempts.get(id)))!.attempt.status, 'submitted');
    expect(find.text('1 skipped'), findsOneWidget);
  });
}
