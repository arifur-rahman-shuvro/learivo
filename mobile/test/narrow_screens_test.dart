import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/app/app.dart';
import 'package:learivo/data/attempts_repository.dart';
import 'package:learivo/data/review_repository.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/features/games/brain_games.dart';
import 'package:learivo/features/games/games_screen.dart';
import 'package:learivo/features/games/penalty_screen.dart';
import 'package:learivo/features/games/tictactoe_screen.dart';
import 'package:learivo/features/notes/notes_screen.dart';
import 'package:learivo/features/practice/exam_editor_screen.dart';
import 'package:learivo/features/practice/player_screen.dart';
import 'package:learivo/features/study/duplicates_screen.dart';
import 'package:learivo/features/study/question_editor_screen.dart';
import 'package:learivo/features/review/review_session_screen.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/data/questions_repository.dart';
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:learivo/features/transfer/prompt_maker_screen.dart';
import 'package:learivo/features/transfer/transfer_screen.dart';
import 'package:learivo/sync/sync_controller.dart';
import 'package:flutter/rendering.dart';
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

  void noProblems(WidgetTester tester, String where) {
    final problem = tester.takeException();
    if (problem == null) return;
    // Say which row overflowed: rows whose children are wider than the row itself.
    final found = <String>[];
    for (final r in tester.allRenderObjects.whereType<RenderFlex>()) {
      if (r.direction != Axis.horizontal || !r.hasSize) continue;
      var sum = 0.0;
      RenderBox? c = r.firstChild;
      while (c != null) {
        sum += c.size.width;
        c = (c.parentData! as FlexParentData).nextSibling;
      }
      if (sum > r.size.width + 0.5) found.add('${r.debugCreator} sum=$sum width=${r.size.width}');
    }
    final text = found.join(' ## ');
    fail('$where: ${text.length > 2500 ? text.substring(0, 2500) : text}');
  }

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

  Future<String> startAttempt(WidgetTester tester, PracticeSetup setup) async {
    await smallPhone(tester);
    collect();
    await tester.runAsync(() => QuestionsRepository(db).create(const QuestionDraft(
          qtype: 'single_choice',
          stem: 'A rather long question stem that goes on for a while so that wrapping is exercised properly on a narrow screen?',
          explanation: 'Because of a long explanation that also needs to wrap on a narrow screen without overflowing.',
          answerSpec: {
            'options': [
              {'text': 'A fairly long first option that also has to wrap', 'correct': true},
              {'text': 'Second option', 'correct': false},
            ]
          },
        )));
    final id = await tester.runAsync(() => AttemptsRepository(db).start(setup));
    return id!;
  }

  testWidgets('exam player (timer, palette, confidence) fits a small phone', (tester) async {
    final id = await startAttempt(tester, const PracticeSetup(exam: true, title: 'Mock', count: 1, timeLimitSec: 600, instantFeedback: false));
    await tester.pumpWidget(scope(MaterialApp(home: PlayerScreen(attemptId: id))));
    await settle(tester);
    noProblems(tester, 'Exam player');
    await tester.pumpWidget(const SizedBox());
  }, timeout: quick);

  testWidgets('practice player with instant feedback fits a small phone', (tester) async {
    final id = await startAttempt(tester, const PracticeSetup(count: 1));
    await tester.pumpWidget(scope(MaterialApp(home: PlayerScreen(attemptId: id))));
    await settle(tester);
    await tester.tap(find.textContaining('Second option'));
    await settle(tester);
    noProblems(tester, 'Practice player answered');
    await tester.pumpWidget(const SizedBox());
  }, timeout: quick);

  testWidgets('results screen fits a small phone', (tester) async {
    final id = await startAttempt(tester, const PracticeSetup(count: 1));
    await tester.pumpWidget(scope(MaterialApp(home: PlayerScreen(attemptId: id))));
    await settle(tester);
    await tester.tap(find.textContaining('Second option'));
    await settle(tester);
    await tester.tap(find.text('Finish'));
    await settle(tester);
    await tester.tap(find.text('Finish').last);
    await settle(tester);
    noProblems(tester, 'Results');
    await tester.pumpWidget(const SizedBox());
  }, timeout: quick);

  testWidgets('review card fits a small phone', (tester) async {
    await smallPhone(tester);
    collect();
    final qid = await tester.runAsync(() => QuestionsRepository(db).create(const QuestionDraft(
          qtype: 'single_choice',
          stem: 'A rather long question stem that goes on for a while so that wrapping is exercised properly?',
          answerSpec: {
            'options': [
              {'text': 'A fairly long first option that also has to wrap', 'correct': true},
              {'text': 'Second option', 'correct': false},
            ]
          },
        )));
    await tester.runAsync(() => ReviewRepository(db).addCards([qid!]));
    await tester.pumpWidget(scope(const MaterialApp(home: ReviewSessionScreen())));
    await settle(tester);
    noProblems(tester, 'Review card front');
    final show = find.byType(FilledButton);
    if (show.evaluate().isNotEmpty) {
      await tester.tap(show.first);
      await settle(tester);
      noProblems(tester, 'Review card back');
    }
    await tester.pumpWidget(const SizedBox());
  }, timeout: quick);

  testWidgets('question, exam and note editors fit a small phone', (tester) async {
    await smallPhone(tester);
    collect();
    for (final screen in [const QuestionEditorScreen(), const ExamEditorScreen(), const NoteEditorScreen(), const DuplicatesScreen()]) {
      await tester.pumpWidget(scope(MaterialApp(home: screen, key: UniqueKey())));
      await settle(tester);
      noProblems(tester, '${screen.runtimeType}');
    }
    await tester.pumpWidget(const SizedBox());
  }, timeout: quick);

  testWidgets('Finish confirmation dialog fits a small phone', (tester) async {
    final id = await startAttempt(tester, const PracticeSetup(count: 1));
    await tester.pumpWidget(scope(MaterialApp(home: PlayerScreen(attemptId: id))));
    await settle(tester);
    await tester.tap(find.text('Finish'));
    await settle(tester);
    expect(find.text('Finish this session?'), findsOneWidget);
    noProblems(tester, 'Finish dialog');
    await tester.pumpWidget(const SizedBox());
  }, timeout: quick);

  testWidgets('question list sheet fits a small phone', (tester) async {
    final id = await startAttempt(tester, const PracticeSetup(count: 1));
    await tester.pumpWidget(scope(MaterialApp(home: PlayerScreen(attemptId: id))));
    await settle(tester);
    await tester.tap(find.byTooltip('Question list'));
    await settle(tester);
    noProblems(tester, 'Question list sheet');
    await tester.pumpWidget(const SizedBox());
  }, timeout: quick);

  testWidgets('Games list, Tic-tac-toe and Penalty fit a small phone', (tester) async {
    await smallPhone(tester);
    for (final screen in <Widget>[const GamesScreen(), const TicTacToeScreen(), const PenaltyScreen()]) {
      await tester.pumpWidget(scope(MaterialApp(home: screen)));
      await settle(tester);
      noProblems(tester, '${screen.runtimeType}');
    }
    await tester.pumpWidget(const SizedBox());
  }, timeout: quick);

  testWidgets('Brain Gym (not enough questions, then a streak round) fits a small phone', (tester) async {
    await smallPhone(tester);
    await tester.pumpWidget(scope(const MaterialApp(home: StreakRunScreen())));
    await settle(tester);
    noProblems(tester, 'Streak run, not enough questions');
    for (var n = 1; n <= 4; n++) {
      await tester.runAsync(() => QuestionsRepository(db).create(QuestionDraft(
            qtype: 'single_choice',
            stem: 'Question number $n about the heart and its chambers, valves and the long path blood takes round the body?',
            explanation: 'Because $n.',
            answerSpec: {
              'options': [
                {'text': 'A fairly long right answer for number $n', 'correct': true},
                {'text': 'A fairly long wrong answer for number $n', 'correct': false},
                {'text': 'Another long wrong answer for number $n', 'correct': false},
              ],
            },
          )));
    }
    await tester.pumpWidget(scope(MaterialApp(key: UniqueKey(), home: const StreakRunScreen())));
    await settle(tester);
    await tester.tap(find.byKey(const Key('brain-start')));
    await settle(tester);
    noProblems(tester, 'Streak run playing');
    await tester.pumpWidget(const SizedBox());
  }, timeout: quick);
}
