import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/widgets/empty_state.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../../domain/cards.dart';
import '../../sync/sync_controller.dart';

/// Your glossary: terms and what they mean.
class GlossaryScreen extends ConsumerStatefulWidget {
  const GlossaryScreen({super.key});
  @override
  ConsumerState<GlossaryScreen> createState() => _GlossaryScreenState();
}

class _GlossaryScreenState extends ConsumerState<GlossaryScreen> {
  List<Term> _terms = [];
  bool _loading = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await ref.read(cardsRepositoryProvider).terms(query: _query);
    if (!mounted) return;
    setState(() {
      _terms = list;
      _loading = false;
    });
  }

  Future<void> _edit([Term? t]) async {
    final saved = await showDialog<bool>(context: context, builder: (_) => _TermDialog(term: t));
    if (saved == true) {
      ref.read(syncControllerProvider.notifier).kick();
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(syncControllerProvider.select((s) => s.generation), (_, _) => _load());
    return Scaffold(
      appBar: AppBar(title: const Text('Glossary')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _edit,
        icon: const Icon(Icons.add),
        label: const Text('New term'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 96), children: [
              TextField(
                decoration: const InputDecoration(
                    labelText: 'Search terms', prefixIcon: Icon(Icons.search), border: OutlineInputBorder()),
                onChanged: (v) {
                  _query = v;
                  _load();
                },
              ),
              const SizedBox(height: 8),
              if (_terms.isEmpty)
                EmptyState(
                  art: EmptyArt.terms,
                  message: _query.isNotEmpty ? 'No terms match.' : 'No terms yet. Tap New term to add one.',
                ),
              for (final t in _terms)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t.term),
                  subtitle: Text(t.definition, maxLines: 3, overflow: TextOverflow.ellipsis),
                  onTap: () => _edit(t),
                ),
            ]),
    );
  }
}

class _TermDialog extends ConsumerStatefulWidget {
  const _TermDialog({this.term});
  final Term? term;
  @override
  ConsumerState<_TermDialog> createState() => _TermDialogState();
}

class _TermDialogState extends ConsumerState<_TermDialog> {
  late final _term = TextEditingController(text: widget.term?.term ?? '');
  late final _def = TextEditingController(text: widget.term?.definition ?? '');
  String? _error;

  Future<void> _save() async {
    try {
      await ref.read(cardsRepositoryProvider).saveTerm(id: widget.term?.id, term: _term.text, definition: _def.text);
      if (mounted) Navigator.pop(context, true);
    } on FormatException catch (e) {
      setState(() => _error = e.message);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this term?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(cardsRepositoryProvider).deleteTerm(widget.term!.id);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.term == null ? 'New term' : 'Edit term'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: _term, decoration: const InputDecoration(labelText: 'Term', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(
              controller: _def,
              minLines: 3,
              maxLines: 8,
              decoration: InputDecoration(labelText: 'Meaning', border: const OutlineInputBorder(), errorText: _error)),
        ]),
      ),
      actions: [
        if (widget.term != null) TextButton(onPressed: _delete, child: const Text('Delete')),
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
