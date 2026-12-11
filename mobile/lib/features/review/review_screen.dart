import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../sync/sync_controller.dart';
import '../cards/flashcards_screen.dart';
import '../cards/glossary_screen.dart';
import 'review_session_screen.dart';

/// Review tab: cards due today, bookmarks and mistakes.
class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({super.key});
  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  int _due = 0;
  int _cards = 0;
  List<Question> _bookmarks = [];
  List<Question> _mistakes = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(reviewRepositoryProvider);
    final due = await repo.due();
    final cards = await repo.cardCount();
    final bookmarks = await repo.bookmarkedQuestions();
    final mistakes = await repo.mistakes();
    if (!mounted) return;
    setState(() {
      _due = due.length;
      _cards = cards;
      _bookmarks = bookmarks;
      _mistakes = mistakes;
      _loading = false;
    });
  }

  Future<void> _startReview() async {
    await Navigator.of(context, rootNavigator: true)
        .push<void>(MaterialPageRoute(builder: (_) => const ReviewSessionScreen()));
    ref.read(syncControllerProvider.notifier).kick();
    await _load();
  }

  Future<void> _addAll(List<Question> list) async {
    await ref.read(reviewRepositoryProvider).addCards(list.map((q) => q.id));
    ref.read(syncControllerProvider.notifier).kick();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(syncControllerProvider.select((s) => s.generation), (_, _) => _load());
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Review')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  color: _due > 0 ? Theme.of(context).colorScheme.primaryContainer : null,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_due == 0 ? 'Nothing due right now' : '$_due due now', style: text.headlineSmall),
                      const SizedBox(height: 4),
                      Text(_cards == 0
                          ? 'Add questions to review from Study or from your results.'
                          : '$_cards card${_cards == 1 ? '' : 's'} in your review list.'),
                      const SizedBox(height: 12),
                      FilledButton(onPressed: _due == 0 ? null : _startReview, child: const Text('Start review')),
                    ]),
                  ),
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.style_outlined),
                  title: const Text('Flashcards'),
                  subtitle: const Text('Your own cards, studied on a schedule'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context, rootNavigator: true)
                      .push<void>(MaterialPageRoute(builder: (_) => const FlashcardsScreen())),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.menu_book_outlined),
                  title: const Text('Glossary'),
                  subtitle: const Text('Terms and what they mean'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context, rootNavigator: true)
                      .push<void>(MaterialPageRoute(builder: (_) => const GlossaryScreen())),
                ),
                const SizedBox(height: 8),
                _section('Mistakes', _mistakes, empty: 'No mistakes from finished sessions.', action: 'Add all to review'),
                _section('Bookmarks', _bookmarks, empty: 'No bookmarks yet. Bookmark a question in Study.'),
              ],
            ),
    );
  }

  Widget _section(String title, List<Question> list, {required String empty, String? action}) {
    final text = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text('$title (${list.length})', style: text.titleMedium)),
        if (action != null && list.isNotEmpty) TextButton(onPressed: () => _addAll(list), child: Text(action)),
      ]),
      if (list.isEmpty) Padding(padding: const EdgeInsets.only(bottom: 16), child: Text(empty)),
      for (final q in list) ListTile(contentPadding: EdgeInsets.zero, title: Text(q.stem, maxLines: 2, overflow: TextOverflow.ellipsis)),
      const SizedBox(height: 8),
    ]);
  }
}
