import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/settings.dart';
import '../../app/theme.dart';

/// Theme and light/dark choice, saved on this phone only (same four themes as the website).
class AppearanceSection extends ConsumerWidget {
  const AppearanceSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appearanceProvider);
    final notifier = ref.read(appearanceProvider.notifier);
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Appearance', style: text.titleMedium),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final t in LearivoTheme.values)
          _ThemeCard(theme: t, brightness: dark, selected: t == state.theme, onTap: () => notifier.setTheme(t)),
      ]),
      const SizedBox(height: 12),
      SegmentedButton<ThemeMode>(
        key: const Key('mode-picker'),
        showSelectedIcon: false,
        segments: [
          for (final m in ThemeMode.values)
            ButtonSegment(
              value: m,
              label: Text(switch (m) { ThemeMode.system => 'System', ThemeMode.light => 'Light', ThemeMode.dark => 'Dark' }),
              enabled: state.theme.hasBothModes || m != ThemeMode.light,
            ),
        ],
        selected: {state.theme.hasBothModes ? state.mode : ThemeMode.dark},
        onSelectionChanged: state.theme.hasBothModes ? (s) => notifier.setMode(s.first) : null,
      ),
      if (!state.theme.hasBothModes)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('${state.theme.label} is always dark.', style: text.bodySmall),
        ),
    ]);
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({required this.theme, required this.brightness, required this.selected, required this.onTap});
  final LearivoTheme theme;
  final Brightness brightness;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final k = tokensFor(theme, brightness);
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: '${theme.label} theme',
      child: InkWell(
        key: Key('theme-${theme.name}'),
        borderRadius: BorderRadius.circular(k.radiusCard),
        onTap: onTap,
        child: Container(
          width: 92,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: k.bg,
            borderRadius: BorderRadius.circular(k.radiusCard),
            border: Border.all(color: selected ? scheme.primary : k.borderStrong, width: selected ? 2 : 1),
          ),
          child: Column(children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (final c in [k.accent, k.chart2, k.chart3])
                Container(width: 14, height: 14, margin: const EdgeInsets.symmetric(horizontal: 2), decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
            ]),
            const SizedBox(height: 8),
            Container(height: 10, decoration: BoxDecoration(color: k.surface2, borderRadius: BorderRadius.circular(k.radiusControl))),
            const SizedBox(height: 8),
            Text(theme.label, style: TextStyle(color: k.text, fontFamily: k.fontBody, fontWeight: FontWeight.w600, fontSize: 12)),
          ]),
        ),
      ),
    );
  }
}
