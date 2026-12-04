import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/attempts_repository.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../domain/grading.dart';
import 'player_screen.dart';
import 'results_screen.dart';

class PracticeScreen extends ConsumerStatefulWidget {
  const PracticeScreen({super.key});
  @override
  ConsumerState<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends ConsumerState<PracticeScreen> {
  int _count = 10;
  int? _difficulty;
  bool _instant = true;
  bool _shuffle = false;
  String? _message;
  Attempt? _resume;
  List<Attempt> _recent = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(attemptsRepositoryProvider);
    final resume = await repo.inProgress();
    final recent = await repo.recent(limit: 5);
    if (!mounted) return;
    setState(() {
      _resume = resume;
      _recent = recent;
    });
  }

  Future<void> _start() async {
    final repo = ref.read(attemptsRepositoryProvider);
    final id = await repo.start(
      PracticeSetup(count: _count, difficulty: _difficulty, instantFeedback: _instant, shuffleOptions: _shuffle),
    );
    if (id == null) {
      setState(() => _message = 'No questions match. Add questions in Study, or change the difficulty.');
      return;
    }
    setState(() => _message = null);
    await _open(id);
  }

  Future<void> _open(String id) async {
    await Navigator.of(context, rootNavigator: true)
        .push<void>(MaterialPageRoute(builder: (_) => PlayerScreen(attemptId: id)));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Practice')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_resume != null)
            Card(
              child: ListTile(
                title: const Text('Resume your session'),
                subtitle: Text('${_resume!.questionCount} questions'),
                trailing: const Icon(Icons.play_arrow),
                onTap: () => _open(_resume!.id),
              ),
            ),
          const SizedBox(height: 8),
          Text('How many questions', style: text.titleSmall),
          Wrap(spacing: 8, children: [
            for (final n in const [5, 10, 20, 50])
              ChoiceChip(label: Text('$n'), selected: _count == n, onSelected: (_) => setState(() => _count = n)),
          ]),
          const SizedBox(height: 16),
          Text('Difficulty', style: text.titleSmall),
          Wrap(spacing: 8, children: [
            ChoiceChip(label: const Text('Any'), selected: _difficulty == null, onSelected: (_) => setState(() => _difficulty = null)),
            for (var d = 1; d <= 5; d++)
              ChoiceChip(label: Text('$d'), selected: _difficulty == d, onSelected: (_) => setState(() => _difficulty = d)),
          ]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Show the answer after each question'),
            value: _instant,
            onChanged: (v) => setState(() => _instant = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Shuffle options'),
            value: _shuffle,
            onChanged: (v) => setState(() => _shuffle = v),
          ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(_message!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          const SizedBox(height: 8),
          FilledButton(onPressed: _start, child: const Text('Start practice')),
          if (_recent.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text('Recent sessions', style: text.titleSmall),
            for (final a in _recent)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${formatMarks(a.score)} of ${formatMarks(a.questionCount * a.marksCorrect)}'),
                subtitle: Text('${a.correctCount ?? 0} correct, ${a.wrongCount} wrong, ${a.unansweredCount} skipped'),
                onTap: () async {
                  await Navigator.of(context, rootNavigator: true)
                      .push<void>(MaterialPageRoute(builder: (_) => ResultsScreen(attemptId: a.id)));
                },
              ),
          ],
        ],
      ),
    );
  }
}
