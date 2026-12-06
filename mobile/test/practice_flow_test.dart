import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/app/app.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/data/questions_repository.dart';
import 'package:learivo/data/structure_repository.dart';
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:learivo/sync/sync_controller.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_auth.dart';
import 'sync/fake_remote.dart';

void main() {
  testWidgets('practice: start, answer, finish and see the result', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = QuestionsRepository(db);
    await tester.runAsync(() async {
      await repo.create(const QuestionDraft(
        qtype: 'single_choice',
        stem: 'Which vessel leaves the heart?',
        explanation: 'The aorta carries blood out.',
        answerSpec: {
          'options': [
            {'text': 'Aorta', 'correct': true},
            {'text': 'Vena cava', 'correct': false},
          ]
        },
      ));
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
    await tester.tap(find.text('Practice').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start practice'));
    await tester.pumpAndSettle();
    expect(find.text('Question 1 of 1'), findsOneWidget);
    expect(find.text('Which vessel leaves the heart?'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('option-0')));
    await tester.pumpAndSettle();
    expect(find.text('Correct'), findsOneWidget);
    expect(find.text('The aorta carries blood out.'), findsOneWidget);

    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finish').last);
    await tester.pumpAndSettle();

    expect(find.text('1 of 1'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('1 correct'), findsOneWidget);
  });

  testWidgets('practice: choosing a subject and a filter shows how many questions are available', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() async {
      final structure = StructureRepository(db);
      final bio = await structure.addNode(null, 'Biology');
      final art = await structure.addNode(null, 'Art');
      final repo = QuestionsRepository(db);
      for (final (stem, node) in [('B1', bio), ('B2', bio), ('A1', art)]) {
        await repo.create(QuestionDraft(
          qtype: 'single_choice',
          stem: stem,
          taxonomyNodeId: node,
          answerSpec: const {
            'options': [
              {'text': 'Yes', 'correct': true},
              {'text': 'No', 'correct': false},
            ]
          },
        ));
      }
    });
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u2')),
        databaseProvider.overrideWithValue(db),
        questionsRemoteProvider.overrideWithValue(FakeRemote()..offline = true),
      ],
      child: const LearivoApp(),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Practice').last);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(find.text('3 questions available'), findsOneWidget);
    expect(find.byKey(const Key('smart-mix')), findsOneWidget);

    await tester.tap(find.byKey(const Key('pick-subject')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Biology').last);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(find.text('2 questions available'), findsOneWidget);

    await tester.tap(find.byKey(const Key('filter-incorrect')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(find.text('0 questions available'), findsOneWidget);

    await tester.tap(find.text('Start practice'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No questions match'), findsOneWidget);
  });
}
