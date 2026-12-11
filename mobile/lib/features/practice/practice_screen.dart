import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/theme.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/attempts_repository.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../sync/sync_controller.dart';
import '../../data/practice_picker.dart';
import '../../domain/grading.dart';
import '../../domain/practice_pick.dart';
import '../../data/exams_repository.dart';
import '../../data/file_gateway.dart';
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
  String? _nodeId, _tagId, _collectionId;
  String _filter = 'all';
  List<({String id, String label})> _subjects = [];
  List<Tag> _tags = [];
  List<Collection> _collections = [];
  int? _available;
  SmartPreview? _smart;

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
    final structure = ref.read(structureRepositoryProvider);
    final nodes = await structure.nodes();
    final tags = [for (final t in await structure.tags()) t.tag];
    final collections = [for (final c in await structure.collections()) c.collection];
    final smart = await ref.read(practicePickerProvider).smartPreview();
    if (!mounted) return;
    final byId = {for (final n in nodes) n.id: n};
    String label(TaxonomyNode n) {
      final parts = <String>[];
      TaxonomyNode? cur = n;
      while (cur != null) {
        parts.insert(0, cur.name);
        cur = cur.parentId == null ? null : byId[cur.parentId];
      }
      return parts.join(' › ');
    }

    final subjects = [for (final n in nodes) (id: n.id, label: label(n))]..sort((a, b) => a.label.compareTo(b.label));
    setState(() {
      _resume = resume;
      _recent = recent;
      _saved = saved;
      _subjects = subjects;
      _tags = tags;
      _collections = collections;
      _smart = smart;
      if (_nodeId != null && !byId.containsKey(_nodeId)) _nodeId = null;
      if (_tagId != null && !tags.any((t) => t.id == _tagId)) _tagId = null;
      if (_collectionId != null && !collections.any((c) => c.id == _collectionId)) _collectionId = null;
    });
    await _recount();
  }

  Future<void> _recount() async {
    final n = await ref.read(practicePickerProvider).countAvailable(
        nodeId: _nodeId, tagId: _tagId, collectionId: _collectionId, difficulty: _difficulty, filter: _filter);
    if (mounted) setState(() => _available = n);
  }

  Future<void> _startSmart() async {
    final picked = await ref.read(practicePickerProvider).smartPick();
    if (picked.isEmpty) {
      setState(() => _message = 'No questions yet. Add questions in Study first.');
      return;
    }
    final id = await ref.read(attemptsRepositoryProvider).start(
          const PracticeSetup(count: PracticePicker.smartSize, title: 'Smart mix', shuffleOptions: true),
          picked: picked,
        );
    if (id == null) return;
    setState(() => _message = null);
    await _open(id);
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
      nodeId: _nodeId,
      tagId: _tagId,
      collectionId: _collectionId,
      filter: _filter,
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
      setState(() => _message = 'No questions match. Add questions in Study, or loosen the subject, filter or difficulty.');
      return;
    }
    setState(() => _message = null);
    await _open(id);
  }

  String _smartLine() {
    final p = _smart;
    if (p == null) return 'Due reviews, weak spots, then new questions.';
    final parts = [
      if (p.due > 0) '${p.due} due',
      if (p.weak > 0) '${p.weak} weak',
      if (p.fresh > 0) '${p.fresh} new',
    ];
    final base = parts.isEmpty ? 'Due reviews, weak spots, then new questions.' : parts.join(', ');
    return p.focus ? '$base, leaning to your exam' : base;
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

  /// Shares the exam as a printable page. Open it in Chrome and choose Print, then Save as PDF.
  Future<void> _sharePaper(SavedExam e) async {
    final html = await ref.read(examsRepositoryProvider).paperFor(e, key: true, explanations: true);
    if (html == null) {
      setState(() => _message = 'No questions could be drawn for "${e.title}". Add questions, or change its rules.');
      return;
    }
    final name = '${e.title.replaceAll(RegExp(r'[^\w-]+'), '-')}-paper';
    try {
      await ref.read(fileGatewayProvider).shareText('${name.length > 40 ? name.substring(0, 40) : name}.html', 'text/html', html);
      if (mounted) setState(() => _message = null);
    } catch (_) {
      if (mounted) setState(() => _message = 'Sharing did not work.');
    }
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
              color: Theme.of(context).colorScheme.primaryContainer,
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
          if (!_exam) ...[
            Card(
              color: Theme.of(context).colorScheme.primaryContainer,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(context.tokens.radiusCard),
                side: BorderSide(color: context.tokens.accent.withValues(alpha: 0.5)),
              ),
              child: ListTile(
                key: const Key('smart-mix'),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                leading: Icon(Icons.auto_awesome, color: context.tokens.accent),
                title: const Text('Smart mix'),
                subtitle: Text(_smartLine()),
                trailing: const Icon(Icons.play_arrow),
                onTap: _startSmart,
              ),
            ),
            const SizedBox(height: 16),
          ],
          Text('What to practise', style: text.titleSmall),
          const SizedBox(height: 8),
          DropdownButtonFormField<String?>(
            key: const Key('pick-subject'),
            isExpanded: true,
            initialValue: _nodeId,
            decoration: const InputDecoration(labelText: 'Subject or chapter', border: OutlineInputBorder()),
            items: [
              const DropdownMenuItem(value: null, child: Text('Everything')),
              for (final s in _subjects) DropdownMenuItem(value: s.id, child: Text(s.label, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) {
              setState(() => _nodeId = v);
              _recount();
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            key: const Key('pick-tag'),
            isExpanded: true,
            initialValue: _tagId,
            decoration: const InputDecoration(labelText: 'Tag', border: OutlineInputBorder()),
            items: [
              const DropdownMenuItem(value: null, child: Text('Any tag')),
              for (final t in _tags) DropdownMenuItem(value: t.id, child: Text(t.name, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) {
              setState(() => _tagId = v);
              _recount();
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            key: const Key('pick-collection'),
            isExpanded: true,
            initialValue: _collectionId,
            decoration: const InputDecoration(labelText: 'Collection', border: OutlineInputBorder()),
            items: [
              const DropdownMenuItem(value: null, child: Text('Any collection')),
              for (final c in _collections) DropdownMenuItem(value: c.id, child: Text(c.name, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) {
              setState(() => _collectionId = v);
              _recount();
            },
          ),
          const SizedBox(height: 12),
          Text('Which questions', style: text.titleSmall),
          Wrap(spacing: 8, children: [
            for (final f in practiceFilters)
              ChoiceChip(
                key: Key('filter-${f.$1}'),
                label: Text(f.$2),
                selected: _filter == f.$1,
                onSelected: (_) {
                  setState(() => _filter = f.$1);
                  _recount();
                },
              ),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              key: const Key('available'),
              _available == null ? '' : '$_available question${_available == 1 ? '' : 's'} available',
              style: text.bodySmall,
            ),
          ),
          if (_nodeId == null && _tagId == null && _collectionId == null)
            Text('Your exam subjects get more questions when an exam date is set.', style: text.bodySmall),
          const SizedBox(height: 16),
          Text('How many questions', style: text.titleSmall),
          Wrap(spacing: 8, children: [
            for (final n in const [5, 10, 20, 50])
              ChoiceChip(label: Text('$n'), selected: _count == n, onSelected: (_) => setState(() => _count = n)),
          ]),
          const SizedBox(height: 16),
          Text('Difficulty', style: text.titleSmall),
          Wrap(spacing: 8, children: [
            ChoiceChip(label: const Text('Any'), selected: _difficulty == null, onSelected: (_) {
                setState(() => _difficulty = null);
                _recount();
              }),
            for (var d = 1; d <= 5; d++)
              ChoiceChip(label: Text('$d'), selected: _difficulty == d, onSelected: (_) {
                  setState(() => _difficulty = d);
                  _recount();
                }),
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
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(tooltip: 'Share printable paper for ${e.title}', icon: const Icon(Icons.print_outlined), onPressed: () => _sharePaper(e)),
                IconButton(tooltip: 'Edit ${e.title}', icon: const Icon(Icons.edit_outlined), onPressed: () => _editExam(e)),
              ]),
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
