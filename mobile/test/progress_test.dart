import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/attempts_repository.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/data/questions_repository.dart';
import 'package:learivo/data/stats_repository.dart';
import 'package:learivo/data/structure_repository.dart';
import 'package:learivo/domain/grading.dart';
import 'package:learivo/features/progress/progress_screen.dart';
import 'package:learivo/sync/sync_controller.dart';
import 'package:learivo/sync/sync_engine.dart';
import 'package:material_ui/material_ui.dart';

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
  late QuestionsRepository questions;
  late StructureRepository structure;
  late AttemptsRepository attempts;
  var n = 0;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    n = 0;
    questions = QuestionsRepository(db, idFactory: () => 'q${++n}');
    structure = StructureRepository(db, idFactory: () => 's${++n}');
    attempts = AttemptsRepository(db);
  });
  tearDown(() => db.close());

  Future<String> session({int right = 3, int wrong = 1, String reason = 'careless'}) async {
    final id = (await attempts.start(PracticeSetup(count: right + wrong)))!;
    final view = (await attempts.get(id))!;
    for (var i = 0; i < view.items.length; i++) {
      // Option order is not shuffled, so choice 0 is the right one.
      await attempts.patchItem(id, i, response: Response.choices([i < right ? 0 : 1]), confidence: i == 0 ? 'sure' : null);
    }
    await attempts.submit(id);
    if (wrong > 0) await attempts.setMistakeReason(id, right, reason);
    return id;
  }

  test('a session freezes the subject path, and Progress reads facts from it', () async {
    final a = await structure.addNode(null, 'Anatomy');
    final b = await structure.addNode(a, 'Thorax');
    for (var i = 0; i < 4; i++) {
      await questions.create(q('Q$i', b));
    }
    final id = await session();
    final item = (await attempts.get(id))!.items.first;
    expect(item.snapshot['path'], ['Anatomy', 'Thorax']);

    final data = await StatsRepository(db).load();
    expect(data.facts, hasLength(4));
    expect(data.facts.where((f) => f.correct), hasLength(3));
    expect(data.facts.every((f) => f.path.join('>') == 'Anatomy>Thorax'), isTrue);
    expect(data.facts.where((f) => f.reason == 'careless'), hasLength(1));
    expect(data.sessions.single.answered, 4);
  });

  test('sessions finished on the web are pulled once, and never overwrite waiting local ones', () async {
    final remote = FakeRemote();
    remote.attempts['w1'] = 'submitted';
    remote.heads['w1'] = {
      'id': 'w1', 'kind': 'exam', 'title': 'Web mock', 'question_count': 2, 'marks_correct': 4, 'marks_wrong': 1,
      'instant_feedback': false, 'time_limit_sec': 600, 'started_at': '2026-12-01T08:00:00Z',
    };
    remote.totals['w1'] = {
      'score': 3, 'correct_count': 1, 'wrong_count': 1, 'unanswered_count': 0, 'seconds_spent': 120,
      'submitted_at': '2026-12-01T08:10:00Z',
    };
    remote.items['w1'] = {
      0: {
        'position': 0, 'question_id': null, 'flagged': false, 'is_correct': true, 'marks': 4, 'seconds': 30,
        'confidence': 'sure', 'mistake_reason': null, 'response': {'choices': [0]},
        'snapshot': {'qtype': 'single_choice', 'stem': 'S', 'path': ['Physiology'], 'answer': {'options': []}},
      },
      1: {
        'position': 1, 'question_id': null, 'flagged': false, 'is_correct': false, 'marks': -1, 'seconds': 40,
        'confidence': null, 'mistake_reason': 'mixed_up', 'response': {'choices': [1]},
        'snapshot': {'qtype': 'single_choice', 'stem': 'T', 'path': ['Physiology'], 'answer': {'options': []}},
      },
    };
    final engine = SyncEngine(db, remote);
    await engine.sync();
    await engine.sync(); // second time changes nothing
    final data = await StatsRepository(db).load();
    expect(data.sessions.single.title, 'Web mock');
    expect(data.facts, hasLength(2));
    expect(data.facts.map((f) => f.path.single).toSet(), {'Physiology'});
    expect(data.facts.where((f) => f.reason == 'mixed_up'), hasLength(1));
    expect(await db.select(db.attempts).get(), hasLength(1));
    expect(await db.select(db.attemptItems).get(), hasLength(2));
  });

  testWidgets('the Progress screen shows readiness, subjects and reasons', (tester) async {
    late String a;
    await tester.runAsync(() async {
      a = await structure.addNode(null, 'Anatomy');
      for (var i = 0; i < 25; i++) {
        await questions.create(q('Q$i', a));
      }
      await session(right: 14, wrong: 6);
    });
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        questionsRemoteProvider.overrideWithValue(FakeRemote()..offline = true),
      ],
      child: const MaterialApp(home: ProgressScreen()),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();
    expect(find.text('Readiness'), findsOneWidget);
    expect(find.textContaining('About '), findsOneWidget);
    expect(find.text('By subject'), findsOneWidget);
    expect(find.textContaining('Anatomy'), findsWidgets);
    expect(find.text('Why you miss questions'), findsOneWidget);
    expect(find.textContaining('Careless: 1'), findsOneWidget);
    expect(find.text('20'), findsOneWidget); // answered
  });
}
