import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/features/games/game_settings.dart';
import 'package:learivo/features/games/game_settings_screen.dart';
import 'package:learivo/features/games/games_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final fb = GameFeedback.instance;
  late List<int> buzzes;
  late int clicks;
  var ms = 0;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fb.settings.value = const GameSettings();
    buzzes = [];
    clicks = 0;
    ms = 1000;
    fb.now = () => DateTime.fromMillisecondsSinceEpoch(ms);
    fb.buzz = (k) async => buzzes.add(k);
    fb.clickSound = () async => clicks++;
  });

  tearDown(() {
    fb.now = DateTime.now;
    fb.settings.value = const GameSettings();
  });

  test('defaults: sound off, vibration on', () {
    expect(fb.settings.value.sound, isFalse);
    expect(fb.settings.value.vibration, isTrue);
    expect(fb.settings.value.sensitivity, 1.15);
    expect(fb.settings.value.table, TableColour.blue);
  });

  test('feedback follows the switches', () {
    fb.tap();
    expect(buzzes, [0]);
    expect(clicks, 0);
    ms += 200;
    fb.settings.value = const GameSettings(sound: true, vibration: false);
    fb.bad();
    expect(buzzes, [0]);
    expect(clicks, 1);
    ms += 200;
    fb.settings.value = const GameSettings(sound: false, vibration: false);
    fb.point();
    expect(buzzes, [0]);
    expect(clicks, 1);
  });

  test('a busy game cannot buzz more than about 8 times a second', () {
    for (var i = 0; i < 10; i++) {
      fb.tap();
      ms += 20;
    }
    expect(buzzes.length, lessThanOrEqualTo(2));
    ms += 500;
    fb.point();
    expect(buzzes.last, 1);
  });

  test('choices are saved and loaded, and sensitivity stays in range', () async {
    await fb.update(const GameSettings(sound: true, vibration: false, sensitivity: 1.4, table: TableColour.red));
    fb.settings.value = const GameSettings();
    await fb.load();
    expect(fb.settings.value, const GameSettings(sound: true, vibration: false, sensitivity: 1.4, table: TableColour.red));
    expect(const GameSettings().copyWith(sensitivity: 9).sensitivity, GameSettings.maxSensitivity);
    expect(const GameSettings().copyWith(sensitivity: 0).sensitivity, GameSettings.minSensitivity);
  });

  testWidgets('Games hub opens the settings screen and the switches work', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GamesScreen()));
    await tester.tap(find.byKey(const Key('games-settings')));
    await tester.pumpAndSettle();
    expect(find.byType(GameSettingsScreen), findsOneWidget);
    await tester.tap(find.byKey(const Key('gs-sound')));
    await tester.pump();
    expect(fb.settings.value.sound, isTrue);
    await tester.tap(find.byKey(const Key('gs-vibration')));
    await tester.pump();
    expect(fb.settings.value.vibration, isFalse);
    await tester.tap(find.text('Green'));
    await tester.pump();
    expect(fb.settings.value.table, TableColour.green);
    await tester.ensureVisible(find.byKey(const Key('gs-reset')));
    await tester.tap(find.byKey(const Key('gs-reset')));
    await tester.pump();
    expect(fb.settings.value, const GameSettings());
  });
}
