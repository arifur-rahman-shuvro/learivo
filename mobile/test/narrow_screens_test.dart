import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/app/app.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/data/questions_repository.dart';
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:learivo/features/transfer/prompt_maker_screen.dart';
import 'package:learivo/features/transfer/transfer_screen.dart';
import 'package:learivo/sync/sync_controller.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_auth.dart';
import 'sync/fake_remote.dart';

/// A small phone (360 x 640) with the text turned up. Layout problems such as overflowing rows show
/// up here as errors, which wide test screens hide.
void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> smallPhone(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(() {
      tester.binding.setSurfaceSize(null);
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });
  }

  ProviderScope scope(Widget child) => ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')),
          databaseProvider.overrideWithValue(db),
          questionsRemoteProvider.overrideWithValue(FakeRemote()..offline = true),
        ],
        child: child,
      );

  /// A layout problem (such as an overflowing row) is thrown during a frame; the test framework keeps
  /// it and prints which widget caused it when it is checked here.
  void collect() {}

  void noProblems(tester, WidgetTester tester, String where) => expect(tester.takeException(), isNull, reason: where);

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> startApp(WidgetTester tester) async {
    await smallPhone(tester);
    collect();
    await tester.runAsync(() => QuestionsRepository(db).create(const QuestionDraft(
          qtype: 'single_choice',
          stem: 'A rather long question stem that goes on for a while so that wrapping is exercised properly on a narrow screen?',
          explanation: 'Because.',
          answerSpec: {
            'options': [
              {'text': 'A fairly long first option that also has to wrap', 'correct': true},
              {'text': 'Second option', 'correct': false},
            ]
          },
        )));
    await tester.pumpWidget(scope(const LearivoApp()));
    await settle(tester);
  }

  const quick = Timeout(Duration(seconds: 90));

  testWidgets('Home fits a small phone', (tester) async {
    await startApp(tester);
    noProblems(tester, 'Home');
    await tester.pumpWidget(const SizedBox());
  }, timeout: quick);

  for (final key in ['open-account', 'open-focus']) {
    testWidgets('$key opens a screen that fits a small phone', (tester) async {
      await startApp(tester);
      await tester.scrollUntilVisible(find.byKey(Key(key)), 300, scrollable: find.byType(Scrollable).first, maxScrolls: 20);
      await tester.ensureVisible(find.byKey(Key(key)));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(Key(key)));
      await settle(tester);
      noProblems(tester, key);
      await tester.pumpWidget(const SizedBox());
    }, timeout: quick);
  }

  for (final tab in ['Study', 'Practice', 'Review', 'Progress']) {
    testWidgets('$tab tab fits a small phone', (tester) async {
      await startApp(tester);
      await tester.tap(find.text(tab).last);
      await settle(tester);
      noProblems(tester, tab);
      await tester.pumpWidget(const SizedBox());
    }, timeout: quick);
  }

  for (final key in ['open-books', 'open-prompt-maker']) {
    testWidgets('$key opens a screen that fits a small phone', (tester) async {
      await startApp(tester);
      await tester.tap(find.text('Study').last);
      await settle(tester);
      await tester.tap(find.byKey(Key(key)));
      await settle(tester);
      noProblems(tester, key);
      await tester.pumpWidget(const SizedBox());
    }, timeout: quick);
  }

  testWidgets('import and prompt maker fit a small phone', (tester) async {
    await smallPhone(tester);
    collect();
    for (final screen in [const TransferScreen(), const PromptMakerScreen()]) {
      await tester.pumpWidget(scope(MaterialApp(home: screen)));
      await settle(tester);
      noProblems(tester, '${screen.runtimeType}');
    }
    await tester.pumpWidget(const SizedBox());
  });
}
