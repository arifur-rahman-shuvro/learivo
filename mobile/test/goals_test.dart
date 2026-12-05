import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/attempts_repository.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/data/questions_repository.dart';
import 'package:learivo/data/structure_repository.dart';
import 'package:learivo/data/workspace_repository.dart';
import 'package:learivo/domain/goals.dart';
import 'package:learivo/domain/grading.dart';
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:learivo/features/home/home_screen.dart';
import 'package:learivo/features/progress/achievements_screen.dart';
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
  late WorkspaceRepository ws;
  late DateTime clock;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    remote = FakeRemote();
    engine = SyncEngine(db, remote);
    clock = DateTime(2026, 12, 5, 12);
    ws = WorkspaceRepository(db, now: () => clock);
  });
  tearDown(() => db.close());

  test('exam target is saved, sent, cleared and brought down', () async {
    expect((await ws.examTarget()).date, isNull);
    await ws.setExamTarget(title: ' Final ', date: '2026-12-20', subjectIds: ['a', 'a']);
    final t = await ws.examTarget();
    expect([t.title, t.date, t.subjectIds], ['Final', '2026-12-20', ['a']]);
    await engine.sync();
    expect(remote.examTarget.date, '2026-12-20');

    remote.examTarget = const ExamTarget(title: 'Other device', date: '2027-01-10');
    await engine.sync();
    expect((await ws.examTarget()).title, 'Other device');

    await ws.setExamTarget(title: '', date: null, subjectIds: const []);
    await engine.sync();
    expect(remote.examTarget.date, isNull);
  });

  test('a waiting exam change is not replaced by the account', () async {
    remote.examTarget = const ExamTarget(title: 'Old', date: '2027-01-10');
    remote.offline = true;
    await ws.setExamTarget(title: 'Mine', date: '2026-12-30', subjectIds: const []);
    remote.offline = false;
    await engine.pullWorkspace();
    expect((await ws.examTarget()).title, 'Mine');
  });

  test('exam scope counts chosen subjects and practised questions', () async {
    final qs = QuestionsRepository(db);
    final st = StructureRepository(db);
    final attempts = AttemptsRepository(db);
    final anatomy = await st.addNode(null, 'Anatomy');
    final thorax = await st.addNode(anatomy, 'Thorax');
    final physio = await st.addNode(null, 'Physiology');
    for (var i = 0; i < 3; i++) {
      await qs.create(q('A$i', thorax));
    }
    await qs.create(q('P0', physio));
    await qs.create(q('Free', null));

    expect(await ws.examScope([]), (total: 5, seen: 0));
    expect(await ws.examScope([anatomy]), (total: 3, seen: 0));

    final id = (await attempts.start(const PracticeSetup(count: 5)))!;
    final view = (await attempts.get(id))!;
    for (var i = 0; i < view.items.length; i++) {
      await attempts.patchItem(id, i, response: Response.choices([0]));
    }
    await attempts.submit(id);
    expect((await ws.examScope([])).seen, 5);
    expect((await ws.examScope([physio])), (total: 1, seen: 1));
  });

  Widget app(Widget home, {Key? key}) => ProviderScope(
        key: key,
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')),
          databaseProvider.overrideWithValue(db),
          questionsRemoteProvider.overrideWithValue(FakeRemote()..offline = true),
        ],
        child: MaterialApp(home: home),
      );

  testWidgets('Achievements shows locked milestones with progress', (tester) async {
    await tester.pumpWidget(app(const AchievementsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('0 of 11 earned'), findsOneWidget);
    expect(find.text('First step'), findsOneWidget);
    expect(find.text('0 of 1'), findsWidgets);
  });

  testWidgets('Home asks for an exam, then shows a countdown', (tester) async {
    await tester.pumpWidget(app(const HomeScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Set your next exam'), findsOneWidget);

    await tester.runAsync(() => ws.setExamTarget(
        title: 'Finals', date: dayLabelFor(DateTime.now().add(const Duration(days: 10))), subjectIds: const []));
    await tester.pumpWidget(app(const HomeScreen(), key: UniqueKey()));
    await tester.pumpAndSettle();
    expect(find.text('Finals'), findsOneWidget);
    expect(find.textContaining('days to go'), findsOneWidget);
    expect(find.text('Next days'), findsOneWidget);
  });
}

String dayLabelFor(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
