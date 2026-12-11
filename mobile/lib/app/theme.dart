import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import 'theme_tokens.g.dart';

export 'theme_tokens.g.dart' show ThemeTokens, themeModes, themeTokens;

/// The four Learivo themes, matching the web app: default, forest, space, amoled.
enum LearivoTheme { defaultTheme, forest, space, amoled }

extension LearivoThemeLabel on LearivoTheme {
  String get label => switch (this) {
        LearivoTheme.defaultTheme => 'Default',
        LearivoTheme.forest => 'Forest',
        LearivoTheme.space => 'Space',
        LearivoTheme.amoled => 'AMOLED',
      };

  /// True when the theme has both a light and a dark look (Space and AMOLED are dark only, like the website).
  bool get hasBothModes => themeModes[this]!.length > 1;
}

/// The mode a theme really uses: the asked one if the theme has it, otherwise the theme's own.
Brightness resolveBrightness(LearivoTheme theme, Brightness requested) {
  final modes = themeModes[theme]!;
  return modes.contains(requested) ? requested : modes.first;
}

ThemeTokens tokensFor(LearivoTheme theme, Brightness requested) => themeTokens[theme]![resolveBrightness(theme, requested)]!;

/// Carries the website tokens inside ThemeData, so any widget can read them with `context.tokens`.
class LearivoTokens extends ThemeExtension<LearivoTokens> {
  const LearivoTokens(this.theme, this.brightness, this.tokens);
  final LearivoTheme theme;
  final Brightness brightness;
  final ThemeTokens tokens;

  @override
  LearivoTokens copyWith() => this;

  @override
  LearivoTokens lerp(ThemeExtension<LearivoTokens>? other, double t) => t < 0.5 || other is! LearivoTokens ? this : other;
}

extension LearivoContext on BuildContext {
  LearivoTokens get look =>
      Theme.of(this).extension<LearivoTokens>() ??
      LearivoTokens(LearivoTheme.defaultTheme, Brightness.light, tokensFor(LearivoTheme.defaultTheme, Brightness.light));
  ThemeTokens get tokens => look.tokens;
}

Color _on(Color c) => ThemeData.estimateBrightnessForColor(c) == Brightness.dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;

ThemeData buildTheme(LearivoTheme theme, Brightness requested) {
  final b = resolveBrightness(theme, requested);
  final k = themeTokens[theme]![b]!;
  final scheme = ColorScheme(
    brightness: b,
    primary: k.accent,
    onPrimary: k.accentContrast,
    primaryContainer: _mix(k.surface1, k.accent, 0.18),
    onPrimaryContainer: k.text,
    secondary: k.chart2,
    onSecondary: _on(k.chart2),
    secondaryContainer: _mix(k.surface1, k.chart2, 0.18),
    onSecondaryContainer: k.text,
    tertiary: k.chart3,
    onTertiary: _on(k.chart3),
    tertiaryContainer: _mix(k.surface1, k.chart3, 0.18),
    onTertiaryContainer: k.text,
    error: k.danger,
    onError: _on(k.danger),
    errorContainer: _mix(k.surface1, k.danger, 0.2),
    onErrorContainer: k.text,
    surface: k.bg,
    onSurface: k.text,
    onSurfaceVariant: k.textMuted,
    outline: k.borderStrong,
    outlineVariant: k.border,
    shadow: const Color(0xFF000000),
    scrim: const Color(0xFF000000),
    inverseSurface: k.text,
    onInverseSurface: k.bg,
    inversePrimary: k.accent,
    surfaceTint: const Color(0x00000000),
    surfaceContainerLowest: k.bg,
    surfaceContainerLow: k.surface1,
    surfaceContainer: k.surface1,
    surfaceContainerHigh: k.surface2,
    surfaceContainerHighest: k.surface3,
  );

  final base = ThemeData(brightness: b, useMaterial3: true).textTheme.apply(fontFamily: k.fontBody, bodyColor: k.text, displayColor: k.text);
  TextStyle? head(TextStyle? s, [FontWeight w = FontWeight.w600]) => s?.copyWith(fontFamily: k.fontHeading, fontWeight: w);
  final text = base.copyWith(
    displayLarge: head(base.displayLarge),
    displayMedium: head(base.displayMedium),
    displaySmall: head(base.displaySmall),
    headlineLarge: head(base.headlineLarge),
    headlineMedium: head(base.headlineMedium),
    headlineSmall: head(base.headlineSmall),
    titleLarge: head(base.titleLarge),
    titleMedium: base.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    labelLarge: base.labelLarge?.copyWith(fontWeight: FontWeight.w600),
  );

  final control = RoundedRectangleBorder(borderRadius: BorderRadius.circular(k.radiusControl));
  final card = BorderRadius.circular(k.radiusCard);
  OutlineInputBorder field(Color c, double w) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(k.radiusControl), borderSide: BorderSide(color: c, width: w));

  return ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    textTheme: text,
    scaffoldBackgroundColor: k.bg,
    visualDensity: VisualDensity.standard,
    extensions: [LearivoTokens(theme, b, k)],
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
    }),
    appBarTheme: AppBarTheme(
      systemOverlayStyle: b == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      backgroundColor: const Color(0x00000000),
      surfaceTintColor: const Color(0x00000000),
      scrolledUnderElevation: 0,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(color: k.text),
    ),
    cardTheme: CardThemeData(
      color: k.surface1,
      surfaceTintColor: const Color(0x00000000),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: card, side: BorderSide(color: k.border)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: field(k.borderStrong, 1),
      enabledBorder: field(k.borderStrong, 1),
      focusedBorder: field(k.focus, 2),
      errorBorder: field(k.danger, 1),
      focusedErrorBorder: field(k.danger, 2),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(shape: control)),
    elevatedButtonTheme: ElevatedButtonThemeData(style: ElevatedButton.styleFrom(shape: control)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(shape: control, side: BorderSide(color: k.borderStrong))),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(shape: control)),
    chipTheme: ChipThemeData(shape: control, side: BorderSide(color: k.border), backgroundColor: k.surface1, selectedColor: scheme.primaryContainer),
    dialogTheme: DialogThemeData(backgroundColor: k.surface1, surfaceTintColor: const Color(0x00000000), shape: RoundedRectangleBorder(borderRadius: card)),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: k.surface1,
      surfaceTintColor: const Color(0x00000000),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(k.radiusCard))),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: k.surface1,
      surfaceTintColor: const Color(0x00000000),
      indicatorColor: scheme.primaryContainer,
      labelTextStyle: WidgetStatePropertyAll(text.labelMedium?.copyWith(fontWeight: FontWeight.w600)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      elevation: 1,
      focusElevation: 1,
      hoverElevation: 2,
      highlightElevation: 2,
      backgroundColor: scheme.primaryContainer,
      foregroundColor: k.text,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(k.radiusCard)),
    ),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: control),
    dividerTheme: DividerThemeData(color: k.border, space: 1),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      strokeCap: k.ringRound ? StrokeCap.round : StrokeCap.butt,
      circularTrackColor: k.surface3,
      linearTrackColor: k.surface3,
    ),
  );
}
