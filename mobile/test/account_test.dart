import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/coach_service.dart';
import 'package:learivo/data/review_repository.dart';
import 'package:learivo/data/stats_repository.dart';
import 'package:learivo/data/workspace_repository.dart';

import 'package:learivo/data/ai_settings.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/data/reminder_service.dart';
import 'package:learivo/features/account/account_screen.dart';
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:learivo/platform/home_widget.dart';
import 'package:learivo/sync/background_sync.dart';
import 'package:learivo/platform/local_wipe.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_auth.dart';
import 'ai_writer_test.dart' show MemoryKeys;
import 'background_sync_test.dart' show FakeTasks;
import 'focus_test.dart' show FakeAlerts;
import 'home_widget_test.dart' show FakeWidget;

class FakeWipe implements LocalWipe {
  final wiped = <String>[];
  @override
  Future<void> wipe(String userId) async => wiped.add(userId);
}

void main() {
  late AppDatabase db;
  late FakeAuth auth;
  late FakeWipe wipe;
  late FakeAlerts alerts;
  late MemoryKeys keys;
  late FakeWidget widget;
  late FakeTasks tasks;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    auth = FakeAuth(user: 'u1');
    wipe = FakeWipe();
    alerts = FakeAlerts();
    widget = FakeWidget();
    tasks = FakeTasks();
    keys = MemoryKeys(AiSettings.empty.save('openai', 'sk-private', ''));
  });
  tearDown(() => db.close());

  Future<void> open(WidgetTester tester) async {
    // Tall enough that the whole (lazy) list is built.
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        localWipeProvider.overrideWithValue(wipe),
        aiKeyStoreProvider.overrideWithValue(keys),
        homeWidgetProvider.overrideWithValue(widget),
        backgroundTasksProvider.overrideWithValue(tasks),
        backgroundSyncProvider.overrideWithValue(BackgroundSyncService(db, tasks)),
        reminderServiceProvider.overrideWithValue(ReminderService(db, alerts)),
        coachServiceProvider.overrideWithValue(CoachService(db: db, alerts: alerts, workspace: WorkspaceRepository(db), review: ReviewRepository(db), stats: StatsRepository(db))),
      ],
      child: const MaterialApp(home: AccountScreen()),
    ));
    await tester.pump();
  }

  testWidgets('shows the email and signs out after confirming', (tester) async {
    await open(tester);
    expect(find.text('student@example.com'), findsOneWidget);
    await tester.tap(find.byKey(const Key('signout')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-signout')));
    await tester.pumpAndSettle();
    expect(auth.user, isNull);
    expect(keys.value.keys, isEmpty, reason: 'AI keys are forgotten on sign out');
    expect(widget.cleared, 1, reason: 'the home-screen widget is emptied');
    expect(tasks.cancelled, 1, reason: 'background sync stops on sign out');
    expect(alerts.cancelled, containsAll([7400, 7406, 7301]), reason: 'reminder and focus alerts are cleared');
  });

  testWidgets('delete needs the word DELETE and a password', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('delete-account')));
    await tester.pumpAndSettle();
    FilledButton button() => tester.widget<FilledButton>(find.byKey(const Key('confirm-delete')));
    expect(button().onPressed, isNull);
    await tester.enterText(find.byKey(const Key('delete-password')), 'right-password');
    await tester.pump();
    expect(button().onPressed, isNull, reason: 'the word is still missing');
    await tester.enterText(find.byKey(const Key('delete-typed')), 'delete');
    await tester.pump();
    expect(button().onPressed, isNull, reason: 'it must be capital letters');
    await tester.enterText(find.byKey(const Key('delete-typed')), 'DELETE');
    await tester.pump();
    expect(button().onPressed, isNotNull);
    expect(auth.calls, isNot(contains('delete')));
  });

  testWidgets('Google-only account: no password steps, delete needs only the word', (tester) async {
    auth.googleOnly = true;
    await open(tester);
    expect(find.byKey(const Key('change-password')), findsNothing);
    expect(find.byKey(const Key('change-email')), findsNothing);
    expect(find.byKey(const Key('google-note')), findsOneWidget);
    await tester.tap(find.byKey(const Key('delete-account')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('delete-password')), findsNothing);
    await tester.enterText(find.byKey(const Key('delete-typed')), 'DELETE');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byKey(const Key('confirm-delete'))).onPressed, isNotNull);
  });

  testWidgets('a wrong password shows an error and deletes nothing', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('delete-account')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('delete-password')), 'nope');
    await tester.enterText(find.byKey(const Key('delete-typed')), 'DELETE');
    await tester.pump();
    await tester.tap(find.byKey(const Key('confirm-delete')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('delete-error')), findsOneWidget);
    expect(find.text('That password is not correct.'), findsOneWidget);
    expect(auth.user, 'u1');
    expect(wipe.wiped, isEmpty);
  });

  testWidgets('a right password deletes, then clears this phone', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('delete-account')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('delete-password')), 'right-password');
    await tester.enterText(find.byKey(const Key('delete-typed')), 'DELETE');
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('confirm-delete')));
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await tester.pump();
    expect(auth.user, isNull);
    expect(wipe.wiped, ['u1']);
    expect(keys.value.keys, isEmpty, reason: 'AI keys are forgotten when the account is deleted');
    expect(widget.cleared, 1);
    expect(tasks.cancelled, 1, reason: 'background sync stops when the account is deleted');
    expect(alerts.cancelled, isNotEmpty);
  });

  Future<void> fillPassword(WidgetTester tester, {String current = 'right-password', String next = 'new-password-1', String again = 'new-password-1'}) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('change-password')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('cp-current')), current);
    await tester.enterText(find.byKey(const Key('cp-new')), next);
    await tester.enterText(find.byKey(const Key('cp-again')), again);
    await tester.tap(find.byKey(const Key('cp-save')));
    await tester.pumpAndSettle();
  }

  testWidgets('change password: too short and mismatch are caught before any request', (tester) async {
    await fillPassword(tester, next: 'short', again: 'short');
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('cp-new')), 'long-enough-1');
    await tester.enterText(find.byKey(const Key('cp-again')), 'long-enough-2');
    await tester.tap(find.byKey(const Key('cp-save')));
    await tester.pumpAndSettle();
    expect(find.text('The two new passwords do not match.'), findsOneWidget);
    expect(auth.calls.where((c) => c.startsWith('change')), isEmpty);
  });

  testWidgets('change password: a wrong current password shows the error and keeps the dialog', (tester) async {
    await fillPassword(tester, current: 'nope');
    expect(find.text('Your current password is incorrect.'), findsOneWidget);
    expect(auth.currentPassword, 'right-password');
  });

  testWidgets('change password: success closes the dialog and sets the new password', (tester) async {
    await fillPassword(tester);
    expect(auth.currentPassword, 'new-password-1');
    expect(find.byKey(const Key('cp-save')), findsNothing);
    expect(find.text('Password changed.'), findsOneWidget);
  });

  Future<void> fillEmail(WidgetTester tester, {String email = 'new@example.com', String password = 'right-password'}) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('change-email')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ce-email')), email);
    await tester.enterText(find.byKey(const Key('ce-password')), password);
    await tester.tap(find.byKey(const Key('ce-save')));
    await tester.pumpAndSettle();
  }

  testWidgets('change email: a bad address is caught before any request', (tester) async {
    await fillEmail(tester, email: 'not-an-email');
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(auth.calls.where((c) => c.startsWith('email')), isEmpty);
  });

  testWidgets('change email: same address and wrong password show errors', (tester) async {
    await fillEmail(tester, email: 'student@example.com');
    expect(find.text('That is already your email.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('ce-email')), 'new@example.com');
    await tester.enterText(find.byKey(const Key('ce-password')), 'nope');
    await tester.tap(find.byKey(const Key('ce-save')));
    await tester.pumpAndSettle();
    expect(find.text('That password is not correct.'), findsOneWidget);
  });

  testWidgets('change email: success says to check the new inbox; the shown email stays until confirmed', (tester) async {
    await fillEmail(tester);
    expect(find.byKey(const Key('ce-done')), findsOneWidget);
    expect(auth.calls, contains('email:new@example.com'));
    expect(auth.email, 'student@example.com');
  });

  test('email change messages match the web app', () {
    expect(emailChangeMessage('Email rate limit exceeded'), 'Too many requests. Wait a few minutes and try again.');
    expect(emailChangeMessage('Unable to validate email address: invalid format'), 'Enter a valid email address.');
    expect(emailChangeMessage('A user with this email address has already been registered'), 'That email cannot be used. Try a different address.');
    expect(emailChangeMessage('Something else'), 'Something else');
  });
}
