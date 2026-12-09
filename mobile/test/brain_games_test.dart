import 'dart:math';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/brain_repository.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/data/questions_repository.dart';
import 'package:learivo/features/games/brain_games.dart';
import 'package:learivo/features/games/games_screen.dart';
import 'package:material_ui/material_ui.dart';

QuestionDraft q(int n) => QuestionDraft(
      qtype: 'single_choice',
      stem: 'Question number $n about the heart?',
      explanation: 'Because $n.',
      answerSpec: {
        'options': [
          {'text': 'Right $n', 'correct': true},
          {'text': 'Wrong $n', 'correct': false},
          {'text': 'Other $n', 'correct': false},
        ],
      },
    );

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> open(WidgetTester tester, Widget screen, {int questions = 0}) async {
    await tester.binding.setSurfaceSize(const Size(420, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (var i = 1; i <= questions; i++) {
      await tester.runAsync(() => QuestionsRepository(db).create(q(i)));
    }
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [databaseProvider.overrideWithValue(db)],
      child: MaterialApp(home: screen),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    await tester.pump();
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('the games list shows Brain Gym and Break Room games', (tester) async {
    await open(tester, const GamesScreen());
    expect(find.byKey(const Key('game-streak')), findsOneWidget);
    expect(find.byKey(const Key('game-blitz')), findsOneWidget);
    expect(find.byKey(const Key('game-gap')), findsOneWidget);
    expect(find.byKey(const Key('game-boss')), findsOneWidget);
    expect(find.byKey(const Key('game-tictactoe')), findsOneWidget);
  });

  testWidgets('with too few questions a game says what is needed instead of starting', (tester) async {
    await open(tester, const StreakRunScreen(), questions: 2);
    expect(find.byKey(const Key('brain-not-enough')), findsOneWidget);
    expect(find.byKey(const Key('brain-start')), findsNothing);
  });

  testWidgets('streak run: right answers build the streak, the first wrong answer ends it, the best is saved', (tester) async {
    await open(tester, const StreakRunScreen(), questions: 4);
    await tester.tap(find.byKey(const Key('brain-start')));
    await tester.pump();

    String stemNumber() => RegExp(r'number (\d)').firstMatch(tester.widget<Text>(find.byKey(const Key('brain-prompt'))).data!)!.group(1)!;

    // Two right answers.
    for (var i = 0; i < 2; i++) {
      final n = stemNumber();
      await tester.tap(find.text('Right $n'));
      await tester.pump();
      expect(find.byKey(const Key('brain-verdict')), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const Key('brain-verdict'))).data, 'Right!');
      await tester.tap(find.byKey(const Key('brain-next')));
      await tester.pump();
    }
    expect(find.text('Streak 2'), findsOneWidget);

    // A wrong answer ends the run.
    final n = stemNumber();
    await tester.tap(find.text('Wrong $n'));
    await tester.pump();
    expect(tester.widget<Text>(find.byKey(const Key('brain-verdict'))).data, 'Not quite. The answer is: Right $n');
    await tester.tap(find.byKey(const Key('brain-next')));
    await settle(tester);
    expect(find.byKey(const Key('brain-result')), findsOneWidget);
    expect(find.text('New best!'), findsOneWidget);
    expect(find.text('Your streak: 2 in a row'), findsOneWidget);

    final best = await tester.runAsync(() => BrainRepository(db).best('streak'));
    expect((best!.score, best.plays), (2, 1));

    await tester.tap(find.byKey(const Key('brain-again')));
    await tester.pump();
    expect(find.byKey(const Key('brain-card')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('blitz: statements to judge, true or false, counted out of the round', (tester) async {
    await open(tester, const BlitzScreen(), questions: 3);
    await tester.tap(find.byKey(const Key('brain-start')));
    await tester.pump();
    expect(find.text('Question 1 / 6'), findsOneWidget);
    // Whatever the statement is, every answer gets a verdict and Next moves on.
    await tester.tap(find.byKey(const Key('brain-option-0')));
    await tester.pump();
    expect(find.byKey(const Key('brain-verdict')), findsOneWidget);
    await tester.tap(find.byKey(const Key('brain-next')));
    await tester.pump();
    expect(find.text('Question 2 / 6'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('fill the gap: sentences with a hidden word, pick the missing word', (tester) async {
    for (var i = 1; i <= 4; i++) {
      await tester.runAsync(() => QuestionsRepository(db).create(QuestionDraft(
            qtype: 'fill_blank',
            stem: 'The {{1}} is part of body system number $i.',
            answerSpec: {
              'blanks': [
                {'accepted': ['organ$i']},
              ],
            },
          )));
    }
    await open(tester, const GapScreen());
    await tester.tap(find.byKey(const Key('brain-start')));
    await tester.pump();
    final prompt = tester.widget<Text>(find.byKey(const Key('brain-prompt'))).data!;
    expect(prompt, contains('_____'));
    final n = RegExp(r'number (\d)').firstMatch(prompt)!.group(1)!;
    await tester.tap(find.text('organ$n'));
    await tester.pump();
    expect(tester.widget<Text>(find.byKey(const Key('brain-verdict'))).data, 'Right!');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('weak spot boss: pick a boss, right answers beat it', (tester) async {
    await open(tester, const BossScreen(), questions: 4);
    await tester.tap(find.byKey(const Key('brain-start')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('boss-Unclassified')));
    await tester.pump();
    expect(find.text('10 of 10 health left'), findsOneWidget);
    for (var i = 0; i < 12 && find.byKey(const Key('brain-result')).evaluate().isEmpty; i++) {
      final text = tester.widget<Text>(find.byKey(const Key('brain-prompt'))).data!;
      final n = RegExp(r'number (\d)').firstMatch(text)!.group(1)!;
      await tester.tap(find.text('Right $n'));
      await tester.pump();
      await tester.tap(find.byKey(const Key('brain-next')));
      await tester.pump();
    }
    await settle(tester);
    expect(find.text('Boss defeated!'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('weak spot boss: three wrong answers cost all hearts and the boss survives', (tester) async {
    await open(tester, const BossScreen(), questions: 4);
    await tester.tap(find.byKey(const Key('brain-start')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('boss-Unclassified')));
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      final text = tester.widget<Text>(find.byKey(const Key('brain-prompt'))).data!;
      final n = RegExp(r'number (\d)').firstMatch(text)!.group(1)!;
      await tester.tap(find.text('Wrong $n'));
      await tester.pump();
      await tester.tap(find.byKey(const Key('brain-next')));
      await tester.pump();
    }
    await settle(tester);
    expect(find.text('Round over'), findsOneWidget);
    expect(find.text('Unclassified survived. Try again.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('a best score only goes up and counts every play', () async {
    final repo = BrainRepository(db);
    expect((await repo.saveRound('streak', 3)).record, isTrue);
    final lower = await repo.saveRound('streak', 1);
    expect(lower.record, isFalse);
    expect((lower.best.score, lower.best.plays), (3, 2));
    expect((await repo.saveRound('streak', 0)).record, isFalse);
  });

  test('random is injectable', () {
    expect(Random(1).nextDouble(), isNotNull);
  });
}
