import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/brain_repository.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/features/games/cricket_screen.dart';
import 'package:learivo/features/games/games_screen.dart';
import 'package:material_ui/material_ui.dart';

double Function() seeded(int seed) {
  var x = (seed * 2654435761) & 0xFFFFFFFF;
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
        home: CricketScreen(random: seeded(3)),
      ),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
  }

  Future<void> frames(WidgetTester tester, int n) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  String status(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('cr-status'))).data!;

  testWidgets('the games list offers Mini cricket', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: GamesScreen()));
    expect(find.byKey(const Key('game-cricket')), findsOneWidget);
  });

  testWidgets('menu: modes, difficulty, best, help', (tester) async {
    await open(tester);
    expect(find.text('No best score yet'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cr-mode-chase')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('cr-diff-hard')));
    await tester.pump();
    expect(find.text('Fast balls and swing, tight timing, 7 fielders'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('cr-help')));
    await tester.tap(find.byKey(const Key('cr-help')));
    await tester.pump();
    expect(find.text('How to play'), findsWidgets);
  });

  testWidgets('play: the ball comes, a swing gives a result, pause and resume work', (tester) async {
    await open(tester);
    await tester.ensureVisible(find.byKey(const Key('cr-play')));
    await tester.tap(find.byKey(const Key('cr-play')));
    await tester.pump();
    expect(status(tester), 'Get ready…');
    for (var i = 0; i < 80 && status(tester) != 'Swing now!'; i++) {
      await frames(tester, 1);
    }
    expect(status(tester), 'Swing now!');
    await tester.tap(find.byKey(const Key('cr-pause-button')));
    await tester.pump();
    expect(find.byKey(const Key('cr-pause')), findsOneWidget);
    await tester.tap(find.byKey(const Key('cr-resume')));
    await tester.pump();
    expect(find.byKey(const Key('cr-pause')), findsNothing);
    for (var i = 0; i < 80 && status(tester) != 'Swing now!'; i++) {
      await frames(tester, 1);
    }
    await tester.tap(find.byKey(const Key('cr-stage')));
    await frames(tester, 2);
    expect(find.byKey(const Key('cr-word')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('quick play ends on the first wicket, saves the best and plays again', (tester) async {
    await open(tester);
    await tester.ensureVisible(find.byKey(const Key('cr-play')));
    await tester.tap(find.byKey(const Key('cr-play')));
    await tester.pump();
    for (var i = 0; i < 3000 && find.byKey(const Key('cr-final')).evaluate().isEmpty; i++) {
      if (find.byKey(const Key('cr-status')).evaluate().isNotEmpty && status(tester) == 'Swing now!') {
        await tester.tap(find.byKey(const Key('cr-stage')));
      }
      await frames(tester, 1);
    }
    expect(find.byKey(const Key('cr-final')), findsOneWidget);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    final runs = int.parse(tester.widget<Text>(find.byKey(const Key('cr-final'))).data!.split(' ').first);
    final best = await tester.runAsync(() => BrainRepository(db).best('cricket-quick-medium'));
    expect(best!.plays, 1);
    expect(best.score, runs);
    expect(find.byKey(const Key('cr-verdict')), findsOneWidget);
    await tester.tap(find.byKey(const Key('cr-again')));
    await tester.pump();
    expect(find.byKey(const Key('cr-final')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('fits a small phone with big text', (tester) async {
    await open(tester, size: const Size(360, 640), scale: 1.3);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byKey(const Key('cr-play')));
    await tester.tap(find.byKey(const Key('cr-play')));
    await frames(tester, 10);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
