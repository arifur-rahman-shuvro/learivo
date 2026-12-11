import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:learivo/app/app.dart';
import 'package:learivo/features/auth/auth_repository.dart';

import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/sync/sync_controller.dart';

import 'fake_auth.dart';
import 'sync/fake_remote.dart';

Widget appWith(FakeAuth auth) => ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        databaseProvider.overrideWithValue(AppDatabase(NativeDatabase.memory())),
        questionsRemoteProvider.overrideWithValue(FakeRemote()..offline = true),
      ],
      child: const LearivoApp(),
    );

void main() {
  testWidgets('signed in: shows five sections and switches between them', (tester) async {
    await tester.pumpWidget(appWith(FakeAuth(user: 'u1')));
    await tester.pumpAndSettle();

    for (final label in ['Home', 'Study', 'Practice', 'Review', 'Progress']) {
      expect(find.text(label), findsWidgets);
    }
    expect(find.text('0 of 20 answered'), findsOneWidget);

    await tester.tap(find.text('Progress').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Nothing to show yet'), findsOneWidget);
  });

  testWidgets('signed out: validates, shows server error, then signs in', (tester) async {
    final auth = FakeAuth();
    await tester.pumpWidget(appWith(auth));
    await tester.pumpAndSettle();

    expect(find.text('Sign in to your question bank.'), findsOneWidget);

    await tester.tap(find.text('Sign in').last);
    await tester.pump();
    expect(find.text('Enter a valid email address.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'a@b.com');
    await tester.enterText(find.byType(TextField).at(1), 'wrong-password');
    await tester.tap(find.text('Sign in').last);
    await tester.pumpAndSettle();
    expect(find.text('Invalid login credentials'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(1), 'correct-password');
    await tester.tap(find.text('Sign in').last);
    await tester.pumpAndSettle();
    expect(find.text('0 of 20 answered'), findsOneWidget);
    expect(auth.calls, ['signIn:a@b.com', 'signIn:a@b.com']);
  });

  testWidgets('signed out: Continue with Google needs no email or password and tells what to do next', (tester) async {
    final auth = FakeAuth();
    await tester.pumpWidget(appWith(auth));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('google-signin')));
    await tester.pumpAndSettle();
    expect(auth.calls, ['google']);
    expect(find.textContaining('Finish signing in with Google in your browser'), findsOneWidget);
    expect(find.text('Enter a valid email address.'), findsNothing);
    // Still on the sign-in screen until the browser sends the student back.
    expect(find.text('Sign in to your question bank.'), findsOneWidget);
  });
}
