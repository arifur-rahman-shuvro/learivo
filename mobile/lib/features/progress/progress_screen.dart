import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/widgets/progress_ring.dart';
import '../../app/widgets/empty_state.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/attempts_repository.dart';
import '../../data/providers.dart';
import '../practice/player_screen.dart';
import '../../data/stats_repository.dart';
import '../../domain/insights.dart';
import '../../domain/streak.dart';
import '../../sync/sync_controller.dart';

String percent(double v) => '${(v * 100).round()}%';

String duration(double seconds) {
  final s = seconds.round();
  return s >= 60 ? '${s ~/ 60} min ${s % 60} s' : '$s s';
}

/// How the student is doing, worked out only from their own finished sessions.
class ProgressScreen extends ConsumerStatefulWidget {
  const ProgressScreen({super.key});
  @override
  ConsumerState<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends ConsumerState<ProgressScreen> {
  ProgressData? _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final d = await ref.read(statsRepositoryProvider).load();
    if (mounted) setState(() => _data = d);
  }

  /// Starts a 10 question session on a weak chapter, favouring the ones missed before.
  Future<void> _practise(String label) async {
    final picker = ref.read(practicePickerProvider);
    final node = await picker.nodeForLabel(label);
    final messenger = ScaffoldMessenger.of(context);
    if (node == null) {
      messenger.showSnackBar(const SnackBar(content: Text('That chapter was renamed or removed.')));
      return;
    }
    final repo = ref.read(attemptsRepositoryProvider);
    var id = await repo.start(PracticeSetup(nodeId: node, filter: 'incorrect', title: 'Practise $label'));
    // Nothing missed there any more (or only older sessions are known): use the whole chapter.
    id ??= await repo.start(PracticeSetup(nodeId: node, title: 'Practise $label'));
    if (id == null) {
      messenger.showSnackBar(const SnackBar(content: Text('No questions in that chapter.')));
      return;
    }
    if (!mounted) return;
    final attemptId = id;
    await Navigator.of(context, rootNavigator: true)
        .push<void>(MaterialPageRoute(builder: (_) => PlayerScreen(attemptId: attemptId)));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(syncControllerProvider.select((s) => s.generation), (_, _) => _load());
    final d = _data;
    return Scaffold(
      appBar: AppBar(title: const Text('Progress')),
      body: d == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () async {
                ref.read(syncControllerProvider.notifier).kick();
                await _load();
              },
              child: d.facts.isEmpty ? _empty() : _content(d),
            ),
    );
  }

  Widget _empty() => LayoutBuilder(
        builder: (context, box) => ListView(children: [
          SizedBox(
            height: box.maxHeight,
            child: const EmptyState(art: EmptyArt.progress, message: 'Nothing to show yet. Finish a practice session and your progress appears here.'),
          ),
        ]),
      );

  Widget _content(ProgressData d) {
    final today = DateTime.now();
    final text = Theme.of(context).textTheme;
    final o = overall(d.facts);
    final streakDays = streak(activeDaySet(d.sessions, d.facts), today);
    final ready = readiness(d.facts, today);
    final bw = bestAndWorst(d.facts);
    final weak = weakAreas(d.facts);
    final reasons = byReason(d.facts);
    final conf = byConfidence(d.facts);
    final exams = examHistory(d.sessions);
    final speed = speedByArea(d.facts);
    final forecast = dueForecast(d.dues, today);
    final activity = activityByDay(d.facts, today, 14);
    final acc = accuracyByDay(d.facts, today);

    return ListView(padding: const EdgeInsets.all(16), children: [
      _Section('Readiness', [
        if (ready.level == 'none')
          Text('Answer at least $minAnswers questions to see an estimate. You have ${ready.answers}.')
        else ...[
          Row(children: [
            ProgressRing(
              key: const Key('readiness-ring'),
              value: ready.estimate!,
              size: 72,
              stroke: 8,
              child: Text(percent(ready.estimate!), style: text.labelLarge),
            ),
            const SizedBox(width: 16),
            Expanded(child: Text('About ${percent(ready.estimate!)}', style: text.headlineMedium)),
          ]),
          const SizedBox(height: 8),
          Text('Likely range ${percent(ready.low!)} to ${percent(ready.high!)}. '
              '${ready.level == 'early' ? 'Early estimate: more answers will make it firmer. ' : ''}'
              'This is how you do on questions from your own bank, not a prediction of an exam mark.'),
          const SizedBox(height: 8),
          for (final a in ready.areas.take(6))
            _BarRow(label: a.name, value: a.estimate, trailing: '${percent(a.estimate)} · ${a.answers} answers'),
        ],
      ]),
      _Section('Overview', [
        Wrap(spacing: 24, runSpacing: 8, children: [
          _Stat('${o.answered}', 'answered'),
          _Stat(o.accuracy == null ? '-' : percent(o.accuracy!), 'correct'),
          _Stat('$streakDays', 'day streak'),
        ]),
        if (bw.best != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Strongest: ${bw.best!.name} (${percent(bw.best!.accuracy)}). Weakest: ${bw.worst!.name} (${percent(bw.worst!.accuracy)}).')),
      ]),
      _Section('Last 14 days: questions answered', [
        _Bars(
          key: const ValueKey('activity-bars'),
          values: [for (final a in activity) a.count.toDouble()],
          first: activity.first.day.substring(5),
          last: activity.last.day.substring(5),
          label: 'Questions answered per day',
        ),
      ]),
      if (acc.isNotEmpty)
        _Section('Last 30 days: accuracy on days you studied', [
          _Bars(
            values: [for (final p in acc) p.accuracy],
            maxValue: 1,
            first: acc.first.day.substring(5),
            last: acc.last.day.substring(5),
            label: 'Share correct per day',
          ),
        ]),
      _Section('By subject', [
        for (final a in byArea(d.facts, 1)) _BarRow(label: a.name, value: a.accuracy, trailing: '${percent(a.accuracy)} · ${a.total}'),
      ]),
      if (weak.isNotEmpty)
        _Section('Needs work (chapters under 70%)', [
          for (final a in weak) ...[
            _BarRow(label: a.name, value: a.accuracy, trailing: '${percent(a.accuracy)} · ${a.total}'),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: ValueKey('practise-${a.name}'),
                onPressed: () => _practise(a.name),
                icon: const Icon(Icons.play_arrow),
                label: Text('Practise ${a.name}', overflow: TextOverflow.ellipsis),
              ),
            ),
          ],
        ]),
      if (reasons.missed > 0)
        _Section('Why you miss questions', [
          for (final r in reasons.rows) Text('${_reasonLabel(r.reason)}: ${r.count}'),
          if (reasons.untagged > 0) Text('No reason given: ${reasons.untagged}'),
          if (reasons.tagged == 0) const Text('Pick a reason on the results screen after a session to see this.'),
        ]),
      if (conf.counts.rated > 0)
        _Section('How sure you were', [
          Text('Sure and right: ${conf.counts.solid}'),
          Text('Sure but wrong: ${conf.counts.overconfident}'),
          Text('Right but unsure: ${conf.counts.shaky}'),
          Text('Wrong and unsure: ${conf.counts.gap}'),
          for (final r in conf.rows.where((r) => r.answered > 0))
            Text('${_confLabel(r.confidence)} answers: ${percent(r.accuracy)} right (${r.answered})'),
        ]),
      if (exams.isNotEmpty)
        _Section('Exams', [
          for (final e in exams.reversed.take(8)) Text('${e.title}: ${e.percent % 1 == 0 ? e.percent.toInt() : e.percent}%'),
        ]),
      if (speed.isNotEmpty)
        _Section('Time per question', [
          for (final s in speed) Text('${s.name}: ${duration(s.average)}'),
        ]),
      if (d.dues.isNotEmpty)
        _Section('Cards due, next 7 days', [
          _Bars(
            values: [for (final f in forecast) f.count.toDouble()],
            first: 'Today',
            last: forecast.last.day.substring(5),
            label: 'Cards due per day',
          ),
          Text('${forecast.first.count} due today (overdue cards count today).'),
        ]),
    ]);
  }

  static String _reasonLabel(String r) => switch (r) {
        'careless' => 'Careless',
        'not_known' => 'Did not know',
        'mixed_up' => 'Mixed up',
        _ => 'Guessed',
      };
  static String _confLabel(String c) => switch (c) {
        'sure' => 'Sure',
        'unsure' => 'Not sure',
        _ => 'Guess',
      };
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.children);
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            ...children,
          ]),
        ),
      );
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label);
  final String value, label;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, style: Theme.of(context).textTheme.headlineSmall),
        Text(label),
      ]);
}

class _BarRow extends StatelessWidget {
  const _BarRow({required this.label, required this.value, required this.trailing});
  final String label, trailing;
  final double value;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(label, overflow: TextOverflow.ellipsis)),
            Text(trailing),
          ]),
          const SizedBox(height: 2),
          LinearProgressIndicator(value: value.clamp(0.0, 1.0)),
        ]),
      );
}

/// A small bar chart. Bars share one scale so days can be compared.
class _Bars extends StatelessWidget {
  const _Bars({super.key, required this.values, required this.first, required this.last, required this.label, this.maxValue});
  final List<double> values;
  final double? maxValue;
  final String first, last, label;
  @override
  Widget build(BuildContext context) {
    final top = maxValue ?? (values.fold<double>(0, (m, v) => v > m ? v : m));
    final color = Theme.of(context).colorScheme.primary;
    return Semantics(
      label: '$label, from $first to $last: ${values.map((v) => v == v.roundToDouble() ? v.toInt() : (v * 100).round() / 100).join(', ')}',
      child: Column(children: [
        SizedBox(
          height: 80,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final v in values)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1),
                  child: FractionallySizedBox(
                    heightFactor: top <= 0 ? 0.02 : (v / top).clamp(0.02, 1.0),
                    child: DecoratedBox(decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 4),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(first), Text(last)]),
      ]),
    );
  }
}
