import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/app/app.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/data/questions_repository.dart';
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:material_ui/material_ui.dart';

import 'package:learivo/sync/sync_controller.dart';

import 'fake_auth.dart';
import 'sync/fake_remote.dart';

void main() {
  late AppDatabase db;
  late FakeRemote remote;
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    remote = FakeRemote()..offline = true;
  });
  tearDown(() => db.close());

  Future<void> openStudy(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')),
        databaseProvider.overrideWithValue(db),
        questionsRemoteProvider.overrideWithValue(remote),
      ],
      child: const LearivoApp(),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Study').last);
    await tester.pumpAndSettle();
  }

  testWidgets('empty bank, add a question, find it by search', (tester) async {
    await openStudy(tester);
    expect(find.textContaining('No questions yet'), findsOneWidget);

    await tester.tap(find.text('Add question'));
    await tester.pumpAndSettle();

    // Saving an empty form shows the web's own messages.
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Write the question.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Question'), 'Which vessel leaves the heart?');
    await tester.enterText(find.widgetWithText(TextField, 'Option 1'), 'Aorta');
    await tester.enterText(find.widgetWithText(TextField, 'Option 2'), 'Vena cava');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Mark exactly one correct option.'), findsOneWidget);

    await tester.tap(find.byType(Checkbox).first);
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Which vessel leaves the heart?'), findsOneWidget);
    expect(find.text('1 question'), findsOneWidget);
    expect(find.text('Offline: 1 waiting'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'zzz');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('No questions match your search.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'vessel');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Which vessel leaves the heart?'), findsOneWidget);
  });

  testWidgets('the editor warns about an exact copy and about a reworded copy while typing', (tester) async {
    await tester.runAsync(() => QuestionsRepository(db).create(QuestionDraft(
          qtype: 'single_choice',
          stem: 'Which vessel carries blood away from the heart to the body?',
          answerSpec: {
            'options': [
              {'text': 'Aorta', 'correct': true},
              {'text': 'Femur', 'correct': false},
            ],
          },
        )));
    await openStudy(tester);
    await tester.tap(find.text('Add question'));
    await tester.pumpAndSettle();
    final stem = find.widgetWithText(TextField, 'Question');

    Future<void> typeAndWait(String text) async {
      await tester.enterText(stem, text);
      await tester.pump(const Duration(milliseconds: 800));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump();
    }

    await typeAndWait('Which vessel carries blood away from the heart to the body?');
    expect(find.byKey(const Key('editor-exact')), findsOneWidget);

    await typeAndWait('Which vessel carries blood away from the heart to the whole body?');
    expect(find.byKey(const Key('editor-exact')), findsNothing);
    expect(find.byKey(const Key('editor-similar')), findsOneWidget);

    await typeAndWait('Name the chamber that receives oxygenated blood from the lungs');
    expect(find.byKey(const Key('editor-similar')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
