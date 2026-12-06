import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/exams_repository.dart';
import '../../data/providers.dart';
import '../../domain/exam_rules.dart';
import '../../domain/grading.dart';

class _RuleRow {
  _RuleRow(this.nodeId, int count) : controller = TextEditingController(text: '$count');
  String? nodeId;
  final TextEditingController controller;
  int get count => int.tryParse(controller.text.trim()) ?? 0;
}

/// Make or change a saved exam: marking, time, and rules that draw its questions.
class ExamEditorScreen extends ConsumerStatefulWidget {
  const ExamEditorScreen({super.key, this.exam});
  final SavedExam? exam;
  @override
  ConsumerState<ExamEditorScreen> createState() => _ExamEditorScreenState();
}

class _ExamEditorScreenState extends ConsumerState<ExamEditorScreen> {
  late final _title = TextEditingController(text: widget.exam?.title ?? '');
  late final _instructions = TextEditingController(text: widget.exam?.instructions ?? '');
  late int? _seconds = widget.exam == null ? 1800 : widget.exam!.timeLimitSec;
  late double _correct = widget.exam?.marksCorrect ?? 1;
  late double _wrong = widget.exam?.marksWrong ?? 0;
  late bool _randomize = widget.exam?.randomize ?? true;
  late final List<_RuleRow> _rules = [
    for (final r in widget.exam?.rules ?? const <ExamRule>[]) _RuleRow(r.nodeId, r.count)
  ];
  Map<String, String> _subjects = {};
  List<RuleCheck> _checks = [];
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final nodes = await ref.read(structureRepositoryProvider).nodes();
    final byId = {for (final n in nodes) n.id: n};
    String label(String id) {
      final parts = <String>[];
      var cur = byId[id];
      while (cur != null) {
        parts.insert(0, cur.name);
        cur = cur.parentId == null ? null : byId[cur.parentId];
      }
      return parts.join(' › ');
    }

    final map = {for (final n in nodes) n.id: label(n.id)};
    if (!mounted) return;
    setState(() => _subjects = map);
    await _recheck();
  }

  ExamRule _rule(_RuleRow r) => ExamRule(r.nodeId, r.count);

  Future<void> _recheck() async {
    final checks = await ref.read(examsRepositoryProvider).check([for (final r in _rules) _rule(r)]);
    if (mounted) setState(() => _checks = checks);
  }

  @override
  void dispose() {
    _title.dispose();
    _instructions.dispose();
    for (final r in _rules) {
      r.controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(examsRepositoryProvider).save(
            id: widget.exam?.id,
            title: _title.text,
            instructions: _instructions.text,
            timeLimitSec: _seconds,
            marksCorrect: _correct,
            marksWrong: _wrong,
            randomize: _randomize,
            rules: [for (final r in _rules) _rule(r)],
          );
      if (mounted) Navigator.pop(context, true);
    } on FormatException catch (e) {
      setState(() {
        _error = e.message;
        _busy = false;
      });
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this exam?'),
        content: const Text('Sessions you already took stay in your results.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(examsRepositoryProvider).delete(widget.exam!.id);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final total = _rules.fold<int>(0, (n, r) => n + r.count);
    final drawable = _checks.fold<int>(0, (n, c) => n + (c.rule.count < c.available ? c.rule.count : c.available));
    final minutes = [10, 30, 60, 120];
    final marks = [..._markOptions([1.0, 2.0, 4.0], _correct)];
    final wrongMarks = [..._markOptions([0.0, 0.25, 0.5, 1.0], _wrong)];
    return Scaffold(
      appBar: AppBar(title: Text(widget.exam == null ? 'New exam' : 'Edit exam')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: _title,
          maxLength: 120,
          decoration: const InputDecoration(labelText: 'Title', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _instructions,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(labelText: 'Instructions (optional)', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 16),
        Text('Time limit', style: text.titleSmall),
        Wrap(spacing: 8, children: [
          for (final m in {...minutes, if (_seconds != null) _seconds! ~/ 60})
            ChoiceChip(label: Text('$m min'), selected: _seconds == m * 60, onSelected: (_) => setState(() => _seconds = m * 60)),
          ChoiceChip(label: const Text('No limit'), selected: _seconds == null, onSelected: (_) => setState(() => _seconds = null)),
        ]),
        const SizedBox(height: 16),
        Text('Marks for a correct answer', style: text.titleSmall),
        Wrap(spacing: 8, children: [
          for (final m in marks) ChoiceChip(label: Text(formatMarks(m)), selected: _correct == m, onSelected: (_) => setState(() => _correct = m)),
        ]),
        const SizedBox(height: 16),
        Text('Marks taken off for a wrong answer', style: text.titleSmall),
        Wrap(spacing: 8, children: [
          for (final m in wrongMarks) ChoiceChip(label: Text(formatMarks(m)), selected: _wrong == m, onSelected: (_) => setState(() => _wrong = m)),
        ]),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Shuffle questions and options'),
          value: _randomize,
          onChanged: (v) => setState(() => _randomize = v),
        ),
        const Divider(),
        Text('Questions', style: text.titleMedium),
        const Text('Each rule takes random questions from a subject. Rules run in order and never repeat a question.'),
        for (var i = 0; i < _rules.length; i++) ...[
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: DropdownButton<String?>(
                isExpanded: true,
                value: _subjects.containsKey(_rules[i].nodeId) ? _rules[i].nodeId : null,
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('Any subject')),
                  for (final e in _subjects.entries) DropdownMenuItem<String?>(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) {
                  setState(() => _rules[i].nodeId = v);
                  _recheck();
                },
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 72,
              child: TextField(
                controller: _rules[i].controller,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: 'Count', semanticCounterText: 'Number of questions for rule ${i + 1}'),
                onChanged: (_) {
                  setState(() {});
                  _recheck();
                },
              ),
            ),
            IconButton(
              tooltip: 'Remove rule ${i + 1}',
              icon: const Icon(Icons.close),
              onPressed: () {
                setState(() => _rules.removeAt(i).controller.dispose());
                _recheck();
              },
            ),
          ]),
          if (i < _checks.length && _checks[i].short)
            Text('Only ${_checks[i].available} question${_checks[i].available == 1 ? '' : 's'} available.',
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () {
              setState(() => _rules.add(_RuleRow(null, 10)));
              _recheck();
            },
            icon: const Icon(Icons.add),
            label: const Text('Add rule'),
          ),
        ),
        const SizedBox(height: 8),
        Text('$total question${total == 1 ? '' : 's'} requested${drawable < total ? ', $drawable can be drawn from your bank now' : ''}',
            style: text.titleSmall),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('Save exam')),
        if (widget.exam != null) TextButton(onPressed: _busy ? null : _delete, child: const Text('Delete exam')),
      ]),
    );
  }

  List<double> _markOptions(List<double> base, double current) => base.contains(current) ? base : [...base, current]..sort();
}
