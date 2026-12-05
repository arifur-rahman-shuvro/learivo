import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/cards_repository.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:learivo/features/cards/glossary_text.dart';
import 'package:learivo/sync/sync_controller.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_auth.dart';
import 'sync/fake_remote.dart';

void main() {
  testWidgets('glossary terms are underlined and tapping shows the meaning', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(() => CardsRepository(db).saveTerm(term: 'aorta', definition: 'The main artery'));
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')),
        databaseProvider.overrideWithValue(db),
        questionsRemoteProvider.overrideWithValue(FakeRemote()..offline = true),
      ],
      child: const MaterialApp(home: Scaffold(body: GlossaryText('Blood leaves through the Aorta, not the aortic arch.'))),
    ));
    await tester.pumpAndSettle();

    final rich = tester.widget<Text>(find.byType(Text).first).textSpan! as TextSpan;
    final linked = [for (final c in rich.children!) if ((c as TextSpan).recognizer != null) c.text];
    expect(linked, ['Aorta'], reason: 'whole words only, ignoring case');
    ((rich.children!.firstWhere((c) => (c as TextSpan).recognizer != null) as TextSpan).recognizer as TapGestureRecognizer).onTap!();
    await tester.pumpAndSettle();
    expect(find.text('The main artery'), findsOneWidget);
  });

  testWidgets('with no terms the text stays plain', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')),
        databaseProvider.overrideWithValue(db),
        questionsRemoteProvider.overrideWithValue(FakeRemote()..offline = true),
      ],
      child: const MaterialApp(home: Scaffold(body: GlossaryText('Just text'))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Just text'), findsOneWidget);
  });
}
