import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Table colour choices for Mini table tennis (like the website's three table colours).
enum TableColour { blue, green, red }

/// What the player chose for the games. Saved on this phone only.
@immutable
class GameSettings {
  const GameSettings({this.sound = false, this.vibration = true, this.sensitivity = defaultSensitivity, this.table = TableColour.blue});
  static const defaultSensitivity = 1.15;
  static const minSensitivity = 0.8;
  static const maxSensitivity = 1.6;

  /// Off by default, like the website. Plays the phone's own click sound.
  final bool sound;
  final bool vibration;

  /// How far the paddle moves for a finger movement (Mini table tennis).
  final double sensitivity;
  final TableColour table;

  GameSettings copyWith({bool? sound, bool? vibration, double? sensitivity, TableColour? table}) => GameSettings(
        sound: sound ?? this.sound,
        vibration: vibration ?? this.vibration,
        sensitivity: (sensitivity ?? this.sensitivity).clamp(minSensitivity, maxSensitivity),
        table: table ?? this.table,
      );

  @override
  bool operator ==(Object other) =>
      other is GameSettings && other.sound == sound && other.vibration == vibration && other.sensitivity == sensitivity && other.table == table;

  @override
  int get hashCode => Object.hash(sound, vibration, sensitivity, table);
}

/// One place for game feedback (click sound, vibration) and the saved game settings.
/// Games call [tap], [point] or [bad]; nothing happens when the player turned the feature off.
class GameFeedback {
  GameFeedback._();
  static final GameFeedback instance = GameFeedback._();

  static const _sound = 'games.sound', _vibration = 'games.vibration', _sens = 'games.sensitivity', _table = 'games.table';

  final ValueNotifier<GameSettings> settings = ValueNotifier(const GameSettings());
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  /// Replaceable in tests.
  @visibleForTesting
  DateTime Function() now = DateTime.now;
  @visibleForTesting
  Future<void> Function() clickSound = () => SystemSound.play(SystemSoundType.click);
  @visibleForTesting
  Future<void> Function(int kind) buzz = (kind) => switch (kind) {
        0 => HapticFeedback.selectionClick(),
        1 => HapticFeedback.lightImpact(),
        _ => HapticFeedback.heavyImpact(),
      };

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final t = TableColour.values.where((e) => e.name == p.getString(_table));
      settings.value = GameSettings(
        sound: p.getBool(_sound) ?? false,
        vibration: p.getBool(_vibration) ?? true,
        sensitivity: (p.getDouble(_sens) ?? GameSettings.defaultSensitivity).clamp(GameSettings.minSensitivity, GameSettings.maxSensitivity),
        table: t.isEmpty ? TableColour.blue : t.first,
      );
    } catch (_) {
      settings.value = const GameSettings();
    }
  }

  Future<void> update(GameSettings next) async {
    settings.value = next;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_sound, next.sound);
      await p.setBool(_vibration, next.vibration);
      await p.setDouble(_sens, next.sensitivity);
      await p.setString(_table, next.table.name);
    } catch (_) {}
  }

  /// A small touch: a tap, a bounce.
  void tap() => _fire(0);

  /// Something good: a point, a goal, a boost.
  void point() => _fire(1);

  /// Something bad: a crash, a miss, a wicket.
  void bad() => _fire(2);

  void _fire(int kind) {
    final s = settings.value;
    if (!s.sound && !s.vibration) return;
    final t = now();
    // Never more than about 8 a second, so a busy game does not buzz non-stop.
    if (t.difference(_last).inMilliseconds < 120) return;
    _last = t;
    if (s.vibration) buzz(kind);
    if (s.sound) clickSound();
  }
}
