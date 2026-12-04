import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Device-local appearance choice (like the web app, theme is not synced).
class AppearanceState {
  const AppearanceState({this.theme = LearivoTheme.defaultTheme, this.mode = ThemeMode.system});
  final LearivoTheme theme;
  final ThemeMode mode;

  AppearanceState copyWith({LearivoTheme? theme, ThemeMode? mode}) =>
      AppearanceState(theme: theme ?? this.theme, mode: mode ?? this.mode);
}

class AppearanceNotifier extends Notifier<AppearanceState> {
  @override
  AppearanceState build() => const AppearanceState();

  void setTheme(LearivoTheme theme) => state = state.copyWith(theme: theme);
  void setMode(ThemeMode mode) => state = state.copyWith(mode: mode);
}

final appearanceProvider =
    NotifierProvider<AppearanceNotifier, AppearanceState>(AppearanceNotifier.new);
