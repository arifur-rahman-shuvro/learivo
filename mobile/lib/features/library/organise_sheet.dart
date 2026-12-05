import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../sync/sync_controller.dart';

/// Where one question belongs: its subject, tags and collections. Changes apply at once.
Future<void> showOrganiseSheet(BuildContext context, String questionId) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _OrganiseSheet(questionId: questionId),
    );

class _OrganiseSheet extends ConsumerStatefulWidget {
  const _OrganiseSheet({required this.questionId});
  final String questionId;
  @override
  ConsumerState<_OrganiseSheet> createState() => _OrganiseSheetState();
}

class _OrganiseSheetState extends ConsumerState<_OrganiseSheet> {
  List<TaxonomyNode> _nodes = [];
  List<({Tag tag, int count})> _tags = [];
  List<({Collection collection, int count})> _colls = [];
  Set<String> _myTags = {}, _myColls = {};
  String? _node;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(structureRepositoryProvider);
    final q = await ref.read(questionsRepositoryProvider).get(widget.questionId);
    final nodes = await repo.nodes();
    final tags = await repo.tags();
    final colls = await repo.collections();
    final mine = await repo.tagIdsFor(widget.questionId);
    final myColls = await repo.collectionIdsFor(widget.questionId);
    if (!mounted) return;
    setState(() {
      _nodes = nodes;
      _tags = tags;
      _colls = colls;
      _myTags = mine;
      _myColls = myColls;
      _node = q?.taxonomyNodeId;
      _ready = true;
    });
  }

  String _path(TaxonomyNode n) {
    final parts = <String>[n.name];
    var cur = n;
    while (cur.parentId != null) {
      final p = _nodes.where((x) => x.id == cur.parentId).firstOrNull;
      if (p == null) break;
      parts.insert(0, p.name);
      cur = p;
    }
    return parts.join(' > ');
  }

  void _done() => ref.read(syncControllerProvider.notifier).kick();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final repo = ref.read(structureRepositoryProvider);
    final paths = [for (final n in _nodes) (n, _path(n))]..sort((a, b) => a.$2.compareTo(b.$2));
    return SafeArea(
      child: !_ready
          ? const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text('Subject', style: text.titleSmall),
                const SizedBox(height: 8),
                if (_nodes.isEmpty)
                  const Text('No subjects yet. Add them from Study > Organise.')
                else
                  DropdownButtonFormField<String?>(
                    key: const ValueKey('node-pick'),
                    initialValue: _node,
                    isExpanded: true,
                    decoration: const InputDecoration(border: OutlineInputBorder()),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('None')),
                      for (final p in paths) DropdownMenuItem<String?>(value: p.$1.id, child: Text(p.$2, overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (v) async {
                      await repo.setQuestionNode(widget.questionId, v);
                      setState(() => _node = v);
                      _done();
                    },
                  ),
                const SizedBox(height: 16),
                Text('Tags', style: text.titleSmall),
                if (_tags.isEmpty) const Text('No tags yet. Add them from Study > Organise.'),
                Wrap(spacing: 8, children: [
                  for (final t in _tags)
                    FilterChip(
                      key: ValueKey('pick-tag-${t.tag.id}'),
                      label: Text(t.tag.name),
                      selected: _myTags.contains(t.tag.id),
                      onSelected: (on) async {
                        await repo.setQuestionTag(widget.questionId, t.tag.id, on);
                        setState(() => on ? _myTags.add(t.tag.id) : _myTags.remove(t.tag.id));
                        _done();
                      },
                    ),
                ]),
                const SizedBox(height: 16),
                Text('Collections', style: text.titleSmall),
                if (_colls.isEmpty) const Text('No collections yet. Add them from Study > Organise.'),
                Wrap(spacing: 8, children: [
                  for (final c in _colls)
                    FilterChip(
                      key: ValueKey('pick-coll-${c.collection.id}'),
                      label: Text(c.collection.name),
                      selected: _myColls.contains(c.collection.id),
                      onSelected: (on) async {
                        await repo.setQuestionCollection(widget.questionId, c.collection.id, on);
                        setState(() => on ? _myColls.add(c.collection.id) : _myColls.remove(c.collection.id));
                        _done();
                      },
                    ),
                ]),
                const SizedBox(height: 8),
              ]),
            ),
    );
  }
}
