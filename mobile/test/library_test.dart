import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:learivo/features/library/library_screen.dart';
import 'package:learivo/sync/sync_controller.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_auth.dart';
import 'sync/fake_remote.dart';

void main() {
  testWidgets('add a subject and a tag, and a duplicate name is refused', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')),
        databaseProvider.overrideWithValue(db),
        questionsRemoteProvider.overrideWithValue(FakeRemote()..offline = true),
      ],
      child: const MaterialApp(home: LibraryScreen()),
    ));
    await tester.pumpAndSettle();

    Future<void> add(String button, String name) async {
      await tester.tap(find.widgetWithText(FloatingActionButton, button));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(EditableText)), name);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }

    await add('New subject', 'Anatomy');
    expect(find.text('Anatomy'), findsOneWidget);
    await add('New subject', 'anatomy');
    expect(find.textContaining('already exists'), findsOneWidget);

    await tester.pump(const Duration(seconds: 6)); // let the message go so it does not cover the button
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tags'));
    await tester.pumpAndSettle();
    await add('New tag', 'High yield');
    expect(find.text('High yield'), findsOneWidget);
    expect(find.text('0 questions'), findsOneWidget);
  });
}
