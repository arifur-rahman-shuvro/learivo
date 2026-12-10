import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/prompt_builder.dart';
import 'package:learivo/features/transfer/prompt_maker_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  String? copied;

  setUp(() {
    copied = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

  Future<void> open(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 2600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: PromptMakerScreen())));
  }

  testWidgets('copies exactly the prompt the web would make for the same choices', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const Key('pm-subject')), 'Anatomy');
    await tester.enterText(find.byKey(const Key('pm-topic')), 'Heart');
    await tester.enterText(find.byKey(const Key('pm-tags')), 'heart, thorax');
    await tester.tap(find.byKey(const Key('pm-type-sba')));
    await tester.tap(find.byKey(const Key('pm-plus')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('pm-copy')));
    await tester.pump();
    final expected = buildPrompt(const PromptSpec(subject: 'Anatomy', topic: 'Heart', tags: 'heart, thorax', types: ['sba'], count: 25));
    expect(copied, expected);
    expect(copied, contains('Write 25 exam-style questions about: Anatomy > Heart'));
    expect(find.byKey(const Key('pm-message')), findsOneWidget);
  });

  testWidgets('count stays between 1 and 200', (tester) async {
    await open(tester);
    for (var i = 0; i < 6; i++) {
      await tester.tap(find.byKey(const Key('pm-minus')));
      await tester.pump();
    }
    expect(find.text('1'), findsOneWidget);
    expect(tester.widget<IconButton>(find.byKey(const Key('pm-minus'))).onPressed, isNull);
  });

  testWidgets('letting the AI decide shows coverage choices and the plan-only prompt', (tester) async {
    await open(tester);
    expect(find.byKey(const Key('pm-coverage-key')), findsNothing);
    await tester.tap(find.byKey(const Key('pm-auto')));
    await tester.pump();
    expect(find.byKey(const Key('pm-count')), findsNothing);
    await tester.tap(find.byKey(const Key('pm-coverage-complete')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('pm-copy')));
    await tester.pump();
    expect(copied, contains('COVERAGE (you decide the number of questions, I do not):'));
    expect(copied, contains('COMPLETE:'));
    await tester.tap(find.byKey(const Key('pm-copy-plan')));
    await tester.pump();
    expect(copied, startsWith('You are planning exam questions'));
  });

  testWidgets('copy mode has no style choice and asks for a faithful copy', (tester) async {
    await open(tester);
    expect(find.byKey(const Key('pm-style')), findsOneWidget);
    await tester.tap(find.text('Copy from photos or text'));
    await tester.pump();
    expect(find.byKey(const Key('pm-style')), findsNothing);
    await tester.tap(find.byKey(const Key('pm-copy')));
    await tester.pump();
    expect(copied, startsWith('I attached photos, screenshots, PDF pages or pasted text'));
  });
}
