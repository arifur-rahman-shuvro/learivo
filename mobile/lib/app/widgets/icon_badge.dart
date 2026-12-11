import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// A small rounded tile behind a list icon, tinted with the theme accent.
class IconBadge extends StatelessWidget {
  const IconBadge({super.key, required this.icon});
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final k = context.tokens;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: k.accent.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(k.radiusControl)),
      child: Icon(icon, color: k.accent, size: 22),
    );
  }
}
