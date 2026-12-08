import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/attempts_repository.dart';
import '../../data/providers.dart';
import '../../domain/grading.dart';
import '../../sync/sync_controller.dart';
import '../cards/glossary_text.dart';

String _correctText(SessionItem i) {
  final a = i.answerJson;
  if (a['options'] is List) {
    final opts = a['options'] as List;
    if (i.qtype == QuestionType.trueFalse) {
      return [for (final o in opts) '${(o as Map)['text']}: ${o['correct'] == true ? 'True' : 'False'}'].join('\n');
    }
    return [for (final o in opts) if ((o as Map)['correct'] == true) o['text']].join(', ');
  }
  return [for (final b in a['blanks'] as List) ((b as Map)['accepted'] as List).first].join(', ');
}

String _givenText(SessionItem i) {
  final r = i.response;
  if (r == null) return '(not answered)';
  final opts = (i.answerJson['options'] as List?) ?? const [];
  if (r.choices != null) return [for (final c in r.choices!) (opts[c] as Map)['text']].join(', ');
  if (r.marks != null) {
    return [
      for (var k = 0; k < r.marks!.length; k++)
        '${(opts[k] as Map)['text']}: ${r.marks![k] == null ? '-' : (r.marks![k]! ? 'True' : 'False')}'
    ].join('\n');
  }
  return r.blanks!.join(', ');
}

/// Same four reasons as the web app.
const missReasons = [
  ('careless', 'Careless'),
  ('not_known', 'Did not know'),
  ('mixed_up', 'Mixed up'),
  ('guessed', 'Guessed'),
];

class ResultsScreen extends ConsumerStatefulWidget {
  const ResultsScreen({super.key, required this.attemptId});
  final String attemptId;
  @override
  ConsumerState<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends ConsumerState<ResultsScreen> {
  SessionView? _view;
  bool _added = false;

  Future<void> _addMistakes() async {
    final ids = [
      for (final i in _view!.items)
        if ((i.verdict == Verdict.wrong || i.verdict == Verdict.partial) && i.row.questionId != null) i.row.questionId!
    ];
    await ref.read(reviewRepositoryProvider).addCards(ids);
    ref.read(syncControllerProvider.notifier).kick();
    if (mounted) setState(() => _added = true);
  }

  Future<void> _reload() async {
    final v = await ref.read(attemptsRepositoryProvider).get(widget.attemptId);
    if (mounted) setState(() => _view = v);
  }

  Future<void> _setReason(SessionItem item, String? reason) async {
    await ref.read(attemptsRepositoryProvider).setMistakeReason(widget.attemptId, item.row.position, reason);
    ref.read(syncControllerProvider.notifier).kick();
    await _reload();
  }

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final v = _view;
    if (v == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final a = v.attempt;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final percent = percentOfTotal(a.score, a.questionCount, a.marksCorrect);
    return Scaffold(
      appBar: AppBar(title: const Text('Results')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('${formatMarks(a.score)} of ${formatMarks(a.questionCount * a.marksCorrect)}', style: text.displaySmall),
          Text('${formatMarks(percent)}%', style: text.titleLarge),
          if (a.kind == 'exam') Text(a.title, style: text.bodyMedium),
          if (a.secondsSpent > 0) Text('Time: ${clock(a.secondsSpent)}'),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            Chip(label: Text('${a.correctCount ?? 0} correct')),
            if (a.partialCount > 0) Chip(label: Text('${a.partialCount} partly correct')),
            Chip(label: Text('${a.wrongCount} wrong')),
            Chip(label: Text('${a.unansweredCount} skipped')),
          ]),
          const SizedBox(height: 16),
          for (var i = 0; i < v.items.length; i++) _row(v.items[i], i, scheme),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            if (v.items.any((i) => i.verdict == Verdict.wrong || i.verdict == Verdict.partial))
              Expanded(
                child: OutlinedButton(
                  onPressed: _addMistakes,
                  child: Text(_added ? 'Added to review' : 'Add mistakes to review'),
                ),
              ),
            if (v.items.any((i) => i.verdict == Verdict.wrong || i.verdict == Verdict.partial)) const SizedBox(width: 8),
            Expanded(child: FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done'))),
          ]),
        ),
      ),
    );
  }

  Widget _row(SessionItem item, int i, ColorScheme scheme) {
    final verdict = item.verdict;
    final icon = switch (verdict) {
      Verdict.correct => Icon(Icons.check_circle, color: scheme.primary, semanticLabel: 'Correct'),
      Verdict.partial => Icon(Icons.timelapse, color: scheme.tertiary, semanticLabel: 'Partly correct'),
      Verdict.wrong => Icon(Icons.cancel, color: scheme.error, semanticLabel: 'Wrong'),
      Verdict.unanswered => const Icon(Icons.remove_circle_outline, semanticLabel: 'Not answered'),
    };
    return ExpansionTile(
      key: ValueKey('result-$i'),
      leading: icon,
      title: Text(item.stem, maxLines: 2, overflow: TextOverflow.ellipsis),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Your answer: ${_givenText(item)}'),
        const SizedBox(height: 4),
        Text('Correct answer: ${_correctText(item)}'),
        if (item.explanation.isNotEmpty) ...[const SizedBox(height: 8), GlossaryText(item.explanation)],
        if (verdict == Verdict.wrong || verdict == Verdict.partial) ...[
          const SizedBox(height: 12),
          const Text('Why did you miss it?'),
          Wrap(spacing: 8, children: [
            for (final r in missReasons)
              ChoiceChip(
                label: Text(r.$2),
                selected: item.row.mistakeReason == r.$1,
                onSelected: (on) => _setReason(item, on ? r.$1 : null),
              ),
          ]),
        ],
      ],
    );
  }
}
