import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/ai_settings.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/data/questions_repository.dart';
import 'package:learivo/domain/ai/ai_client.dart';
import 'package:learivo/domain/ai/ai_providers.dart' show AiRequest;
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:learivo/features/transfer/ai_connection_screen.dart';
import 'package:learivo/features/transfer/prompt_maker_screen.dart';
import 'package:learivo/features/transfer/transfer_screen.dart';
import 'package:learivo/sync/sync_controller.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_auth.dart';
import 'sync/fake_remote.dart';

class MemoryKeys implements AiKeyStore {
  MemoryKeys([this.value = AiSettings.empty]);
  AiSettings value;
  @override
  Future<AiSettings> load() async => value;
  @override
  Future<void> save(AiSettings s) async => value = s;
}

String questions(int n) => jsonEncode([
      for (var i = 0; i < n; i++)
        {
          'type': 'sba',
          'stem': 'Which vessel is number ${i + 1}?',
          'options': [
            {'text': 'Aorta', 'correct': true},
            {'text': 'Femur', 'correct': false},
          ],
        }
    ]);

AiHttpResponse openai(String text) => AiHttpResponse(200, jsonEncode({'choices': [{'message': {'content': text}}]}));

void main() {
  late AppDatabase db;
  late MemoryKeys keys;
  late List<AiRequest> sent;
  late Future<AiHttpResponse> Function(AiRequest) reply;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    keys = MemoryKeys();
    sent = [];
    reply = (r) async => openai('OK');
  });
  tearDown(() => db.close());

  Widget app(Widget home) => ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')),
          databaseProvider.overrideWithValue(db),
          questionsRemoteProvider.overrideWithValue(FakeRemote()..offline = true),
          aiKeyStoreProvider.overrideWithValue(keys),
          aiSendProvider.overrideWithValue((r, t) {
            sent.add(r);
            return reply(r);
          }),
        ],
        child: MaterialApp(home: home),
      );

  Future<void> tall(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 2600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  testWidgets('connecting: a key that works is tested, then saved on the phone', (tester) async {
    await tall(tester);
    await tester.pumpWidget(app(const AiConnectionScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai-provider-openai')));
    await tester.pump();
    expect(find.textContaining('Paid.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('ai-key')), 'sk-mine-123');
    await tester.tap(find.byKey(const Key('ai-test')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai-ok')), findsOneWidget);
    expect(sent.single.url, 'https://api.openai.com/v1/chat/completions');
    expect(sent.single.headers['authorization'], 'Bearer sk-mine-123');
    expect(keys.value.active!.key, 'sk-mine-123');
    expect(keys.value.active!.model, 'gpt-5-mini');
    expect(find.byKey(const Key('ai-remove')), findsOneWidget);

    await tester.tap(find.byKey(const Key('ai-remove')));
    await tester.pumpAndSettle();
    expect(keys.value.active, isNull);
    expect(find.byKey(const Key('ai-remove')), findsNothing);
  });

  testWidgets('connecting: a rejected key is not saved, the key is not shown back, and advice is given', (tester) async {
    await tall(tester);
    reply = (r) async => const AiHttpResponse(401, '{"error":{"message":"Incorrect key sk-bad-999 provided"}}');
    await tester.pumpWidget(app(const AiConnectionScreen()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ai-key')), 'sk-bad-999');
    await tester.tap(find.byKey(const Key('ai-test')));
    await tester.pumpAndSettle();
    final shown = tester.widget<Text>(find.byKey(const Key('ai-bad'))).data!;
    expect(shown, contains('did not accept this key'));
    expect(shown, isNot(contains('sk-bad-999')));
    expect(find.byKey(const Key('ai-advice')), findsOneWidget);
    expect(keys.value.active, isNull);
    // The key box hides what is typed until asked.
    expect(tester.widget<TextField>(find.byKey(const Key('ai-key'))).obscureText, isTrue);
    await tester.tap(find.byKey(const Key('ai-key-show')));
    await tester.pump();
    expect(tester.widget<TextField>(find.byKey(const Key('ai-key'))).obscureText, isFalse);
  });

  testWidgets('connecting: an empty key asks for one without calling the provider', (tester) async {
    await tall(tester);
    await tester.pumpWidget(app(const AiConnectionScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai-test')));
    await tester.pumpAndSettle();
    expect(find.text('Paste your key first.'), findsOneWidget);
    expect(sent, isEmpty);
  });

  testWidgets('write with my AI: questions are written, then shown in Import to check', (tester) async {
    await tall(tester);
    keys.value = AiSettings.empty.save('openai', 'sk-ok', '');
    reply = (r) async => openai(questions(3));
    await tester.pumpWidget(app(const PromptMakerScreen()));
    await tester.enterText(find.byKey(const Key('pm-subject')), 'Anatomy');
    await tester.tap(find.byKey(const Key('pm-ai-write')));
    await tester.pumpAndSettle();
    expect(sent, hasLength(1));
    expect(jsonDecode(sent.single.body)['messages'][0]['content'], contains('Anatomy'));
    expect(find.byType(TransferScreen), findsOneWidget);
    expect(find.textContaining('Which vessel is number 3?'), findsWidgets);
    // Nothing is saved until the student imports.
    final n = await tester.runAsync(() => QuestionsRepository(db).count(const QuestionFilter()));
    expect(n, 0);
  });

  testWidgets('write with my AI: with no key it opens the connect screen first', (tester) async {
    await tall(tester);
    await tester.pumpWidget(app(const PromptMakerScreen()));
    await tester.tap(find.byKey(const Key('pm-ai-write')));
    await tester.pumpAndSettle();
    expect(find.byType(AiConnectionScreen), findsOneWidget);
    expect(sent, isEmpty);
    // Backing out without a key does not start anything.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(PromptMakerScreen), findsOneWidget);
    expect(find.byKey(const Key('pm-ai-progress')), findsNothing);
    expect(sent, isEmpty);
  });

  testWidgets('write with my AI: a provider error is shown in plain words', (tester) async {
    await tall(tester);
    keys.value = AiSettings.empty.save('openai', 'sk-ok', '');
    reply = (r) async => const AiHttpResponse(402, '{"error":{"message":"billing"}}');
    await tester.pumpWidget(app(const PromptMakerScreen()));
    await tester.tap(find.byKey(const Key('pm-ai-write')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('pm-ai-error'))).data, contains('no credit left'));
    expect(find.byType(TransferScreen), findsNothing);
  });

  testWidgets('write with my AI: Stop ends the run and the button comes back', (tester) async {
    await tall(tester);
    keys.value = AiSettings.empty.save('openai', 'sk-ok', '');
    final never = Completer<AiHttpResponse>();
    reply = (r) => never.future;
    await tester.pumpWidget(app(const PromptMakerScreen()));
    await tester.tap(find.byKey(const Key('pm-ai-write')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('pm-ai-progress')), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('pm-ai-write'))).onPressed, isNull);
    await tester.tap(find.byKey(const Key('pm-ai-stop')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('pm-ai-error'))).data, 'Stopped.');
    expect(tester.widget<FilledButton>(find.byKey(const Key('pm-ai-write'))).onPressed, isNotNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('write with my AI: copying text mode needs the text pasted first', (tester) async {
    await tall(tester);
    keys.value = AiSettings.empty.save('openai', 'sk-ok', '');
    await tester.pumpWidget(app(const PromptMakerScreen()));
    await tester.tap(find.text('Copy from photos or text'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('pm-ai-write')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pm-ai-error')), findsOneWidget);
    expect(sent, isEmpty);
  });
}
