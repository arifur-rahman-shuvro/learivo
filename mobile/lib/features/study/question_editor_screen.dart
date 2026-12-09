import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../../data/questions_repository.dart';
import '../../domain/question_validation.dart';

class _Row {
  _Row(String text, {this.correct = false}) : controller = TextEditingController(text: text);
  final TextEditingController controller;
  bool correct;
}

/// Add or edit one question. Uses the same rules as the web editor (shared fixtures).
class QuestionEditorScreen extends ConsumerStatefulWidget {
  const QuestionEditorScreen({super.key, this.questionId});
  final String? questionId;
  @override
  ConsumerState<QuestionEditorScreen> createState() => _QuestionEditorScreenState();
}

class _QuestionEditorScreenState extends ConsumerState<QuestionEditorScreen> {
  final _stem = TextEditingController();
  final _explanation = TextEditingController();
  String _qtype = 'single_choice';
  int _difficulty = 3;
  final List<_Row> _rows = [_Row(''), _Row('')];
  List<String> _problems = [];
  bool _loading = true;
  bool _saving = false;
  Timer? _checkTimer;
  bool _exact = false;
  ({String stem, String why})? _similar;

  bool get _isOptions => optionTypes.contains(_qtype);
  bool get _single => _qtype == 'sba' || _qtype == 'single_choice';

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// A reworded copy (or an exact copy) of an existing question, looked for a moment after typing stops.
  void _scheduleCheck() {
    _checkTimer?.cancel();
    if (_stem.text.trim().length < 15) {
      if (_exact || _similar != null) {
        setState(() {
          _exact = false;
          _similar = null;
        });
      }
      return;
    }
    _checkTimer = Timer(const Duration(milliseconds: 700), () async {
      final r = await ref.read(duplicatesRepositoryProvider).checkDraft(
            stem: _stem.text,
            qtype: _qtype,
            answer: _raw()['answer'] as Map<String, dynamic>,
            excludeId: widget.questionId,
          );
      if (!mounted) return;
      setState(() {
        _exact = r.exact;
        _similar = r.similarStem == null ? null : (stem: r.similarStem!, why: r.why!);
      });
    });
  }

  @override
  void dispose() {
    _checkTimer?.cancel();
    _stem.dispose();
    _explanation.dispose();
    for (final r in _rows) {
      r.controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final id = widget.questionId;
    if (id != null) {
      final q = await ref.read(questionsRepositoryProvider).get(id);
      if (q != null) {
        final spec = jsonDecode(q.answerSpec) as Map<String, dynamic>;
        _stem.text = q.stem;
        _explanation.text = q.explanation ?? '';
        _qtype = q.qtype;
        _difficulty = q.difficulty;
        _rows.clear();
        if (spec['options'] is List) {
          for (final o in spec['options'] as List) {
            _rows.add(_Row((o as Map)['text'] as String, correct: o['correct'] == true));
          }
        } else if (spec['blanks'] is List) {
          for (final b in spec['blanks'] as List) {
            _rows.add(_Row(((b as Map)['accepted'] as List).join(' | ')));
          }
        }
      }
    }
    if (!mounted) return;
    setState(() => _loading = false);
  }

  void _setType(String t) {
    setState(() {
      _qtype = t;
      _problems = [];
      if (_single) {
        var seen = false;
        for (final r in _rows) {
          if (r.correct && seen) r.correct = false;
          if (r.correct) seen = true;
        }
      }
      if (t == 'fill_blank' && _rows.length > 10) _rows.removeRange(10, _rows.length);
      if (_isOptions && _rows.length > optionMax) _rows.removeRange(optionMax, _rows.length);
      while (_rows.length < 2 && _isOptions) {
        _rows.add(_Row(''));
      }
      if (t == 'fill_blank' && _rows.isEmpty) _rows.add(_Row(''));
    });
  }

  Map<String, dynamic> _raw() => {
        'qtype': _qtype,
        'stem': _stem.text,
        'explanation': _explanation.text,
        'difficulty': _difficulty,
        'source': '',
        'answer': _isOptions
            ? {
                'options': [for (final r in _rows) {'text': r.controller.text, 'correct': r.correct}]
              }
            : {
                'blanks': [
                  for (final r in _rows)
                    {
                      'accepted': [
                        for (final a in r.controller.text.split('|'))
                          if (a.trim().isNotEmpty) a.trim()
                      ]
                    }
                ]
              },
      };

  Future<void> _save() async {
    final result = validateQuestion(_raw());
    if (!result.isOk) {
      setState(() => _problems = [for (final i in result.issues) i.message]);
      return;
    }
    final v = result.value!;
    setState(() {
      _problems = [];
      _saving = true;
    });
    final repo = ref.read(questionsRepositoryProvider);
    final draft = QuestionDraft(
      qtype: v.qtype,
      stem: v.stem,
      explanation: v.explanation.isEmpty ? null : v.explanation,
      difficulty: v.difficulty ?? 3,
      answerSpec: v.answer,
    );
    final id = widget.questionId;
    if (id == null) {
      await repo.create(draft);
    } else {
      await repo.update(id, draft);
    }
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.questionId == null ? 'Add question' : 'Edit question'),
        actions: [
          TextButton(onPressed: _saving || _loading ? null : _save, child: const Text('Save')),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    for (final e in questionTypeLabels.entries)
                      ChoiceChip(label: Text(e.value), selected: _qtype == e.key, onSelected: (_) {
                          _setType(e.key);
                          _scheduleCheck();
                        }),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _stem,
                  onChanged: (_) => _scheduleCheck(),
                  minLines: 3,
                  maxLines: 8,
                  decoration: InputDecoration(
                    labelText: _qtype == 'fill_blank' ? 'Question (use {{1}}, {{2}} for blanks)' : 'Question',
                    border: const OutlineInputBorder(),
                  ),
                ),
                if (_exact)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('You already have a question with this wording.', key: const Key('editor-exact'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  )
                else if (_similar != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'This looks like a question you already have: \u201c${_similar!.stem.length > 120 ? _similar!.stem.substring(0, 120) : _similar!.stem}\u201d. ${_similar!.why}',
                      key: const Key('editor-similar'),
                    ),
                  ),
                const SizedBox(height: 16),
                if (_isOptions) ..._optionRows() else ..._blankRows(),
                const SizedBox(height: 16),
                TextField(
                  controller: _explanation,
                  minLines: 2,
                  maxLines: 6,
                  decoration: const InputDecoration(labelText: 'Explanation (optional)', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text('Difficulty'),
                    for (var d = 1; d <= 5; d++)
                      ChoiceChip(label: Text('$d'), selected: _difficulty == d, onSelected: (_) => setState(() => _difficulty = d)),
                  ],
                ),
                for (final p in _problems)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(p, style: TextStyle(color: scheme.error)),
                  ),
              ],
            ),
    );
  }

  List<Widget> _optionRows() {
    final isTf = _qtype == 'true_false';
    return [
      Text(isTf ? 'Statements (tick the true ones)' : 'Options (tick the correct one${_single ? '' : 's'})'),
      for (var i = 0; i < _rows.length; i++)
        Row(
          children: [
            Checkbox(
              value: _rows[i].correct,
              onChanged: (v) => setState(() {
                if (_single && v == true) {
                  for (final r in _rows) {
                    r.correct = false;
                  }
                }
                _rows[i].correct = v ?? false;
              }),
            ),
            Expanded(
              child: TextField(
                controller: _rows[i].controller,
                decoration: InputDecoration(labelText: isTf ? 'Statement ${i + 1}' : 'Option ${i + 1}'),
              ),
            ),
            if (_rows.length > optionMin)
              IconButton(
                tooltip: 'Remove',
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => _rows.removeAt(i)),
              ),
          ],
        ),
      if (_rows.length < optionMax)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => _rows.add(_Row(''))),
            icon: const Icon(Icons.add),
            label: Text(isTf ? 'Add statement' : 'Add option'),
          ),
        ),
    ];
  }

  List<Widget> _blankRows() => [
        const Text('Accepted answers for each blank (separate alternatives with |)'),
        for (var i = 0; i < _rows.length; i++)
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _rows[i].controller,
                  decoration: InputDecoration(labelText: 'Blank ${i + 1}'),
                ),
              ),
              if (_rows.length > 1)
                IconButton(
                  tooltip: 'Remove',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _rows.removeAt(i)),
                ),
            ],
          ),
        if (_rows.length < 10)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => _rows.add(_Row(''))),
              icon: const Icon(Icons.add),
              label: const Text('Add blank'),
            ),
          ),
      ];
}
