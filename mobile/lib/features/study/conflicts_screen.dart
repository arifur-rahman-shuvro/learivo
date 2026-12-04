import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/logging.dart';
import '../../sync/sync_controller.dart';
import '../../sync/sync_engine.dart';

const _labels = {
  'stem': 'Question',
  'answer': 'Answer and options',
  'explanation': 'Explanation',
  'qtype': 'Type',
  'difficulty': 'Difficulty',
  'source': 'Source',
};

String describeField(String key, Object? v) {
  if (v == null || v == '') return '(empty)';
  if (key == 'answer' && v is Map) {
    if (v['options'] is List) {
      return [
        for (final o in v['options'] as List) '${(o as Map)['correct'] == true ? '[correct] ' : ''}${o['text']}'
      ].join('\n');
    }
    if (v['blanks'] is List) {
      final b = v['blanks'] as List;
      return [for (var i = 0; i < b.length; i++) 'Blank ${i + 1}: ${((b[i] as Map)['accepted'] as List).join(' / ')}']
          .join('\n');
    }
  }
  return '$v';
}

/// Lets the student decide edits that clashed with a change made on another device.
class ConflictsScreen extends ConsumerStatefulWidget {
  const ConflictsScreen({super.key});
  @override
  ConsumerState<ConflictsScreen> createState() => _ConflictsScreenState();
}

class _ConflictsScreenState extends ConsumerState<ConflictsScreen> {
  List<SyncConflict> _items = [];
  final Map<String, Map<String, String>> _choices = {};
  String? _message;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await ref.read(syncEngineProvider).conflicts();
    if (!mounted) return;
    setState(() => _items = list);
  }

  Future<void> _resolve(SyncConflict c, {bool keepMine = true}) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await ref.read(syncEngineProvider).resolve(c.id, choices: _choices[c.id], keepMine: keepMine);
      ref.read(syncControllerProvider.notifier).kick();
      await _load();
    } catch (e) {
      errorReporter.report(e);
      if (mounted) setState(() => _message = friendlyError(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Needs your decision')),
      body: _items.isEmpty
          ? const Center(child: Text('Nothing to decide. Everything is in step.'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_message != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_message!)),
                for (final c in _items) _card(c, text),
              ],
            ),
    );
  }

  Widget _card(SyncConflict c, TextTheme text) {
    final title = (c.mine['stem'] as String?) ?? 'Question';
    if (c.kind == 'deleted') {
      return Card(
        margin: const EdgeInsets.only(bottom: 16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: text.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 8),
            const Text('You edited this question, but it was deleted on another device.'),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: [
              FilledButton(onPressed: _busy ? null : () => _resolve(c), child: const Text('Keep my version')),
              OutlinedButton(
                  onPressed: _busy ? null : () => _resolve(c, keepMine: false), child: const Text('Accept the deletion')),
            ]),
          ]),
        ),
      );
    }
    final picks = _choices.putIfAbsent(c.id, () => {for (final k in c.clashes) k: 'mine'});
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: text.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 8),
          const Text('You and another device changed the same part. Choose which to keep.'),
          for (final k in c.clashes) ...[
            const SizedBox(height: 12),
            Text(_labels[k] ?? k, style: text.labelLarge),
            for (final side in const ['mine', 'theirs'])
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(picks[k] == side ? Icons.radio_button_checked : Icons.radio_button_unchecked),
                title: Text(side == 'mine' ? 'Mine' : 'On the other device'),
                subtitle: Text(describeField(k, (side == 'mine' ? c.mine : c.theirs)![k])),
                onTap: () => setState(() => picks[k] = side),
              ),
          ],
          const SizedBox(height: 12),
          FilledButton(onPressed: _busy ? null : () => _resolve(c), child: const Text('Save my choices')),
        ]),
      ),
    );
  }
}
