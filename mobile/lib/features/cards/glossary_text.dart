import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../../domain/cards.dart';
import '../../sync/sync_controller.dart';

/// Text that underlines the student's glossary terms; tap one to read its meaning.
/// Plain text while there are no terms.
class GlossaryText extends ConsumerStatefulWidget {
  const GlossaryText(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;
  @override
  ConsumerState<GlossaryText> createState() => _GlossaryTextState();
}

class _GlossaryTextState extends ConsumerState<GlossaryText> {
  List<Term> _terms = const [];
  final _taps = <TapGestureRecognizer>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await ref.read(cardsRepositoryProvider).terms();
    if (mounted) setState(() => _terms = list);
  }

  @override
  void dispose() {
    for (final t in _taps) {
      t.dispose();
    }
    super.dispose();
  }

  void _show(Term t) {
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t.term),
        content: SingleChildScrollView(child: Text(t.definition)),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(syncControllerProvider.select((s) => s.generation), (_, _) => _load());
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
    final pieces = splitByTerms(widget.text, _terms);
    if (pieces.length == 1 && pieces.first.term == null) return Text(widget.text, style: widget.style);
    final link = Theme.of(context).colorScheme.primary;
    return Text.rich(TextSpan(style: widget.style, children: [
      for (final p in pieces)
        if (p.term == null)
          TextSpan(text: p.text)
        else
          TextSpan(
            text: p.text,
            style: TextStyle(decoration: TextDecoration.underline, decorationStyle: TextDecorationStyle.dotted, color: link),
            recognizer: (TapGestureRecognizer()..onTap = () => _show(p.term!)),
          ),
    ]));
  }
}
