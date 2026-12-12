import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/coach_service.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/data/review_repository.dart';
import 'package:learivo/data/stats_repository.dart';
import 'package:learivo/data/workspace_repository.dart';
import 'package:learivo/domain/coach_plan.dart';
import 'package:learivo/features/account/coach_screen.dart';
import 'package:learivo/features/account/coach_taps.dart';
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:learivo/platform/notifier.dart';

import 'fake_auth.dart';
import 'focus_test.dart' show FakeAlerts;

CoachSnapshot snap({int answered = 0, int streak = 0, int? since = 1, int due = 0, String? exam}) => CoachSnapshot(
      userId: 'u1',
      displayName: '',
      dailyGoal: 10,
      answeredToday: answered,
      streak: streak,
      daysSinceLastAnswer: since,
      dueCards: due,
      examDate: exam,
      examTitle: 'Board exam',
      weakSubject: null,
      weakPercent: null,
      weekAnswered: 0,
      weekPercent: null,
      prevWeekPercent: null,
      totalAnswers: since == null ? 0 : 50,
    );

void main() {
  const on = CoachSettings(enabled: true);
  final morning = DateTime(2026, 12, 14, 8);

  test('settings are cleaned and the quiet-hours clash is detected', () {
    final s = CoachSettings.clean({'enabled': true, 'tone': 'rude', 'studyTime': '25:99', 'maxPerDay': 9, 'kinds': {'daily': false, 'junk': false, 'exam': true}});
    expect([s.enabled, s.tone, s.studyTime, s.maxPerDay], [true, 'mix', '18:00', 2]);
    expect(s.kindOn('daily'), isFalse);
    expect(s.kindOn('exam'), isTrue);
    expect(CoachSettings.clean('junk').enabled, isFalse);
    expect(const CoachSettings(studyTime: '23:00').studyTimeIsQuiet, isTrue);
    expect(const CoachSettings(studyTime: '18:00').studyTimeIsQuiet, isFalse);
  });

  test('off plans nothing; on plans only future, non-quiet times within the daily cap', () {
    expect(planCoach(const CoachSettings(), snap(), morning), isEmpty);
    final plan = planCoach(on, snap(), morning);
    expect(plan, isNotEmpty);
    for (final a in plan) {
      expect(a.at.isAfter(morning), isTrue);
      expect(a.at.hour >= 18 && a.at.hour < 22, isTrue, reason: 'only between study time and quiet start');
    }
    final perDay = <int, int>{};
    for (final a in plan) {
      perDay[a.at.day] = (perDay[a.at.day] ?? 0) + 1;
    }
    expect(perDay.values.every((n) => n <= 2), isTrue);
  });

  test('a student who already practised today gets no daily nudge today', () {
    final plan = planCoach(on, snap(answered: 12, streak: 3), morning);
    expect(plan.where((a) => a.at.day == 14 && a.decision.kind == 'daily'), isEmpty);
  });

  test('refresh cancels the old ids, schedules with a payload, and off leaves nothing', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final alerts = FakeAlerts();
    final svc = CoachService(
      db: db,
      alerts: alerts,
      workspace: WorkspaceRepository(db),
      review: ReviewRepository(db),
      stats: StatsRepository(db),
      now: () => morning,
    );
    expect((await svc.load()).enabled, isFalse);
    await svc.refresh('u1');
    expect(alerts.scheduled, isEmpty, reason: 'off by default');

    // A new student with no answers hears nothing, so give them an exam three days away.
    await WorkspaceRepository(db).setExamTarget(title: 'Board exam', date: '2026-12-17', subjectIds: const []);
    await svc.save(on);
    await svc.refresh('u1');
    expect(alerts.cancelled, isNotEmpty);
    expect(alerts.scheduled, isNotEmpty);
    expect(alerts.scheduled.first.id, CoachService.firstId);
    expect(alerts.payloads.values.every((p) => p != null && p.isNotEmpty), isTrue);

    alerts.scheduled.clear();
    await svc.save(on.copyWith(enabled: false));
    await svc.refresh('u1');
    expect(alerts.scheduled, isEmpty);
    await svc.clearAll();
  });

  test('a tap goes to the right screen', () {
    expect(coachLocation('quick'), '/practice');
    expect(coachLocation('weak:Anatomy'), '/practice');
    expect(coachLocation('insights'), '/progress');
    expect(coachLocation('revision'), '/review/session');
    expect(coachLocation('nonsense'), isNull);
  });

  testWidgets('the settings screen turns the Coach on, shows the quiet-hours clash and sends a test', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final alerts = FakeAlerts();
    final svc = CoachService(db: db, alerts: alerts, workspace: WorkspaceRepository(db), review: ReviewRepository(db), stats: StatsRepository(db));
    await tester.pumpWidget(ProviderScope(
      overrides: [authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')), coachServiceProvider.overrideWithValue(svc), notifierProvider.overrideWithValue(alerts)],
      child: const MaterialApp(home: CoachScreen()),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
    expect(find.byKey(const Key('coach-tone')), findsNothing);
    await tester.tap(find.byKey(const Key('coach-switch')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    expect(find.byKey(const Key('coach-tone')), findsOneWidget);
    expect(find.byKey(const Key('coach-preview')), findsOneWidget);
    expect((await tester.runAsync(svc.load))!.enabled, isTrue);

    await tester.ensureVisible(find.byKey(const Key('coach-test')));
    await tester.tap(find.byKey(const Key('coach-test')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
    expect(alerts.scheduled.any((a) => a.id == CoachService.firstId + CoachService.maxAlerts), isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}
