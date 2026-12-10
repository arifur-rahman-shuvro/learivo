import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/domain/widget_summary.dart';
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:learivo/features/home/home_screen.dart';
import 'package:learivo/platform/home_widget.dart';
import 'package:learivo/sync/sync_controller.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_auth.dart';
import 'sync/fake_remote.dart';

class FakeWidget implements HomeWidgetService {
  final published = <WidgetSummary>[];
  var cleared = 0;
  @override
  Future<void> publish(WidgetSummary s) async => published.add(s);
  @override
  Future<void> clear() async => cleared++;
}

void main() {
  test('widget text says it plainly, with singular and plural', () {
    const a = WidgetSummary(due: 0, streak: 0, answered: 0, goal: 20, day: '2026-12-10');
    expect([a.dueLine, a.streakLine, a.goalLine], ['No cards due', 'No streak yet', '0 of 20 answered today']);
    const b = WidgetSummary(due: 1, streak: 1, answered: 7, goal: 20, day: '2026-12-10');
    expect([b.dueLine, b.streakLine, b.goalLine], ['1 card due', '1 day in a row', '7 of 20 answered today']);
    const c = WidgetSummary(due: 12, streak: 5, answered: 25, goal: 20, day: '2026-12-10');
    expect([c.dueLine, c.streakLine, c.goalLine], ['12 cards due', '5 days in a row', 'Goal done: 25 of 20']);
    const d = WidgetSummary(due: 2, streak: 2, answered: 3, goal: 0, day: '2026-12-10');
    expect(d.goalLine, '3 answered today');
  });

  test('the payload carries only the day and three short lines', () {
    const s = WidgetSummary(due: 3, streak: 2, answered: 4, goal: 10, day: '2026-12-10');
    expect(s.toPayload(), {'day': '2026-12-10', 'line1': '3 cards due', 'line2': '2 days in a row', 'line3': '4 of 10 answered today'});
  });

  test('the day is year-month-day with zero padding', () {
    expect(WidgetSummary.dayOf(DateTime(2026, 1, 5, 23, 59)), '2026-01-05');
    expect(WidgetSummary.dayOf(DateTime(2026, 12, 10)), '2026-12-10');
  });

  test('the phone channel sends update and clear, and a missing widget never throws', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('app.learivo/widget'), (c) async {
      calls.add(c);
      return null;
    });
    final w = ChannelHomeWidget();
    await w.publish(const WidgetSummary(due: 1, streak: 1, answered: 1, goal: 1, day: '2026-12-10'));
    await w.clear();
    expect(calls.map((c) => c.method), ['update', 'clear']);
    expect((calls.first.arguments as Map)['line1'], '1 card due');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('app.learivo/widget'), (c) async => throw PlatformException(code: 'x'));
    await w.publish(const WidgetSummary(due: 1, streak: 1, answered: 1, goal: 1, day: '2026-12-10'));
    await w.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('app.learivo/widget'), null);
    await w.clear();
  });

  testWidgets('Home publishes today\'s numbers to the widget', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final widget = FakeWidget();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')),
        databaseProvider.overrideWithValue(db),
        questionsRemoteProvider.overrideWithValue(FakeRemote()..offline = true),
        homeWidgetProvider.overrideWithValue(widget),
      ],
      child: const MaterialApp(home: HomeScreen()),
    ));
    await tester.pumpAndSettle();
    expect(widget.published, isNotEmpty);
    final s = widget.published.last;
    expect([s.due, s.streak, s.answered], [0, 0, 0]);
    expect(s.goal, 20);
    expect(s.day, WidgetSummary.dayOf(DateTime.now()));
  });
}
