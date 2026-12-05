import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../domain/goals.dart';

/// Countdown to the next exam, the daily pace it needs, and the next days as a small calendar.
class ExamCard extends StatelessWidget {
  const ExamCard({super.key, required this.exam, required this.total, required this.seen, required this.plan, required this.now, required this.onEdit});
  final ExamTarget exam;
  final int total, seen;
  final List<PlanDay> plan;
  final DateTime now;
  final VoidCallback onEdit;

  static String _label(PlanDay d) => switch (d.kind) {
        'exam' => 'Exam day',
        'light' => 'Revision only${d.revise > 0 ? ', ${d.revise} card${d.revise == 1 ? '' : 's'} due' : ''}',
        _ => '${d.fresh} new question${d.fresh == 1 ? '' : 's'}${d.revise > 0 ? ' + ${d.revise} to revise' : ''}',
      };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final date = exam.date;
    if (date == null) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.event_outlined),
          title: const Text('Set your next exam'),
          subtitle: const Text('See a countdown and a daily pace.'),
          trailing: const Icon(Icons.chevron_right),
          onTap: onEdit,
        ),
      );
    }
    final left = daysUntil(date, now) ?? 0;
    final headline = left > 0
        ? '$left day${left == 1 ? '' : 's'} to go'
        : left == 0
            ? 'Exam is today'
            : 'Exam date has passed';
    final p = left > 0 ? studyPlan(total, seen, left) : null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(exam.title.isEmpty ? 'Next exam' : exam.title, style: text.titleMedium)),
            TextButton(onPressed: onEdit, child: const Text('Change exam')),
          ]),
          Text(headline, style: text.headlineSmall),
          Text(date, style: text.bodySmall),
          if (p != null && total > 0) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(value: p.coverage / 100),
            const SizedBox(height: 4),
            Text('${p.coverage}% of ${exam.subjectIds.isEmpty ? 'your questions' : 'the chosen subjects'} practised. '
                '${p.perDay == null ? 'Everything has been practised once.' : 'About ${p.perDay} new a day finishes the rest.'}'),
          ],
          if (plan.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Next days', style: text.titleSmall),
            for (final d in plan)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(d.day == dayLabel(now) ? 'Today' : d.day),
                subtitle: Text(_label(d)),
              ),
          ],
        ]),
      ),
    );
  }
}

String dayLabel(DateTime d) {
  String p(int n) => n.toString().padLeft(2, '0');
  final x = d.toLocal();
  return '${x.year}-${p(x.month)}-${p(x.day)}';
}

/// Choose the exam name, date and the subjects it covers, or remove it.
class ExamDialog extends ConsumerStatefulWidget {
  const ExamDialog({super.key, required this.exam});
  final ExamTarget exam;
  @override
  ConsumerState<ExamDialog> createState() => _ExamDialogState();
}

class _ExamDialogState extends ConsumerState<ExamDialog> {
  late final _title = TextEditingController(text: widget.exam.title);
  late String? _date = widget.exam.date;
  late final Set<String> _subjects = {...widget.exam.subjectIds};
  List<TaxonomyNode> _tops = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    ref.read(workspaceRepositoryProvider).topSubjects().then((l) {
      if (mounted) setState(() => _tops = l);
    });
  }

  Future<void> _pick() async {
    final now = DateTime.now();
    final cur = _date == null ? null : DateTime.tryParse(_date!);
    final d = await showDatePicker(
      context: context,
      initialDate: cur ?? now.add(const Duration(days: 30)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 5),
    );
    if (d != null) setState(() => _date = dayLabel(d));
  }

  Future<void> _save() async {
    if (_date == null) {
      setState(() => _error = 'Choose the exam date.');
      return;
    }
    final live = liveSubjects(_subjects.toList(), [for (final t in _tops) t.id]);
    await ref.read(workspaceRepositoryProvider).setExamTarget(title: _title.text, date: _date, subjectIds: live);
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _clear() async {
    await ref.read(workspaceRepositoryProvider).setExamTarget(title: '', date: null, subjectIds: const []);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Next exam'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(controller: _title, maxLength: 120, decoration: const InputDecoration(labelText: 'Name (optional)')),
          OutlinedButton.icon(
            onPressed: _pick,
            icon: const Icon(Icons.calendar_today_outlined),
            label: Text(_date ?? 'Choose date'),
          ),
          if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          if (_tops.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('Subjects it covers (none chosen means all)'),
            Wrap(spacing: 8, children: [
              for (final t in _tops)
                FilterChip(
                  label: Text(t.name),
                  selected: _subjects.contains(t.id),
                  onSelected: (on) => setState(() => on ? _subjects.add(t.id) : _subjects.remove(t.id)),
                ),
            ]),
          ],
        ]),
      ),
      actions: [
        if (widget.exam.date != null) TextButton(onPressed: _clear, child: const Text('Remove exam')),
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
