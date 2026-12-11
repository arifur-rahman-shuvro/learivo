import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/app/settings.dart';
import 'package:learivo/app/theme.dart';
import 'package:material_ui/material_ui.dart';

double _lum(Color c) {
  double f(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
}

double ratio(Color a, Color b) {
  final x = _lum(a), y = _lum(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

class MemoryAppearance implements AppearanceStore {
  AppearanceState? saved;
  @override
  Future<AppearanceState> load() async => saved ?? const AppearanceState();
  @override
  Future<void> save(AppearanceState s) async => saved = s;
}

void main() {
  test('Space and AMOLED are dark only, Default and Forest have both', () {
    expect(resolveBrightness(LearivoTheme.space, Brightness.light), Brightness.dark);
    expect(resolveBrightness(LearivoTheme.amoled, Brightness.light), Brightness.dark);
    expect(resolveBrightness(LearivoTheme.forest, Brightness.light), Brightness.light);
    expect(LearivoTheme.defaultTheme.hasBothModes, isTrue);
    expect(LearivoTheme.space.hasBothModes, isFalse);
  });

  group('colours are readable (same limits as the website tests)', () {
    for (final t in LearivoTheme.values) {
      for (final b in themeTokens[t]!.keys) {
        test('${t.name} ${b.name}', () {
          final k = themeTokens[t]![b]!;
          for (final s in [k.bg, k.surface1, k.surface2, k.surface3]) {
            expect(ratio(k.text, s), greaterThanOrEqualTo(4.5));
            expect(ratio(k.textMuted, s), greaterThanOrEqualTo(4.5));
          }
          expect(ratio(k.accentContrast, k.accent), greaterThanOrEqualTo(4.5));
          expect(ratio(k.accent, k.surface1), greaterThanOrEqualTo(3));
          expect(ratio(k.borderStrong, k.surface1), greaterThanOrEqualTo(3));
          expect(ratio(k.focus, k.surface1), greaterThanOrEqualTo(3));
        });
      }
    }
  });

  test('buildTheme gives every theme a matching scheme and the token extension', () {
    for (final t in LearivoTheme.values) {
      for (final b in Brightness.values) {
        final d = buildTheme(t, b);
        final k = tokensFor(t, b);
        expect(d.colorScheme.primary, k.accent);
        expect(d.scaffoldBackgroundColor, k.bg);
        expect(d.extension<LearivoTokens>()!.theme, t);
        expect(d.brightness, resolveBrightness(t, b));
      }
    }
  });

  test('choice is remembered and loaded first', () async {
    final store = MemoryAppearance();
    final c = ProviderContainer(overrides: [appearanceStoreProvider.overrideWithValue(store)]);
    addTearDown(c.dispose);
    c.read(appearanceProvider.notifier)
      ..setTheme(LearivoTheme.forest)
      ..setMode(ThemeMode.dark);
    await Future<void>.delayed(Duration.zero);
    expect(store.saved!.theme, LearivoTheme.forest);
    expect(store.saved!.mode, ThemeMode.dark);
    final c2 = ProviderContainer(overrides: [appearanceInitialProvider.overrideWithValue(await store.load())]);
    addTearDown(c2.dispose);
    expect(c2.read(appearanceProvider).theme, LearivoTheme.forest);
  });
}
