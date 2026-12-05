import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../data/questions_repository.dart';
import '../../domain/question_validation.dart';
import '../../sync/sync_controller.dart';
import '../notes/notes_screen.dart';
import 'conflicts_screen.dart';
import 'question_editor_screen.dart';

/// Question bank: search, list, add, edit, archive, delete. Works fully offline.
class StudyScreen extends ConsumerStatefulWidget {
  const StudyScreen({super.key});
  @override
  ConsumerState<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends ConsumerState<StudyScreen> {
  static const _pageSize = 50;
  final _search = TextEditingController();
  Timer? _debounce;
  List<Question> _items = [];
  int _total = 0;
  bool _loading = true;
  bool _showArchived = false;

  QuestionFilter get _filter => QuestionFilter(query: _search.text, status: _showArchived ? 'archived' : 'active');

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final repo = ref.read(questionsRepositoryProvider);
    final items = await repo.list(_filter, limit: _pageSize);
    final total = await repo.count(_filter);
    if (!mounted) return;
    setState(() {
      _items = items;
      _total = total;
      _loading = false;
    });
  }

  Future<void> _loadMore() async {
    final more = await ref.read(questionsRepositoryProvider).list(_filter, limit: _pageSize, offset: _items.length);
    if (!mounted) return;
    setState(() => _items = [..._items, ...more]);
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), _reload);
  }

  Future<void> _open([String? id]) async {
    await Navigator.of(context, rootNavigator: true)
        .push<bool>(MaterialPageRoute(builder: (_) => QuestionEditorScreen(questionId: id)));
    await _reload();
    ref.read(syncControllerProvider.notifier).kick();
  }

  Future<void> _confirmDelete(Question q) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this question?'),
        content: const Text('It is removed from your bank. Past results keep their own copy.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(questionsRepositoryProvider).delete(q.id);
      await _reload();
      ref.read(syncControllerProvider.notifier).kick();
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final sync = ref.watch(syncControllerProvider);
    ref.listen(syncControllerProvider.select((s) => s.generation), (_, _) => _reload());
    final label = sync.label;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Study'),
        actions: [
          if (label != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ActionChip(
                label: Text(label),
                onPressed: () async {
                  if (sync.conflicts > 0) {
                    await Navigator.of(context, rootNavigator: true)
                        .push<void>(MaterialPageRoute(builder: (_) => const ConflictsScreen()));
                    await _reload();
                  } else {
                    ref.read(syncControllerProvider.notifier).kick();
                  }
                },
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(),
        icon: const Icon(Icons.add),
        label: const Text('Add question'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              controller: _search,
              onChanged: _onSearchChanged,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search questions',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(child: Text('$_total question${_total == 1 ? '' : 's'}', style: text.bodySmall)),
                FilterChip(
                  label: const Text('Archived'),
                  selected: _showArchived,
                  onSelected: (v) {
                    setState(() => _showArchived = v);
                    _reload();
                  },
                ),
              ],
            ),
          ),
          Expanded(child: _body(text)),
        ],
      ),
    );
  }

  Widget _body(TextTheme text) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_items.isEmpty) {
      final searching = _search.text.trim().isNotEmpty;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            searching
                ? 'No questions match your search.'
                : _showArchived
                    ? 'No archived questions.'
                    : 'No questions yet. Tap Add question to write your first one.',
            textAlign: TextAlign.center,
            style: text.bodyLarge,
          ),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 96),
      itemCount: _items.length + (_items.length < _total ? 1 : 0),
      itemBuilder: (context, i) {
        if (i == _items.length) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: OutlinedButton(onPressed: _loadMore, child: const Text('Load more')),
          );
        }
        final q = _items[i];
        return ListTile(
          title: Text(q.stem, maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: Text('${questionTypeLabels[q.qtype] ?? q.qtype}  •  Difficulty ${q.difficulty}'),
          onTap: () => _open(q.id),
          trailing: PopupMenuButton<String>(
            onSelected: (v) async {
              final messenger = ScaffoldMessenger.of(context);
              final repo = ref.read(questionsRepositoryProvider);
              if (v == 'archive') {
                await repo.setArchived(q.id, q.status != 'archived');
                await _reload();
                ref.read(syncControllerProvider.notifier).kick();
              } else if (v == 'delete') {
                await _confirmDelete(q);
              } else if (v == 'review') {
                final added = await ref.read(reviewRepositoryProvider).addCards([q.id]);
                messenger.showSnackBar(
                    SnackBar(content: Text(added == 0 ? 'Already in your review list.' : 'Added to your review list.')));
                ref.read(syncControllerProvider.notifier).kick();
              } else if (v == 'note') {
                await Navigator.of(context, rootNavigator: true).push<void>(
                    MaterialPageRoute(builder: (_) => NoteEditorScreen(questionId: q.id)));
                ref.read(syncControllerProvider.notifier).kick();
              } else if (v == 'bookmark') {
                final review = ref.read(reviewRepositoryProvider);
                final on = !(await review.bookmarks()).contains(q.id);
                await review.setBookmark(q.id, on);
                messenger.showSnackBar(SnackBar(content: Text(on ? 'Bookmarked.' : 'Bookmark removed.')));
                ref.read(syncControllerProvider.notifier).kick();
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'review', child: Text('Add to review')),
              const PopupMenuItem(value: 'bookmark', child: Text('Bookmark')),
              const PopupMenuItem(value: 'note', child: Text('Note')),
              PopupMenuItem(value: 'archive', child: Text(q.status == 'archived' ? 'Restore' : 'Archive')),
              const PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        );
      },
    );
  }
}
