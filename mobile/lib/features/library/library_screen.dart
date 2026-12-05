import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../sync/sync_controller.dart';

/// Manage subjects, tags and collections.
class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Organise'),
          bottom: const TabBar(tabs: [Tab(text: 'Subjects'), Tab(text: 'Tags'), Tab(text: 'Collections')]),
        ),
        body: const TabBarView(children: [_SubjectsTab(), _TagsTab(), _CollectionsTab()]),
      ),
    );
  }
}

Future<String?> askName(BuildContext context, String title, {String initial = '', String label = 'Name'}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(controller: c, autofocus: true, decoration: InputDecoration(labelText: label)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Save')),
      ],
    ),
  ).whenComplete(c.dispose);
}

Future<bool> confirm(BuildContext context, String title, String body) async =>
    (await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    )) ==
    true;

/// Runs a change, shows the rule that was broken if there is one, then syncs.
Future<void> _run(BuildContext context, WidgetRef ref, Future<void> Function() change) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await change();
    ref.read(syncControllerProvider.notifier).kick();
  } on ArgumentError catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('${e.message}')));
  }
}

class _SubjectsTab extends ConsumerStatefulWidget {
  const _SubjectsTab();
  @override
  ConsumerState<_SubjectsTab> createState() => _SubjectsTabState();
}

class _SubjectsTabState extends ConsumerState<_SubjectsTab> {
  List<TaxonomyNode> _nodes = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final nodes = await ref.read(structureRepositoryProvider).nodes();
    if (mounted) setState(() => _nodes = nodes);
  }

  Future<void> _add(String? parent) async {
    final name = await askName(context, parent == null ? 'New subject' : 'New item below');
    if (name == null || !mounted) return;
    await _run(context, ref, () => ref.read(structureRepositoryProvider).addNode(parent, name));
    await _load();
  }

  List<Widget> _tree(String? parent, int depth) {
    final out = <Widget>[];
    for (final n in _nodes.where((n) => n.parentId == parent)) {
      out.add(ListTile(
        key: ValueKey('node-${n.id}'),
        contentPadding: EdgeInsets.only(left: 16.0 + depth * 20, right: 8),
        title: Text(n.name),
        subtitle: Text(n.kind),
        trailing: PopupMenuButton<String>(
          onSelected: (v) async {
            final repo = ref.read(structureRepositoryProvider);
            if (v == 'add') {
              await _add(n.id);
            } else if (v == 'rename') {
              final name = await askName(context, 'Rename', initial: n.name);
              if (name == null || !mounted) return;
              await _run(context, ref, () => repo.renameNode(n.id, name));
            } else if (v == 'delete') {
              final ok = await confirm(context, 'Delete "${n.name}"?',
                  'Everything below it is removed too. Questions stay and become unclassified.');
              if (!ok || !mounted) return;
              await _run(context, ref, () => repo.deleteNode(n.id));
            }
            await _load();
          },
          itemBuilder: (_) => [
            if (n.kind != 'subtopic') const PopupMenuItem(value: 'add', child: Text('Add item below')),
            const PopupMenuItem(value: 'rename', child: Text('Rename')),
            const PopupMenuItem(value: 'delete', child: Text('Delete')),
          ],
        ),
      ));
      out.addAll(_tree(n.id, depth + 1));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(syncControllerProvider.select((s) => s.generation), (_, _) => _load());
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(null),
        icon: const Icon(Icons.add),
        label: const Text('New subject'),
      ),
      body: _nodes.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('No subjects yet. Add a subject, then chapters and topics below it.', textAlign: TextAlign.center),
              ),
            )
          : ListView(padding: const EdgeInsets.only(bottom: 96), children: _tree(null, 0)),
    );
  }
}

class _TagsTab extends ConsumerStatefulWidget {
  const _TagsTab();
  @override
  ConsumerState<_TagsTab> createState() => _TagsTabState();
}

class _TagsTabState extends ConsumerState<_TagsTab> {
  List<({Tag tag, int count})> _tags = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final t = await ref.read(structureRepositoryProvider).tags();
    if (mounted) setState(() => _tags = t);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(syncControllerProvider.select((s) => s.generation), (_, _) => _load());
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final name = await askName(context, 'New tag');
          if (name == null || !mounted) return;
          await _run(context, ref, () => ref.read(structureRepositoryProvider).addTag(name));
          await _load();
        },
        icon: const Icon(Icons.add),
        label: const Text('New tag'),
      ),
      body: _tags.isEmpty
          ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('No tags yet.')))
          : ListView(padding: const EdgeInsets.only(bottom: 96), children: [
              for (final t in _tags)
                ListTile(
                  key: ValueKey('tag-${t.tag.id}'),
                  title: Text(t.tag.name),
                  subtitle: Text('${t.count} question${t.count == 1 ? '' : 's'}'),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) async {
                      final repo = ref.read(structureRepositoryProvider);
                      if (v == 'rename') {
                        final name = await askName(context, 'Rename tag', initial: t.tag.name);
                        if (name == null || !mounted) return;
                        await _run(context, ref, () => repo.renameTag(t.tag.id, name));
                      } else {
                        final ok = await confirm(context, 'Delete "${t.tag.name}"?', 'It is removed from every question.');
                        if (!ok || !mounted) return;
                        await _run(context, ref, () => repo.deleteTag(t.tag.id));
                      }
                      await _load();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'rename', child: Text('Rename')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                ),
            ]),
    );
  }
}

class _CollectionsTab extends ConsumerStatefulWidget {
  const _CollectionsTab();
  @override
  ConsumerState<_CollectionsTab> createState() => _CollectionsTabState();
}

class _CollectionsTabState extends ConsumerState<_CollectionsTab> {
  List<({Collection collection, int count})> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = await ref.read(structureRepositoryProvider).collections();
    if (mounted) setState(() => _items = c);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(syncControllerProvider.select((s) => s.generation), (_, _) => _load());
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final name = await askName(context, 'New collection');
          if (name == null || !mounted) return;
          await _run(context, ref, () => ref.read(structureRepositoryProvider).addCollection(name));
          await _load();
        },
        icon: const Icon(Icons.add),
        label: const Text('New collection'),
      ),
      body: _items.isEmpty
          ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('No collections yet.')))
          : ListView(padding: const EdgeInsets.only(bottom: 96), children: [
              for (final c in _items)
                ListTile(
                  key: ValueKey('coll-${c.collection.id}'),
                  title: Text(c.collection.name),
                  subtitle: Text('${c.count} question${c.count == 1 ? '' : 's'}'),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) async {
                      final repo = ref.read(structureRepositoryProvider);
                      if (v == 'rename') {
                        final name = await askName(context, 'Rename collection', initial: c.collection.name);
                        if (name == null || !mounted) return;
                        await _run(context, ref, () => repo.renameCollection(c.collection.id, name));
                      } else {
                        final ok = await confirm(context, 'Delete "${c.collection.name}"?', 'The questions stay in your bank.');
                        if (!ok || !mounted) return;
                        await _run(context, ref, () => repo.deleteCollection(c.collection.id));
                      }
                      await _load();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'rename', child: Text('Rename')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                ),
            ]),
    );
  }
}
