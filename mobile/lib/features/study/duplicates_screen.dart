import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../../domain/duplicates.dart';
import '../../sync/sync_controller.dart';

/// Finds questions saved twice and questions worded differently but probably the same. Extra copies
/// are archived (never deleted) and their tags and collections move to the one that stays.
class DuplicatesScreen extends ConsumerStatefulWidget {
  const DuplicatesScreen({super.key});
  @override
  ConsumerState<DuplicatesScreen> createState() => _DuplicatesScreenState();
}

class _DuplicatesScreenState extends ConsumerState<DuplicatesScreen> {
  List<DuplicateGroup>? _groups;
  List<SimilarPair> _pairs = [];
  Set<String> _dismissed = {};
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    final repo = ref.read(duplicatesRepositoryProvider);
    final items = await repo.load();
    final dismissed = await repo.dismissed();
    if (!mounted) return;
    setState(() {
      _groups = findDuplicateGroups(items);
      _pairs = possibleDuplicates(items);
      _dismissed = dismissed;
    });
  }

  Future<void> _merge(DuplicateGroup g) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    final n = await ref.read(duplicatesRepositoryProvider).merge(g);
    ref.read(syncControllerProvider.notifier).kick();
    await _scan();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = 'Archived $n extra cop${n == 1 ? 'y' : 'ies'}. You can restore them from Study, Archived.';
    });
  }

  Future<void> _dismiss(SimilarPair p) async {
    final key = pairKey(p.a.id, p.b.id);
    await ref.read(duplicatesRepositoryProvider).dismiss(key);
    if (mounted) setState(() => _dismissed = {..._dismissed, key});
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final groups = _groups;
    final open = [for (final p in _pairs) if (!_dismissed.contains(pairKey(p.a.id, p.b.id))) p];
    return Scaffold(
      appBar: AppBar(title: const Text('Find duplicates')),
      body: groups == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              if (_message != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_message!, key: const Key('dup-message'))),
              if (groups.isEmpty && open.isEmpty) const Text('No duplicates found. Every question is different.', key: Key('dup-none')),
              if (groups.isNotEmpty) ...[
                Text('Exact copies', style: text.titleMedium),
                const SizedBox(height: 4),
                const Text('These questions are saved more than once. The oldest copy stays. The others are archived, so you can restore them later, and their tags and collections move to the copy that stays.'),
                for (final g in groups)
                  Card(
                    key: ValueKey('dup-group-${g.keep.id}'),
                    margin: const EdgeInsets.only(top: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(g.keep.stem, maxLines: 3, overflow: TextOverflow.ellipsis, style: text.titleSmall),
                        const SizedBox(height: 4),
                        Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          Text('${g.extras.length} extra cop${g.extras.length == 1 ? 'y' : 'ies'}'),
                          OutlinedButton(
                            key: ValueKey('dup-keep-${g.keep.id}'),
                            onPressed: _busy ? null : () => _merge(g),
                            child: const Text('Keep one'),
                          ),
                        ]),
                      ]),
                    ),
                  ),
                const SizedBox(height: 16),
              ],
              if (open.isNotEmpty) ...[
                Text('Possible duplicates (${open.length})', style: text.titleMedium),
                const SizedBox(height: 4),
                const Text('Worded differently but probably the same question. Questions that differ by a "not" or a number are never listed. Nothing changes until you choose.'),
                for (final p in open.take(50))
                  Card(
                    key: ValueKey('dup-pair-${pairKey(p.a.id, p.b.id)}'),
                    margin: const EdgeInsets.only(top: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Builder(builder: (_) {
                        final g = pairToGroup(p.a, p.b);
                        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${(p.match.score * 100).round()}% alike. ${p.match.why}', style: text.bodySmall),
                          const SizedBox(height: 6),
                          Text.rich(TextSpan(children: [
                            const TextSpan(text: 'Older: ', style: TextStyle(fontWeight: FontWeight.w700)),
                            TextSpan(text: g.keep.stem),
                          ])),
                          const SizedBox(height: 4),
                          Text.rich(TextSpan(children: [
                            const TextSpan(text: 'Newer: ', style: TextStyle(fontWeight: FontWeight.w700)),
                            TextSpan(text: g.extras.first.stem),
                          ])),
                          const SizedBox(height: 8),
                          Wrap(spacing: 8, runSpacing: 4, alignment: WrapAlignment.end, children: [
                            TextButton(
                              key: ValueKey('dup-dismiss-${pairKey(p.a.id, p.b.id)}'),
                              onPressed: _busy ? null : () => _dismiss(p),
                              child: const Text('Not a duplicate'),
                            ),
                            OutlinedButton(
                              key: ValueKey('dup-merge-${pairKey(p.a.id, p.b.id)}'),
                              onPressed: _busy ? null : () => _merge(g),
                              child: const Text('Keep the older one'),
                            ),
                          ]),
                        ]);
                      }),
                    ),
                  ),
                if (open.length > 50) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Showing the 50 closest matches. Handle these and come back for the rest.', style: text.bodySmall)),
              ],
            ]),
    );
  }
}
