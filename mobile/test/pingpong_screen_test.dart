import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/features/games/games_screen.dart';
import 'package:learivo/features/games/pingpong_screen.dart';
import 'package:material_ui/material_ui.dart';

double Function() seeded(int seed) {
  var x = seed & 0xFFFFFFFF;
  return () {
    x = (x * 1664525 + 1013904223) & 0xFFFFFFFF;
    return x / 4294967296;
  };
}

void main() {
  Future<void> open(WidgetTester tester, {Size size = const Size(420, 900), double scale = 1}) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
      home: PingPongScreen(random: seeded(5)),
    ));
  }

  Future<void> frames(WidgetTester tester, int n) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('the games list offers Table tennis', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: GamesScreen()));
    expect(find.byKey(const Key('game-pingpong')), findsOneWidget);
  });

  testWidgets('the menu changes with the mode', (tester) async {
    await open(tester);
    expect(find.byKey(const Key('pp-level-expert')), findsOneWidget);
    expect(find.byKey(const Key('pp-target-11')), findsOneWidget);
    await tester.tap(find.byKey(const Key('pp-mode-practice')));
    await tester.pump();
    expect(find.byKey(const Key('pp-level-expert')), findsNothing);
    expect(find.byKey(const Key('pp-speed-slow')), findsOneWidget);
    expect(find.byKey(const Key('pp-target-11')), findsNothing);
    await tester.tap(find.byKey(const Key('pp-mode-local')));
    await tester.pump();
    expect(find.byKey(const Key('pp-bestof-5')), findsOneWidget);
    await tester.tap(find.byKey(const Key('pp-help')));
    await tester.pump();
    expect(find.text('How to play'), findsWidgets);
  });

  testWidgets('play: countdown, tap to serve, pause and resume, back to the menu', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('pp-play')));
    await tester.pump();
    await frames(tester, 3);
    expect(find.byKey(const Key('pp-count')), findsOneWidget);
    for (var i = 0; i < 80 && find.byKey(const Key('pp-serve-hint')).evaluate().isEmpty; i++) {
      await frames(tester, 1);
    }
    expect(find.byKey(const Key('pp-serve-hint')), findsOneWidget);
    expect(find.byKey(const Key('pp-serving-0')), findsOneWidget);
    final stage = find.byKey(const Key('pp-stage'));
    final bottom = tester.getBottomLeft(stage) + Offset(tester.getSize(stage).width / 2, -60);
    await tester.tapAt(bottom);
    await frames(tester, 4);
    expect(find.byKey(const Key('pp-serve-hint')), findsNothing);

    await tester.tap(find.byKey(const Key('pp-pause-button')));
    await tester.pump();
    expect(find.byKey(const Key('pp-pause')), findsOneWidget);
    await tester.tap(find.byKey(const Key('pp-resume')));
    await tester.pump();
    expect(find.byKey(const Key('pp-pause')), findsNothing);

    await tester.tap(find.byKey(const Key('pp-pause-button')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('pp-main-menu')));
    await tester.pump();
    expect(find.byKey(const Key('pp-menu')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a player who never hits loses an easy single set 5, then Rematch starts again', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('pp-level-easy')));
    await tester.tap(find.byKey(const Key('pp-target-5')));
    await tester.tap(find.byKey(const Key('pp-bestof-1')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('pp-play')));
    await tester.pump();
    final stage = find.byKey(const Key('pp-stage'));
    final tapAt = tester.getBottomLeft(stage) + Offset(tester.getSize(stage).width / 2, -60);
    for (var i = 0; i < 9000 && find.byKey(const Key('pp-result')).evaluate().isEmpty; i++) {
      if (find.byKey(const Key('pp-serve-hint')).evaluate().isNotEmpty) await tester.tapAt(tapAt);
      await frames(tester, 1);
    }
    expect(find.byKey(const Key('pp-result')), findsOneWidget);
    expect(find.byKey(const Key('pp-winner')), findsOneWidget);
    final final_ = tester.widget<Text>(find.byKey(const Key('pp-final'))).data!;
    expect(RegExp(r'^\d+ - \d+$').hasMatch(final_), isTrue);
    await tester.tap(find.byKey(const Key('pp-rematch')));
    await frames(tester, 20);
    expect(find.byKey(const Key('pp-result')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('two players and practice start without errors; small phone with big text fits', (tester) async {
    for (final mode in ['pp-mode-local', 'pp-mode-practice']) {
      await open(tester, size: const Size(360, 640), scale: 1.3);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(Key(mode)));
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('pp-play')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('pp-play')));
      await tester.pump();
      await frames(tester, 30);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });
}
