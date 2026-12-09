import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/data/questions_repository.dart';
import 'package:learivo/data/structure_repository.dart';
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:learivo/features/study/duplicates_screen.dart';
import 'package:learivo/sync/sync_controller.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_auth.dart';
import 'sync/fake_remote.dart';

QuestionDraft q(String stem) => QuestionDraft(
      qtype: 'single_choice',
      stem: stem,
      answerSpec: {
        'options': [
          {'text': 'Aorta', 'correct': true},
          {'text': 'Femur', 'correct': false},
          {'text': 'Vena cava', 'correct': false},
        ],
      },
    );

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> open(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')),
        databaseProvider.overrideWithValue(db),
        questionsRemoteProvider.overrideWithValue(FakeRemote()..offline = true),
      ],
      child: const MaterialApp(home: DuplicatesScreen()),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('a bank with no copies says so', (tester) async {
    await tester.runAsync(() => QuestionsRepository(db).create(q('Which bone is longest in the body?')));
    await tester.runAsync(() => QuestionsRepository(db).create(q('Name the chamber that receives blood from the lungs')));
    await open(tester);
    expect(find.byKey(const Key('dup-none')), findsOneWidget);
  });

  testWidgets('keeping one archives the extra copy and moves its tag to the one that stays', (tester) async {
    final questions = QuestionsRepository(db);
    final structure = StructureRepository(db);
    final older = await tester.runAsync(() => questions.create(q('Which vessel leaves the heart?')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    final newer = await tester.runAsync(() => questions.create(q('Which vessel leaves the heart?')));
    final tag = await tester.runAsync(() => structure.addTag('Cardio'));
    await tester.runAsync(() => structure.setQuestionTag(newer!, tag!, true));
    await open(tester);

    // Created in the same second, the tie is broken by id, so read which one stays from the screen.
    final group = find.byWidgetPredicate((w) => w.key is ValueKey && '${(w.key! as ValueKey).value}'.startsWith('dup-group-'));
    expect(group, findsOneWidget);
    final keep = '${(tester.widget(group).key! as ValueKey).value}'.substring('dup-group-'.length);
    final extra = keep == older ? newer! : older!;
    await tester.tap(find.byKey(ValueKey('dup-keep-$keep')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('dup-message')), findsOneWidget);
    expect((await tester.runAsync(() => questions.get(extra)))!.status, 'archived');
    expect((await tester.runAsync(() => questions.get(keep)))!.status, 'active');
    expect(await tester.runAsync(() => structure.tagIdsFor(keep)), {tag}, reason: 'the tag ends up on the question that stays');
    expect(find.byKey(const Key('dup-none')), findsOneWidget);
  });

  testWidgets('"Not a duplicate" hides a reworded pair and is remembered', (tester) async {
    final questions = QuestionsRepository(db);
    final a = await tester.runAsync(() => questions.create(q('Which vessel carries blood away from the heart to the body?')));
    final b = await tester.runAsync(() => questions.create(q('Which vessel carries blood away from the heart to the whole body?')));
    await open(tester);
    final key = a!.compareTo(b!) < 0 ? '$a|$b' : '$b|$a';
    expect(find.byKey(ValueKey('dup-pair-$key')), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('dup-dismiss-$key')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
    expect(find.byKey(ValueKey('dup-pair-$key')), findsNothing);

    await open(tester); // a fresh screen: still hidden
    expect(find.byKey(ValueKey('dup-pair-$key')), findsNothing);
  });
}
