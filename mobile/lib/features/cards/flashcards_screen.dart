import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/cards_repository.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../domain/scheduler.dart';
import '../../sync/sync_controller.dart';

/// Your own flashcards: list, search, add, edit, delete, and study the ones that are due.
class FlashcardsScreen extends ConsumerStatefulWidget {
  const FlashcardsScreen({super.key});
  @override
  ConsumerState<FlashcardsScreen> createState() => _FlashcardsScreenState();
}

class _FlashcardsScreenState extends ConsumerState<FlashcardsScreen> {
  List<Flashcard> _cards = [];
  int _due = 0;
  bool _loading = true;
  bool _dueOnly = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(cardsRepositoryProvider);
    final list = await repo.flashcards(query: _query, dueOnly: _dueOnly);
    final due = await repo.dueCount();
    if (!mounted) return;
    setState(() {
      _cards = list;
      _due = due;
      _loading = false;
    });
  }

  Future<void> _edit([Flashcard? c]) async {
    final saved = await showDialog<bool>(context: context, builder: (_) => _CardDialog(card: c));
    if (saved == true) {
      ref.read(syncControllerProvider.notifier).kick();
      await _load();
    }
  }

  Future<void> _study() async {
    await Navigator.of(context, rootNavigator: true)
        .push<void>(MaterialPageRoute(builder: (_) => const FlashcardStudyScreen()));
    ref.read(syncControllerProvider.notifier).kick();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(syncControllerProvider.select((s) => s.generation), (_, _) => _load());
    return Scaffold(
      appBar: AppBar(title: const Text('Flashcards')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _edit,
        icon: const Icon(Icons.add),
        label: const Text('New card'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 96), children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_due == 0 ? 'Nothing due right now' : '$_due card${_due == 1 ? '' : 's'} due',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: _due == 0 ? null : _study, child: const Text('Study due cards')),
                  ]),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                decoration: const InputDecoration(
                    labelText: 'Search cards', prefixIcon: Icon(Icons.search), border: OutlineInputBorder()),
                onChanged: (v) {
                  _query = v;
                  _load();
                },
              ),
              const SizedBox(height: 8),
              Row(children: [
                ChoiceChip(label: const Text('All'), selected: !_dueOnly, onSelected: (_) => setState(() { _dueOnly = false; _load(); })),
                const SizedBox(width: 8),
                ChoiceChip(label: const Text('Due'), selected: _dueOnly, onSelected: (_) => setState(() { _dueOnly = true; _load(); })),
              ]),
              const SizedBox(height: 8),
              if (_cards.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(_query.isNotEmpty || _dueOnly
                      ? 'No cards match.'
                      : 'No flashcards yet. Tap New card to write your first one.'),
                ),
              for (final c in _cards)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(c.front, maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text(c.back, maxLines: 2, overflow: TextOverflow.ellipsis),
                  onTap: () => _edit(c),
                ),
            ]),
    );
  }
}

class _CardDialog extends ConsumerStatefulWidget {
  const _CardDialog({this.card});
  final Flashcard? card;
  @override
  ConsumerState<_CardDialog> createState() => _CardDialogState();
}

class _CardDialogState extends ConsumerState<_CardDialog> {
  late final _front = TextEditingController(text: widget.card?.front ?? '');
  late final _back = TextEditingController(text: widget.card?.back ?? '');
  String? _error;

  Future<void> _save() async {
    try {
      await ref.read(cardsRepositoryProvider).saveFlashcard(id: widget.card?.id, front: _front.text, back: _back.text);
      if (mounted) Navigator.pop(context, true);
    } on FormatException catch (e) {
      setState(() => _error = e.message);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this card?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(cardsRepositoryProvider).deleteFlashcard(widget.card!.id);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.card == null ? 'New card' : 'Edit card'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: _front, minLines: 2, maxLines: 5, decoration: const InputDecoration(labelText: 'Front', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(
              controller: _back,
              minLines: 2,
              maxLines: 8,
              decoration: InputDecoration(labelText: 'Back', border: const OutlineInputBorder(), errorText: _error)),
        ]),
      ),
      actions: [
        if (widget.card != null) TextButton(onPressed: _delete, child: const Text('Delete')),
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}

/// Goes through the cards that are due, one at a time.
class FlashcardStudyScreen extends ConsumerStatefulWidget {
  const FlashcardStudyScreen({super.key});
  @override
  ConsumerState<FlashcardStudyScreen> createState() => _FlashcardStudyScreenState();
}

class _FlashcardStudyScreenState extends ConsumerState<FlashcardStudyScreen> {
  List<Flashcard> _queue = [];
  int _done = 0;
  bool _shown = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final list = await ref.read(cardsRepositoryProvider).flashcards(dueOnly: true);
    if (!mounted) return;
    setState(() {
      _queue = list;
      _loading = false;
    });
  }

  Future<void> _rate(int rating) async {
    final card = _queue[_done];
    await ref.read(cardsRepositoryProvider).rateFlashcard(card.id, rating);
    if (!mounted) return;
    setState(() {
      _done++;
      _shown = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_done >= _queue.length) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_queue.isEmpty ? 'Nothing is due.' : 'Done. You studied $_done card${_done == 1 ? '' : 's'}.', style: text.headlineSmall),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Back to flashcards')),
          ]),
        ),
      );
    } else {
      final card = _queue[_done];
      final now = DateTime.now().toUtc();
      final labels = preview(flashcardState(card, now), now);
      const names = {1: 'Again', 2: 'Hard', 3: 'Good', 4: 'Easy'};
      body = ListView(padding: const EdgeInsets.all(16), children: [
        Text('Card ${_done + 1} of ${_queue.length}', style: text.labelLarge),
        const SizedBox(height: 12),
        Card(child: Padding(padding: const EdgeInsets.all(20), child: Text(card.front, style: text.titleLarge))),
        const SizedBox(height: 12),
        if (!_shown)
          FilledButton(onPressed: () => setState(() => _shown = true), child: const Text('Show answer'))
        else ...[
          Card(child: Padding(padding: const EdgeInsets.all(20), child: Text(card.back, style: text.bodyLarge))),
          const SizedBox(height: 12),
          Row(children: [
            for (final r in [1, 2, 3, 4])
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: OutlinedButton(
                    onPressed: () => _rate(r),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(names[r]!),
                      Text(describeInterval(labels[r]!), style: text.labelSmall),
                    ]),
                  ),
                ),
              ),
          ]),
        ],
      ]);
    }
    return Scaffold(appBar: AppBar(title: const Text('Study flashcards')), body: body);
  }
}
