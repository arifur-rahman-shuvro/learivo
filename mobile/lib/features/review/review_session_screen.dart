import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../data/review_repository.dart';
import '../../domain/scheduler.dart';
import '../cards/glossary_text.dart';

String correctAnswerText(Map<String, dynamic> answer) {
  if (answer['options'] is List) {
    return [for (final o in answer['options'] as List) '${(o as Map)['correct'] == true ? '[correct] ' : ''}${o['text']}'].join('\n');
  }
  return [for (final b in answer['blanks'] as List) ((b as Map)['accepted'] as List).join(' / ')].join('\n');
}

/// Goes through the cards that are due. Rate each one after looking at the answer.
class ReviewSessionScreen extends ConsumerStatefulWidget {
  const ReviewSessionScreen({super.key});
  @override
  ConsumerState<ReviewSessionScreen> createState() => _ReviewSessionScreenState();
}

class _ReviewSessionScreenState extends ConsumerState<ReviewSessionScreen> {
  List<ReviewCard> _queue = [];
  Question? _question;
  bool _shown = false;
  bool _loading = true;
  int _done = 0;

  @override
  void initState() {
    super.initState();
    _begin();
  }

  Future<void> _begin() async {
    _queue = await ref.read(reviewRepositoryProvider).due();
    await _next(first: true);
  }

  Future<void> _next({bool first = false}) async {
    if (!first && _queue.isNotEmpty) _queue = _queue.sublist(1);
    final questions = ref.read(questionsRepositoryProvider);
    // A card whose question no longer exists is skipped.
    while (_queue.isNotEmpty) {
      final q = await questions.get(_queue.first.questionId);
      if (q != null) {
        if (!mounted) return;
        setState(() {
          _question = q;
          _shown = false;
          _loading = false;
        });
        return;
      }
      _queue = _queue.sublist(1);
    }
    if (!mounted) return;
    setState(() {
      _question = null;
      _loading = false;
    });
  }

  Future<void> _rate(int rating) async {
    await ref.read(reviewRepositoryProvider).rate(_question!.id, rating);
    _done++;
    await _next();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final q = _question;
    if (q == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Review')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(_done == 0 ? 'Nothing is due.' : 'All caught up. You reviewed $_done.',
                  style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done')),
            ]),
          ),
        ),
      );
    }
    final repo = ref.read(reviewRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: Text('${_queue.length} left')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(q.stem, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 16),
        if (_shown) ...[
          Text(correctAnswerText(Map<String, dynamic>.from(jsonDecode(q.answerSpec) as Map))),
          if ((q.explanation ?? '').isNotEmpty) ...[const SizedBox(height: 12), GlossaryText(q.explanation!)],
        ],
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: _shown
              ? FutureBuilder<ReviewCard?>(
                  future: repo.card(q.id),
                  builder: (context, snap) {
                    final row = snap.data;
                    final now = DateTime.now().toUtc();
                    final p = row == null ? null : preview(cardFromRow(row, now), now);
                    String label(String name, int k) => p == null ? name : '$name\n${describeInterval(p[k]!)}';
                    return Row(children: [
                      for (final e in const [('Again', 1), ('Hard', 2), ('Good', 3), ('Easy', 4)])
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: FilledButton.tonal(
                              key: ValueKey('rate-${e.$2}'),
                              onPressed: () => _rate(e.$2),
                              child: Text(label(e.$1, e.$2), textAlign: TextAlign.center),
                            ),
                          ),
                        ),
                    ]);
                  },
                )
              : FilledButton(onPressed: () => setState(() => _shown = true), child: const Text('Show answer')),
        ),
      ),
    );
  }
}
