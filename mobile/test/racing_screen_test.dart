import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/brain_repository.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/features/games/games_screen.dart';
import 'package:learivo/features/games/racing_screen.dart';
import 'package:material_ui/material_ui.dart';

double Function() seeded(int seed) {
  var x = seed & 0xFFFFFFFF;
  return () {
    x = (x * 1664525 + 1013904223) & 0xFFFFFFFF;
    return x / 4294967296;
  };
}

void main() {
  late AppDatabase db;
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> open(WidgetTester tester, {Size size = const Size(420, 900), double scale = 1}) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [databaseProvider.overrideWithValue(db)],
      child: MaterialApp(
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
        home: RacingScreen(random: seeded(1)),
      ),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
  }

  Future<void> driveUntilOver(WidgetTester tester) async {
    for (var i = 0; i < 4000; i++) {
      if (find.byKey(const Key('rc-result')).evaluate().isNotEmpty) return;
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('the games list offers Mini racing', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const MaterialApp(home: GamesScreen()),
    ));
    expect(find.byKey(const Key('game-racing')), findsOneWidget);
  });

  testWidgets('start, pause, resume, then a parked car is hit three times and the run ends with the best saved', (tester) async {
    await open(tester);
    expect(find.byKey(const Key('rc-intro')), findsOneWidget);
    await tester.tap(find.byKey(const Key('rc-start')));
    await tester.pump();
    expect(find.byKey(const Key('rc-intro')), findsNothing);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Score 0'), findsNothing); // the road is moving

    await tester.tap(find.byKey(const Key('rc-pause-button')));
    await tester.pump();
    expect(find.byKey(const Key('rc-pause')), findsOneWidget);
    await tester.tap(find.byKey(const Key('rc-resume')));
    await tester.pump();
    expect(find.byKey(const Key('rc-pause')), findsNothing);

    await driveUntilOver(tester);
    expect(find.byKey(const Key('rc-result')), findsOneWidget);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    final score = int.parse(tester.widget<Text>(find.byKey(const Key('rc-final'))).data!.split(' ').last);
    expect(score, greaterThan(0));
    final best = await tester.runAsync(() => BrainRepository(db).best('racing'));
    expect(best!.score, score);
    expect(best.plays, 1);
    expect(find.text('New best!'), findsOneWidget);

    // Race again starts a fresh run.
    await tester.tap(find.byKey(const Key('rc-again')));
    await tester.pump();
    expect(find.byKey(const Key('rc-result')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('dragging on the road steers the car without errors', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('rc-start')));
    await tester.pump();
    final g = await tester.startGesture(tester.getCenter(find.byKey(const Key('rc-stage'))));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(15, 0));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await g.up();
    final nitro = await tester.startGesture(tester.getCenter(find.byKey(const Key('rc-nitro'))));
    await tester.pump(const Duration(milliseconds: 200));
    await nitro.up();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('fits a small phone with large text', (tester) async {
    await open(tester, size: const Size(360, 640), scale: 1.3);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('rc-start')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
