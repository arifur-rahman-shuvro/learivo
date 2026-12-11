import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme.dart';

/// Device-local appearance choice (like the web app, theme is not synced).
class AppearanceState {
  const AppearanceState({this.theme = LearivoTheme.defaultTheme, this.mode = ThemeMode.system});
  final LearivoTheme theme;
  final ThemeMode mode;

  AppearanceState copyWith({LearivoTheme? theme, ThemeMode? mode}) =>
      AppearanceState(theme: theme ?? this.theme, mode: mode ?? this.mode);
}

/// Keeps the choice on this phone only.
abstract class AppearanceStore {
  Future<AppearanceState> load();
  Future<void> save(AppearanceState s);
}

class PrefsAppearanceStore implements AppearanceStore {
  static const _theme = 'appearance.theme', _mode = 'appearance.mode';

  @override
  Future<AppearanceState> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final t = LearivoTheme.values.where((e) => e.name == p.getString(_theme));
      final m = ThemeMode.values.where((e) => e.name == p.getString(_mode));
      return AppearanceState(theme: t.isEmpty ? LearivoTheme.defaultTheme : t.first, mode: m.isEmpty ? ThemeMode.system : m.first);
    } catch (_) {
      return const AppearanceState();
    }
  }

  @override
  Future<void> save(AppearanceState s) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_theme, s.theme.name);
      await p.setString(_mode, s.mode.name);
    } catch (_) {}
  }
}

final appearanceStoreProvider = Provider<AppearanceStore>((ref) => PrefsAppearanceStore());

/// The saved choice, read before the first screen so the app never flashes the wrong theme.
final appearanceInitialProvider = Provider<AppearanceState>((ref) => const AppearanceState());

class AppearanceNotifier extends Notifier<AppearanceState> {
  @override
  AppearanceState build() => ref.read(appearanceInitialProvider);

  void setTheme(LearivoTheme theme) => _set(state.copyWith(theme: theme));
  void setMode(ThemeMode mode) => _set(state.copyWith(mode: mode));

  void _set(AppearanceState next) {
    state = next;
    unawaited(ref.read(appearanceStoreProvider).save(next));
  }
}

final appearanceProvider = NotifierProvider<AppearanceNotifier, AppearanceState>(AppearanceNotifier.new);
