import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/file_gateway.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/data/questions_repository.dart';
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:learivo/features/transfer/transfer_screen.dart';
import 'package:learivo/sync/sync_controller.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_auth.dart';
import 'sync/fake_remote.dart';

class FakeFiles implements FileGateway {
  PickedText? next;
  Object? failWith;
  final shared = <(String, String, String)>[];

  @override
  Future<PickedText?> pickText() async {
    if (failWith != null) throw failWith!;
    return next;
  }

  @override
  Future<void> shareText(String fileName, String mimeType, String content) async => shared.add((fileName, mimeType, content));

  @override
  Future<PickedBytes?> pickPdf() async => null;
}

const csv = 'type,stem,option1,option2,correct\nsingle_choice,Which is a vessel?,Aorta,Femur,1\n';

void main() {
  late AppDatabase db;
  late FakeFiles files;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    files = FakeFiles();
  });
  tearDown(() => db.close());

  Widget app() => ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')),
          databaseProvider.overrideWithValue(db),
          questionsRemoteProvider.overrideWithValue(FakeRemote()..offline = true),
          fileGatewayProvider.overrideWithValue(files),
        ],
        child: const MaterialApp(home: TransferScreen()),
      );

  testWidgets('choosing a CSV file fills the box, checks it and imports', (tester) async {
    files.next = const PickedText('mine.csv', csv);
    await tester.pumpWidget(app());
    await tester.tap(find.text('Choose file'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Loaded mine.csv', skipOffstage: false), findsOneWidget);

    await tester.tap(find.text('Check the questions'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('do-import')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Imported 1 question', skipOffstage: false), findsOneWidget);
    final n = await tester.runAsync(() => QuestionsRepository(db).count(const QuestionFilter()));
    expect(n, 1);
  });

  testWidgets('a near copy of a question already in the bank is flagged and skipped by default', (tester) async {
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
    // One word added: not an exact copy, so only the near-copy check can see it.
    files.next = const PickedText(
        'near.csv', 'type,stem,option1,option2,correct\nsingle_choice,Which vessel carries blood away from the heart to the whole body?,Aorta,Femur,1\n');
    await tester.pumpWidget(app());
    await tester.tap(find.text('Choose file'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check the questions'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('similar-summary'), skipOffstage: false), findsOneWidget);
    expect(find.text('Nothing to import', skipOffstage: false), findsOneWidget);

    final sw = find.descendant(of: find.byKey(const Key('skip-similar')), matching: find.byType(Switch));
    await tester.ensureVisible(sw);
    await tester.pumpAndSettle();
    await tester.tap(sw);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(sw).value, isFalse);
    expect(find.text('Import 1 question', skipOffstage: false), findsOneWidget);
  });

  testWidgets('cancelling and a bad file leave a calm message', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('Choose file'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Loaded', skipOffstage: false), findsNothing);

    files.failWith = const FormatException('That file is larger than 10 MB. Split it into smaller files.');
    await tester.tap(find.text('Choose file'));
    await tester.pumpAndSettle();
    expect(find.textContaining('larger than 10 MB', skipOffstage: false), findsOneWidget);
  });

  testWidgets('sharing with no questions says so; with questions sends a named file', (tester) async {
    await tester.pumpWidget(app());
    await tester.ensureVisible(find.text('Share JSON file'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share JSON file'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(find.text('There are no questions to export.', skipOffstage: false), findsOneWidget);
    expect(files.shared, isEmpty);

    await tester.runAsync(() => QuestionsRepository(db).create(QuestionDraft(
          qtype: 'single_choice',
          stem: 'Q',
          answerSpec: {
            'options': [
              {'text': 'A', 'correct': true},
              {'text': 'B', 'correct': false},
            ],
          },
        )));
    await tester.tap(find.text('Share CSV file'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(files.shared.single.$1, 'learivo-questions.csv');
    expect(files.shared.single.$2, 'text/csv');
    expect(files.shared.single.$3, contains('Q'));
  });

  testWidgets('questions that fail the check give a copyable fix request for the AI', (tester) async {
    String? copied;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app());
    await tester.enterText(find.byType(TextField).first, '[{"type":"single_choice","stem":"","options":["A","B"],"correct":1}]');
    await tester.pump();
    await tester.tap(find.text('Check the questions'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('copy-fix-request')), findsOneWidget);
    await tester.tap(find.byKey(const Key('copy-fix-request')));
    await tester.pump();
    expect(copied, startsWith('My app rejected these questions from your last answer:\n- Question 1: '));
    expect(copied, contains('Fix only these questions.'));
    expect(find.textContaining('Fix request copied'), findsOneWidget);
  });
}
