import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/data/questions_repository.dart';
import 'package:learivo/features/account/background_sync_tile.dart';
import 'package:learivo/platform/background_tasks.dart';
import 'package:learivo/sync/background_sync.dart';
import 'package:learivo/sync/sync_engine.dart';
import 'package:material_ui/material_ui.dart';

import 'sync/fake_remote.dart';

class FakeTasks implements BackgroundTasks {
  int scheduled = 0, cancelled = 0;
  @override
  Future<void> schedule() async => scheduled++;
  @override
  Future<void> cancel() async => cancelled++;
}

void main() {
  late AppDatabase db;
  late FakeRemote remote;
  var closed = 0;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    remote = FakeRemote();
    closed = 0;
  });
  tearDown(() => db.close());

  Future<OpenedSync> open(String uid) async => OpenedSync(SyncEngine(db, remote), () async => closed++);

  test('nobody signed in: nothing is opened and nothing happens', () async {
    var opened = false;
    final r = await runBackgroundSync(currentUser: () async => null, open: (u) async {
      opened = true;
      return open(u);
    });
    expect(r, BackgroundResult.skipped);
    expect(opened, isFalse);
  });

  test('signed in: changes from the account are brought down, and the database is closed', () async {
    remote.put('q1', stem: 'Made on the website');
    final r = await runBackgroundSync(currentUser: () async => 'u1', open: open);
    expect(r, BackgroundResult.done);
    expect(await QuestionsRepository(db).count(const QuestionFilter()), 1);
    expect(closed, 1);
  });

  test('no internet: asks the phone to try again later and still closes the database', () async {
    remote.offline = true;
    final r = await runBackgroundSync(currentUser: () async => 'u1', open: open);
    expect(r, BackgroundResult.retry);
    expect(closed, 1);
  });

  test('an unexpected error also means try again later, never a crash', () async {
    expect(await runBackgroundSync(currentUser: () async => throw StateError('x'), open: open), BackgroundResult.retry);
    expect(await runBackgroundSync(currentUser: () async => 'u1', open: (u) async => throw StateError('db')), BackgroundResult.retry);
    expect(closed, 0);
  });

  test('the choice is on by default, kept on the phone, and drives the schedule', () async {
    final tasks = FakeTasks();
    final s = BackgroundSyncService(db, tasks);
    expect(await s.enabled(), isTrue);
    await s.ensure();
    expect([tasks.scheduled, tasks.cancelled], [1, 0]);

    await s.setEnabled(false);
    expect(await s.enabled(), isFalse);
    expect(tasks.cancelled, 1);
    await s.ensure();
    expect(tasks.cancelled, 2);
    expect(tasks.scheduled, 1);

    await s.setEnabled(true);
    expect(await s.enabled(), isTrue);
    expect(tasks.scheduled, 2);

    await db.into(db.kvEntries).insertOnConflictUpdate(KvEntriesCompanion.insert(key: 'pref.background_sync', value: 'garbage'));
    expect(await s.enabled(), isTrue);
  });

  test('schedule settings: about every six hours', () {
    expect(backgroundSyncEvery, const Duration(hours: 6));
    expect(backgroundSyncEvery >= const Duration(minutes: 15), isTrue, reason: 'Android never runs periodic work more often than 15 minutes');
  });

  testWidgets('Account switch turns background sync off and on', (tester) async {
    final tasks = FakeTasks();
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db), backgroundTasksProvider.overrideWithValue(tasks)],
      child: const MaterialApp(home: Scaffold(body: BackgroundSyncTile())),
    ));
    await tester.pump();
    await tester.pump();
    expect(tester.widget<SwitchListTile>(find.byKey(const Key('bg-sync-switch'))).value, isTrue);
    await tester.tap(find.byKey(const Key('bg-sync-switch')));
    await tester.pump();
    await tester.pump();
    expect(tester.widget<SwitchListTile>(find.byKey(const Key('bg-sync-switch'))).value, isFalse);
    expect(tasks.cancelled, 1);
    await tester.pumpWidget(const SizedBox());
  });
}
