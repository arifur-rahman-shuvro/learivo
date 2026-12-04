import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/attempts_repository.dart';
import '../../data/providers.dart';
import '../../domain/grading.dart';
import 'response_input.dart';
import 'results_screen.dart';

/// Answers a session one question at a time. Every change is saved at once.
class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({super.key, required this.attemptId});
  final String attemptId;
  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  SessionView? _view;
  int _index = 0;
  final _watch = Stopwatch();

  @override
  void initState() {
    super.initState();
    _load(firstOpen: true);
  }

  Future<void> _load({bool firstOpen = false}) async {
    final v = await ref.read(attemptsRepositoryProvider).get(widget.attemptId);
    if (!mounted) return;
    setState(() {
      _view = v;
      if (firstOpen && v != null) {
        final firstOpenIdx = v.items.indexWhere((i) => !i.answered);
        _index = firstOpenIdx < 0 ? 0 : firstOpenIdx;
      }
    });
    _watch
      ..reset()
      ..start();
  }

  Future<void> _saveTime() async {
    final v = _view;
    if (v == null) return;
    final add = _watch.elapsed.inSeconds;
    if (add <= 0) return;
    final item = v.items[_index];
    await ref
        .read(attemptsRepositoryProvider)
        .patchItem(widget.attemptId, item.row.position, seconds: (item.row.seconds ?? 0) + add);
  }

  Future<void> _go(int to) async {
    await _saveTime();
    final v = _view!;
    if (to < 0 || to >= v.items.length) return;
    _index = to;
    await _load();
  }

  Future<void> _answer(Response? r) async {
    final item = _view!.items[_index];
    final repo = ref.read(attemptsRepositoryProvider);
    await repo.patchItem(widget.attemptId, item.row.position, response: r, clearResponse: r == null);
    await _reloadKeepingTimer();
  }

  Future<void> _reloadKeepingTimer() async {
    final v = await ref.read(attemptsRepositoryProvider).get(widget.attemptId);
    if (!mounted) return;
    setState(() => _view = v);
  }

  Future<void> _toggleFlag() async {
    final item = _view!.items[_index];
    await ref.read(attemptsRepositoryProvider).patchItem(widget.attemptId, item.row.position, flagged: !item.row.flagged);
    await _reloadKeepingTimer();
  }

  Future<void> _finish() async {
    final v = _view!;
    final skipped = v.items.where((i) => !i.answered).length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Finish this session?'),
        content: Text(skipped == 0
            ? 'All questions are answered.'
            : '$skipped question${skipped == 1 ? ' is' : 's are'} not answered yet. They count as skipped.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep going')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Finish')),
        ],
      ),
    );
    if (ok != true) return;
    await _saveTime();
    await ref.read(attemptsRepositoryProvider).submit(widget.attemptId);
    if (!mounted) return;
    await Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => ResultsScreen(attemptId: widget.attemptId)));
  }

  Future<void> _palette() async {
    final v = _view!;
    final pick = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (var i = 0; i < v.items.length; i++)
              ChoiceChip(
                label: Text('${i + 1}${v.items[i].row.flagged ? ' ⚑' : ''}'),
                selected: v.items[i].answered,
                onSelected: (_) => Navigator.pop(ctx, i),
              ),
          ]),
        ),
      ),
    );
    if (pick != null) await _go(pick);
  }

  @override
  Widget build(BuildContext context) {
    final v = _view;
    if (v == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final item = v.items[_index];
    final last = _index == v.items.length - 1;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text('Question ${_index + 1} of ${v.items.length}'),
        actions: [
          IconButton(
            tooltip: item.row.flagged ? 'Remove flag' : 'Flag for review',
            icon: Icon(item.row.flagged ? Icons.flag : Icons.flag_outlined),
            onPressed: _toggleFlag,
          ),
          IconButton(tooltip: 'Question list', icon: const Icon(Icons.grid_view), onPressed: _palette),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(item.stem, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          ResponseInput(key: ValueKey(item.row.id), item: item, onChanged: _answer),
          if (v.attempt.instantFeedback && item.answered) _Feedback(item: item, scheme: scheme),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            OutlinedButton(onPressed: _index == 0 ? null : () => _go(_index - 1), child: const Text('Previous')),
            const Spacer(),
            if (last)
              FilledButton(onPressed: _finish, child: const Text('Finish'))
            else
              FilledButton(onPressed: () => _go(_index + 1), child: const Text('Next')),
          ]),
        ),
      ),
    );
  }
}

class _Feedback extends StatelessWidget {
  const _Feedback({required this.item, required this.scheme});
  final SessionItem item;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final v = item.outcome.verdict;
    final (label, color) = switch (v) {
      Verdict.correct => ('Correct', scheme.primary),
      Verdict.partial => ('Partly correct', scheme.tertiary),
      _ => ('Not correct', scheme.error),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w700)),
            if (item.explanation.isNotEmpty) ...[const SizedBox(height: 8), Text(item.explanation)],
          ]),
        ),
      ),
    );
  }
}
