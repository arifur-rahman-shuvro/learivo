import 'package:material_ui/material_ui.dart';

/// One numbered square in the question palette. Screen readers hear the whole state, not just the number.
class PaletteCell extends StatelessWidget {
  const PaletteCell({super.key, required this.number, required this.answered, required this.flagged, required this.current, required this.onTap});
  final int number;
  final bool answered, flagged, current;
  final VoidCallback onTap;

  static String describe(int number, {required bool answered, required bool flagged, required bool current}) =>
      'Question $number, ${answered ? 'answered' : 'not answered'}${flagged ? ', flagged' : ''}${current ? ', current question' : ''}';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: describe(number, answered: answered, flagged: flagged, current: current),
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: answered ? scheme.primaryContainer : null,
            border: Border.all(color: current ? scheme.primary : scheme.outline, width: current ? 3 : 1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text('$number'),
            if (flagged) const Icon(Icons.flag, size: 14),
          ]),
        ),
      ),
    );
  }
}
