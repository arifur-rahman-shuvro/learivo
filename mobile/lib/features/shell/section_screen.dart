import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';

/// Placeholder body for a section until its feature phase is built.
class SectionScreen extends StatelessWidget {
  const SectionScreen({super.key, required this.section});
  final Section section;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(section.selectedIcon, size: 48, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 16),
            Text(section.label, style: text.headlineSmall),
            const SizedBox(height: 8),
            Text(section.blurb, style: text.bodyMedium, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
