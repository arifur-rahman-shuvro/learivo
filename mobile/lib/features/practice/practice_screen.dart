import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/attempts_repository.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../sync/sync_controller.dart';
import '../../domain/grading.dart';
import '../../data/exams_repository.dart';
import 'exam_editor_screen.dart';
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
  bool _exam = false;
  final _title = TextEditingController();
  int? _minutes = 30; // null = no time limit
  double _correctMarks = 1;
  double _wrongMarks = 0;
  String? _message;
  Attempt? _resume;
  List<Attempt> _recent = [];
  List<SavedExam> _saved = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(attemptsRepositoryProvider);
    final resume = await repo.inProgress();
    final recent = await repo.recent(limit: 5);
    final saved = await ref.read(examsRepositoryProvider).exams();
    if (!mounted) return;
    setState(() {
      _resume = resume;
      _recent = recent;
      _saved = saved;
    });
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final repo = ref.read(attemptsRepositoryProvider);
    final setup = PracticeSetup(
      count: _count,
      difficulty: _difficulty,
      instantFeedback: _instant,
      shuffleOptions: _shuffle,
      exam: _exam,
      title: _title.text,
      timeLimitSec: _exam && _minutes != null ? _minutes! * 60 : null,
      marksCorrect: _exam ? _correctMarks : 1,
      marksWrong: _exam ? _wrongMarks : 0,
    );
    final problem = _exam ? validateExamSetup(setup) : null;
    if (problem != null) {
      setState(() => _message = problem);
      return;
    }
    final id = await repo.start(setup);
    if (id == null) {
      setState(() => _message = 'No questions match. Add questions in Study, or change the difficulty.');
      return;
    }
    setState(() => _message = null);
    await _open(id);
  }

  Future<void> _editExam([SavedExam? e]) async {
    final saved = await Navigator.of(context, rootNavigator: true)
        .push<bool>(MaterialPageRoute(builder: (_) => ExamEditorScreen(exam: e)));
    if (saved == true) {
      ref.read(syncControllerProvider.notifier).kick();
      await _load();
    }
  }

  Future<void> _startSaved(SavedExam e) async {
    final id = await ref.read(examsRepositoryProvider).start(e.id);
    if (id == null) {
      setState(() => _message = 'No questions could be drawn for "${e.title}". Add questions, or change its rules.');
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
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Practice')),
              ButtonSegment(value: true, label: Text('Timed exam')),
            ],
            selected: {_exam},
            onSelectionChanged: (v) => setState(() => _exam = v.first),
          ),
          const SizedBox(height: 16),
          if (_exam) ...[
            TextField(
              controller: _title,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'Exam name (optional)', border: OutlineInputBorder()),
            ),
            Text('Time limit', style: text.titleSmall),
            Wrap(spacing: 8, children: [
              for (final m in const [10, 30, 60, 120])
                ChoiceChip(label: Text('$m min'), selected: _minutes == m, onSelected: (_) => setState(() => _minutes = m)),
              ChoiceChip(label: const Text('No limit'), selected: _minutes == null, onSelected: (_) => setState(() => _minutes = null)),
            ]),
            const SizedBox(height: 16),
            Text('Marks for a correct answer', style: text.titleSmall),
            Wrap(spacing: 8, children: [
              for (final m in const [1.0, 2.0, 4.0])
                ChoiceChip(label: Text(formatMarks(m)), selected: _correctMarks == m, onSelected: (_) => setState(() => _correctMarks = m)),
            ]),
            const SizedBox(height: 16),
            Text('Marks taken off for a wrong answer', style: text.titleSmall),
            Wrap(spacing: 8, children: [
              for (final m in const [0.0, 0.25, 0.5, 1.0])
                ChoiceChip(label: Text(formatMarks(m)), selected: _wrongMarks == m, onSelected: (_) => setState(() => _wrongMarks = m)),
            ]),
            const SizedBox(height: 16),
          ],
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
          if (!_exam)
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
          FilledButton(onPressed: _start, child: Text(_exam ? 'Start exam' : 'Start practice')),
          const SizedBox(height: 24),
          Text('Saved exams', style: text.titleSmall),
          if (_saved.isEmpty) const Text('Save an exam with rules, like 20 from Anatomy and 10 from Physiology, and take it again any time.'),
          for (final e in _saved)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(e.title),
              subtitle: Text('${e.total} question${e.total == 1 ? '' : 's'}, ${e.timeLimitSec == null ? 'no time limit' : '${e.timeLimitSec! ~/ 60} min'}'),
              onTap: () => _startSaved(e),
              trailing: IconButton(tooltip: 'Edit ${e.title}', icon: const Icon(Icons.edit_outlined), onPressed: () => _editExam(e)),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(onPressed: () => _editExam(), icon: const Icon(Icons.add), label: const Text('New saved exam')),
          ),
          if (_recent.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text('Recent sessions', style: text.titleSmall),
            for (final a in _recent)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${a.kind == 'exam' ? '${a.title}: ' : ''}${formatMarks(a.score)} of ${formatMarks(a.questionCount * a.marksCorrect)}'),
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
