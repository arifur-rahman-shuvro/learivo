import 'dart:async';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/focus_repository.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/domain/focus.dart';
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:learivo/features/focus/focus_screen.dart';
import 'package:learivo/platform/notifier.dart';
import 'package:learivo/sync/questions_remote.dart';
import 'package:learivo/sync/sync_controller.dart';
import 'package:learivo/sync/sync_engine.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_auth.dart';
import 'sync/fake_remote.dart';

class FakeAlerts implements AlertService {
  bool allow = true;
  final scheduled = <({int id, String title, DateTime at})>[];
  final payloads = <int, String?>{};
  final tapController = StreamController<String>.broadcast();
  String? launched;
  final cancelled = <int>[];
  @override
  Future<bool> requestPermission() async => allow;
  @override
  Future<void> schedule({required int id, required String title, required String body, required DateTime at, String? payload}) async {
    scheduled.add((id: id, title: title, at: at));
    payloads[id] = payload;
  }

  @override
  Stream<String> get taps => tapController.stream;
  @override
  Future<String?> launchPayload() async => launched;
  @override
  Future<void> cancel(int id) async => cancelled.add(id);
}

FocusRecord rec(String id, {int minutes = 25, String status = 'completed', DateTime? at}) {
  final start = at ?? DateTime.utc(2026, 12, 6, 8);
  return FocusRecord(
    id: id,
    kind: TimerMode.pomodoro,
    status: status,
    startedAt: start,
    endedAt: start.add(Duration(minutes: minutes)),
    focusSeconds: minutes * 60,
    plannedSeconds: 1500,
    localDay: '2026-12-06',
  );
}

void main() {
  late AppDatabase db;
  late FocusRepository repo;
  late FakeRemote remote;
  late SyncEngine engine;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = FocusRepository(db);
    remote = FakeRemote();
    engine = SyncEngine(db, remote);
  });
  tearDown(() => db.close());

  test('a saved session is listed once, even if saved again, and queued once', () async {
    await repo.save(rec('s-0001'));
    await repo.save(rec('s-0001'));
    await repo.save(rec('s-0002', at: DateTime.utc(2026, 12, 7)));
    expect((await repo.sessions()).map((s) => s.id), ['s-0002', 's-0001']);
    expect(await db.select(db.outbox).get(), hasLength(2));
  });

  test('sessions go up to the account, are not duplicated by a retry, and deletes go too', () async {
    await repo.save(rec('s-0001'));
    await repo.save(rec('s-0002', minutes: 5));
    await engine.sync();
    expect(remote.focusRows.keys.toSet(), {'s-0001', 's-0002'});
    expect(remote.focusRows['s-0002']!.focusSeconds, 300);
    expect(await db.select(db.outbox).get(), isEmpty);

    await repo.remove('s-0001');
    await engine.sync();
    expect(remote.focusRows.keys, ['s-0002']);
  });

  test('sessions from another device come down; ones removed there go; unsent local ones stay', () async {
    remote.focusRows['far-0001'] = RemoteFocus(
      id: 'far-0001',
      kind: 'stopwatch',
      status: 'completed',
      startedAt: DateTime.utc(2026, 12, 5, 9),
      endedAt: DateTime.utc(2026, 12, 5, 10),
      focusSeconds: 3600,
      plannedSeconds: null,
      localDay: '2026-12-05',
    );
    remote.offline = true;
    await repo.save(rec('mine-0001'));
    remote.offline = false;
    // Send fails while offline above only if flush ran; here nothing ran, so it is still waiting.
    await engine.pullFocus();
    final ids = (await repo.sessions()).map((s) => s.id).toSet();
    expect(ids, {'far-0001', 'mine-0001'});

    remote.focusRows.remove('far-0001');
    await engine.pullFocus();
    expect((await repo.sessions()).map((s) => s.id), ['mine-0001']);
  });

  test('the running timer and the chosen plan survive a restart; bad stored data is ignored', () async {
    expect(await repo.loadActive(), isNull);
    final t = startTimer(const TimerPlan(mode: TimerMode.countdown, focusMin: 45), 1700000000000, 'id-running-1');
    await repo.saveActive(t);
    final back = (await repo.loadActive())!;
    expect(back.toJson(), t.toJson());
    await repo.saveActive(null);
    expect(await repo.loadActive(), isNull);

    await repo.savePlan(const TimerPlan(mode: TimerMode.custom, focusMin: 90));
    expect((await repo.loadPlan()).focusMin, 90);
    await db.into(db.kvEntries).insertOnConflictUpdate(KvEntriesCompanion.insert(key: 'focus.active', value: '{not json'));
    expect(await repo.loadActive(), isNull);
  });

  test('study time counts completed and interrupted sessions, never cancelled, by calendar day and week', () {
    // 2026-12-06 is a Sunday: its week starts Monday 2026-11-30.
    expect(weekStartOf('2026-12-06'), '2026-11-30');
    expect(weekStartOf('2026-11-30'), '2026-11-30');
    final t = focusTotals([
      (day: '2026-12-06', status: 'completed', seconds: 1500),
      (day: '2026-12-06', status: 'cancelled', seconds: 40),
      (day: '2026-12-02', status: 'interrupted', seconds: 600),
      (day: '2026-11-29', status: 'completed', seconds: 3600),
    ], '2026-12-06');
    expect(t.today, 1500);
    expect(t.week, 2100);
    expect(t.total, 5700);
    expect(t.sessions, 3);
  });

  testWidgets('focus screen: start shows the clock, stopping under a minute saves nothing', (tester) async {
    final notifier = FakeAlerts();
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')),
        databaseProvider.overrideWithValue(db),
        questionsRemoteProvider.overrideWithValue(FakeRemote()..offline = true),
        notifierProvider.overrideWithValue(notifier),
      ],
      child: const MaterialApp(home: FocusScreen()),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    expect(find.text('Nothing yet. Sessions of a minute or more are saved here.'), findsOneWidget);
    expect(find.byKey(const Key('focus-week')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Last 14 days: ')), findsOneWidget);
    await tester.tap(find.text('Weekly'));
    await tester.pump();
    expect(find.bySemanticsLabel(RegExp('^Last 12 weeks: ')), findsOneWidget);
    await tester.tap(find.text('Monthly'));
    await tester.pump();
    expect(find.bySemanticsLabel(RegExp('^Last 12 months: ')), findsOneWidget);
    await tester.tap(find.byKey(Key('heat-${DateTime.now().toLocal().year.toString().padLeft(4, '0')}-${DateTime.now().toLocal().month.toString().padLeft(2, '0')}-${DateTime.now().toLocal().day.toString().padLeft(2, '0')}')));
    await tester.pump();
    expect(find.textContaining('no study'), findsOneWidget);
    expect(find.bySemanticsLabel('Study days in the last 12 weeks: 0 days with study'), findsOneWidget);

    await tester.tap(find.byKey(const Key('focus-start')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    expect(find.byKey(const Key('focus-clock')), findsOneWidget);
    expect(find.text('25:00'), findsOneWidget);
    // One alert, 25 minutes from now.
    expect(notifier.scheduled, hasLength(1));
    final inMin = notifier.scheduled.single.at.difference(DateTime.now()).inMinutes;
    expect(inMin, inInclusiveRange(24, 25));
    expect(notifier.scheduled.single.title, 'Focus session finished');

    await tester.tap(find.byKey(const Key('focus-pause')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    expect(find.byKey(const Key('focus-resume')), findsOneWidget);
    expect(notifier.cancelled, isNotEmpty, reason: 'pausing cancels the alert');

    await tester.tap(find.byKey(const Key('focus-stop')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    expect(find.text('Under a minute is not saved.'), findsOneWidget);
    expect(await tester.runAsync(() => repo.sessions()), isEmpty);
    expect(await tester.runAsync(() => repo.loadActive()), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('focus screen: when alerts are refused the timer still starts and says how to turn them on', (tester) async {
    final notifier = FakeAlerts()..allow = false;
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')),
        databaseProvider.overrideWithValue(db),
        questionsRemoteProvider.overrideWithValue(FakeRemote()..offline = true),
        notifierProvider.overrideWithValue(notifier),
      ],
      child: const MaterialApp(home: FocusScreen()),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    await tester.tap(find.byKey(const Key('focus-start')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    expect(find.byKey(const Key('focus-clock')), findsOneWidget);
    expect(find.textContaining('Alerts are off'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
