import 'package:material_ui/material_ui.dart';

/// The four Learivo themes, matching the web app: default, forest, space, amoled.
enum LearivoTheme { defaultTheme, forest, space, amoled }

extension LearivoThemeLabel on LearivoTheme {
  String get label => switch (this) {
        LearivoTheme.defaultTheme => 'Default',
        LearivoTheme.forest => 'Forest',
        LearivoTheme.space => 'Space',
        LearivoTheme.amoled => 'AMOLED',
      };

  Color get seed => switch (this) {
        LearivoTheme.defaultTheme => const Color(0xFF4F46E5),
        LearivoTheme.forest => const Color(0xFF2F7D4F),
        LearivoTheme.space => const Color(0xFF7C5CFF),
        LearivoTheme.amoled => const Color(0xFF4F46E5),
      };
}

ThemeData buildTheme(LearivoTheme theme, Brightness brightness) {
  var scheme = ColorScheme.fromSeed(seedColor: theme.seed, brightness: brightness);
  final amoledDark = theme == LearivoTheme.amoled && brightness == Brightness.dark;
  if (amoledDark) {
    scheme = scheme.copyWith(
      surface: const Color(0xFF000000),
      surfaceContainerLowest: const Color(0xFF000000),
      surfaceContainerLow: const Color(0xFF0A0A0A),
      surfaceContainer: const Color(0xFF101010),
      surfaceContainerHigh: const Color(0xFF161616),
      surfaceContainerHighest: const Color(0xFF1C1C1C),
    );
  }
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: amoledDark ? const Color(0xFF000000) : null,
    visualDensity: VisualDensity.standard,
  );
}
