import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/data/questions_repository.dart';
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:learivo/features/study/conflicts_screen.dart';
import 'package:learivo/sync/questions_remote.dart';
import 'package:learivo/sync/sync_controller.dart';
import 'package:learivo/sync/sync_engine.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_auth.dart';
import 'sync/fake_remote.dart';

QuestionDraft draft(String stem) => QuestionDraft(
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
  testWidgets('a clashing edit is shown and the student keeps the other device text', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final remote = FakeRemote();
    await tester.runAsync(() async {
      remote.put('r1', stem: 'Old', version: 1);
      final engine = SyncEngine(db, remote);
      await engine.pull();
      await QuestionsRepository(db).update('r1', draft('Mine'));
      remote.rows['r1'] = RemoteQuestion(
        id: 'r1', qtype: 'single_choice', stem: 'Theirs', explanation: '',
        answerSpec: remote.rows['r1']!.answerSpec, difficulty: 3, taxonomyNodeId: null, source: '', status: 'active',
        version: 2, contentHash: 'h', createdAt: null, updatedAt: null,
      );
      await engine.sync();
    });

    await tester.pumpWidget(ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')),
        databaseProvider.overrideWithValue(db),
        questionsRemoteProvider.overrideWithValue(remote),
      ],
      child: const MaterialApp(home: ConflictsScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('changed the same part'), findsOneWidget);
    expect(find.text('Mine'), findsWidgets);

    await tester.tap(find.text('On the other device'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save my choices'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nothing to decide'), findsOneWidget);
    expect(remote.rows['r1']!.stem, 'Theirs');
  });

  testWidgets('nothing held shows the calm message', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')),
        databaseProvider.overrideWithValue(db),
        questionsRemoteProvider.overrideWithValue(FakeRemote()..offline = true),
      ],
      child: const MaterialApp(home: ConflictsScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nothing to decide'), findsOneWidget);
  });
}
