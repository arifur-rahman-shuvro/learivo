import 'dart:async';

import '../../app/widgets/progress_ring.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../domain/focus.dart' as f;
import '../../domain/focus_days.dart';
import '../../domain/focus_heatmap.dart';
import '../../platform/notifier.dart';
import '../../platform/screen.dart';
import '../../sync/sync_controller.dart';

const _modeLabels = {
  f.TimerMode.pomodoro: 'Pomodoro',
  f.TimerMode.stopwatch: 'Stopwatch',
  f.TimerMode.countdown: 'Countdown',
  f.TimerMode.custom: 'Custom',
};

const _pomodoroPresets = [
  ('Classic 25/5', 25, 5, 15, 4),
  ('Deep 50/10', 50, 10, 20, 3),
  ('Sprint 15/3', 15, 3, 10, 4),
];

/// Study timer: pomodoro, stopwatch, countdown or one custom block. Time comes from timestamps, so it
/// stays right after the phone sleeps. It does not yet alert you when a phase ends in the background.
class FocusScreen extends ConsumerStatefulWidget {
  const FocusScreen({super.key});
  @override
  ConsumerState<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends ConsumerState<FocusScreen> {
  f.ActiveTimer? _active;
  f.TimerPlan _plan = const f.TimerPlan();
  List<FocusSession> _sessions = [];
  Timer? _ticker;
  bool _loaded = false;
  bool _busy = false;
  String? _message;
  static const _alertId = 7301;

  int get _now => DateTime.now().millisecondsSinceEpoch;

  @override
  void initState() {
    super.initState();
    _load();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    setKeepScreenOn(false);
    super.dispose();
  }

  /// One alert at the end of the running phase; none while paused or finished.
  Future<void> _syncAlert(f.ActiveTimer? t) async {
    final n = ref.read(notifierProvider);
    try {
      final end = t == null || !f.isRunning(t) ? null : f.endedAtMs(t);
      setKeepScreenOn(end != null);
      if (t == null || end == null) {
        await n.cancel(_alertId);
        return;
      }
      await n.schedule(
        id: _alertId,
        title: t.phase == f.Phase.focus ? 'Focus session finished' : 'Break is over',
        body: t.phase == f.Phase.focus ? 'Well done. Time for a break.' : 'Ready for the next focus session?',
        at: DateTime.fromMillisecondsSinceEpoch(end),
      );
    } catch (_) {
      // An alert that cannot be set must never stop the timer.
    }
  }

  Future<void> _load() async {
    final repo = ref.read(focusRepositoryProvider);
    final active = await repo.loadActive();
    final plan = await repo.loadPlan();
    final sessions = await repo.sessions();
    if (!mounted) return;
    setState(() {
      _active = active;
      _plan = plan;
      _sessions = sessions;
      _loaded = true;
    });
    await _syncAlert(active);
    await _tick();
  }

  Future<void> _reloadSessions() async {
    final s = await ref.read(focusRepositoryProvider).sessions();
    if (mounted) setState(() => _sessions = s);
    ref.read(syncControllerProvider.notifier).kick();
  }

  /// Updates the clock, and moves on when a phase has run its full time (even if the app was closed).
  Future<void> _tick() async {
    final a = _active;
    if (a == null || _busy) {
      if (mounted) setState(() {});
      return;
    }
    if (f.isRunning(a) && f.isFinished(a, _now)) {
      _busy = true;
      try {
        final repo = ref.read(focusRepositoryProvider);
        final step = f.finishPhase(a, _now, repo.newSessionId());
        if (step.record != null) await repo.save(step.record!);
        await repo.saveActive(step.next);
        await _syncAlert(step.next);
        buzz();
        if (!mounted) return;
        setState(() {
          _active = step.next;
          _message = step.record == null ? null : 'Session saved: ${f.duration(step.record!.focusSeconds)}.';
        });
        await _reloadSessions();
      } finally {
        _busy = false;
      }
      return;
    }
    if (mounted) setState(() {});
  }

  Future<void> _set(f.ActiveTimer? t, {String? message}) async {
    await ref.read(focusRepositoryProvider).saveActive(t);
    await _syncAlert(t);
    if (mounted) {
      setState(() {
        _active = t;
        _message = message;
      });
    }
  }

  Future<void> _start() async {
    final repo = ref.read(focusRepositoryProvider);
    await repo.savePlan(_plan);
    bool allowed = true;
    try {
      allowed = await ref.read(notifierProvider).requestPermission();
    } catch (_) {
      allowed = false;
    }
    await _set(
      f.startTimer(_plan, _now, repo.newSessionId()),
      message: allowed ? null : 'Alerts are off. Turn on notifications for Learivo in the phone settings to hear when a phase ends.',
    );
  }

  Future<void> _stop() async {
    final a = _active;
    if (a == null) return;
    final repo = ref.read(focusRepositoryProvider);
    final r = f.stopTimer(a, _now);
    String? msg;
    if (r != null && r.status != 'cancelled') {
      await repo.save(r);
      msg = 'Session saved: ${f.duration(r.focusSeconds)}.';
    } else if (r != null) {
      msg = 'Under a minute is not saved.';
    }
    await _set(null, message: msg);
    await _reloadSessions();
  }

  Future<void> _skip() async {
    final a = _active;
    if (a == null) return;
    final repo = ref.read(focusRepositoryProvider);
    final step = f.nextSession(a, _now, repo.newSessionId());
    String? msg;
    final r = step.record;
    if (r != null && r.status != 'cancelled') {
      await repo.save(r);
      msg = 'Session saved: ${f.duration(r.focusSeconds)}.';
    }
    await _set(step.next, message: msg);
    await _reloadSessions();
  }

  Future<void> _delete(FocusSession s) async {
    await ref.read(focusRepositoryProvider).remove(s.id);
    await _reloadSessions();
  }

  String _phaseName(f.ActiveTimer a) => switch (a.phase) {
        f.Phase.focus => 'Focus',
        f.Phase.short => 'Short break',
        f.Phase.long => 'Long break',
      };

  String _when(DateTime d) {
    final l = d.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
  }

  String _range = 'day';

  List<({String day, int seconds})> _buckets(int now) {
    final rows = [for (final s in _sessions) (day: s.localDay, status: s.status, seconds: s.focusSeconds)];
    final today = f.localDayOf(now);
    return switch (_range) {
      'week' => focusLastWeeks(rows, today),
      'month' => focusLastMonths(rows, today),
      _ => focusLastDays(rows, today, days: 14),
    };
  }

  String _bucketLabel(String day) => switch (_range) {
        'week' => '${int.parse(day.split('-')[2])}',
        'month' => monthShort(day),
        _ => weekdayLetter(day),
      };

  String get _rangeName => switch (_range) { 'week' => 'Last 12 weeks', 'month' => 'Last 12 months', _ => 'Last 14 days' };

  /// One bar per day, week or month, the latest on the right. Read aloud as one sentence.
  Widget _chart(List<({String day, int seconds})> days) {
    final top = days.fold<int>(0, (m, d) => d.seconds > m ? d.seconds : m);
    final color = Theme.of(context).colorScheme.primary;
    final label = '$_rangeName: ${[for (final d in days) '${_bucketLabel(d.day)} ${f.duration(d.seconds)}'].join(', ')}';
    return Semantics(
      key: const Key('focus-week'),
      label: label,
      excludeSemantics: true,
      child: SizedBox(
        height: 84,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final d in days)
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: FractionallySizedBox(
                      widthFactor: 0.6,
                      heightFactor: top == 0 ? 0.03 : (d.seconds / top).clamp(0.03, 1.0),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: d.seconds == 0 ? color.withValues(alpha: 0.2) : color,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(fit: BoxFit.scaleDown, child: Text(_bucketLabel(d.day), style: Theme.of(context).textTheme.labelSmall)),
              ]),
            ),
        ]),
      ),
    );
  }

  /// Twelve weeks as columns (Monday at the top), a stronger colour for a busier day.
  Widget _heatmap(int now) {
    final grid = focusHeatmap(
      [for (final s in _sessions) (day: s.localDay, status: s.status, seconds: s.focusSeconds)],
      f.localDayOf(now),
    );
    final studied = grid.expand((w) => w).where((c) => c.seconds > 0).length;
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      key: const Key('focus-heatmap'),
      label: 'Study days in the last 12 weeks: $studied days with study',
      excludeSemantics: true,
      child: Row(children: [
        for (final week in grid)
          Expanded(
            child: Column(children: [
              for (final c in week)
                Padding(
                  padding: const EdgeInsets.all(1.5),
                  child: GestureDetector(
                    key: Key('heat-${c.day}'),
                    onTap: () {
                      ScaffoldMessenger.of(context).hideCurrentSnackBar();
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        duration: const Duration(seconds: 2),
                        content: Text('${c.day}: ${c.seconds == 0 ? 'no study' : f.duration(c.seconds)}'),
                      ));
                    },
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Color.lerp(scheme.surfaceContainerHighest, scheme.primary, c.level / 4),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final a = _active;
    final now = _now;
    final totals = f.focusTotals(
      [for (final s in _sessions) (day: s.localDay, status: s.status, seconds: s.focusSeconds)],
      f.localDayOf(now),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Focus timer')),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              if (a == null) ..._setup(text) else ..._running(a, now, text),
              if (_message != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_message!, key: const Key('focus-message'))),
              const SizedBox(height: 24),
              Text('Study time', style: text.titleSmall),
              const SizedBox(height: 4),
              Text('Today ${f.duration(totals.today)}, this week ${f.duration(totals.week)}, all time ${f.duration(totals.total)} in ${totals.sessions} session${totals.sessions == 1 ? '' : 's'}.'),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                key: const Key('focus-range'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'day', label: Text('Daily')),
                  ButtonSegment(value: 'week', label: Text('Weekly')),
                  ButtonSegment(value: 'month', label: Text('Monthly')),
                ],
                selected: {_range},
                onSelectionChanged: (v) => setState(() => _range = v.first),
              ),
              const SizedBox(height: 12),
              _chart(_buckets(now)),
              const SizedBox(height: 16),
              Text('Your last 12 weeks', style: text.titleSmall),
              const SizedBox(height: 4),
              _heatmap(now),
              const SizedBox(height: 4),
              Text('Each square is a day, Monday to Sunday down each column. A stronger colour means more study.', style: text.bodySmall),
              const SizedBox(height: 16),
              Text('Recent sessions', style: text.titleSmall),
              if (_sessions.isEmpty) const Padding(padding: EdgeInsets.only(top: 4), child: Text('Nothing yet. Sessions of a minute or more are saved here.')),
              for (final s in _sessions.take(20))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${f.duration(s.focusSeconds)}, ${s.status}'),
                  subtitle: Text('${_when(s.startedAt)}, ${s.kind}'),
                  trailing: IconButton(tooltip: 'Delete session ${_when(s.startedAt)}', icon: const Icon(Icons.delete_outline), onPressed: () => _delete(s)),
                ),
              const SizedBox(height: 8),
              Text('You get an alert when a phase ends, even if the app is closed. In a pomodoro, the next phase starts when you open the app again.', style: text.bodySmall),
            ]),
    );
  }

  List<Widget> _setup(TextTheme text) {
    final mode = _plan.mode;
    return [
      SegmentedButton<f.TimerMode>(
        segments: [
          for (final m in f.TimerMode.values)
            ButtonSegment(value: m, label: Text(_modeLabels[m]!, maxLines: 1, softWrap: false, overflow: TextOverflow.fade)),
        ],
        selected: {mode},
        showSelectedIcon: false,
        style: ButtonStyle(
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 4)),
          textStyle: WidgetStatePropertyAll(text.labelLarge?.copyWith(fontSize: 13)),
        ),
        onSelectionChanged: (v) => setState(() => _plan = _plan.copyWith(mode: v.first)),
      ),
      const SizedBox(height: 16),
      if (mode == f.TimerMode.pomodoro) ...[
        Text('Plan', style: text.titleSmall),
        Wrap(spacing: 8, children: [
          for (final p in _pomodoroPresets)
            ChoiceChip(
              label: Text(p.$1),
              selected: _plan.focusMin == p.$2 && _plan.shortMin == p.$3,
              onSelected: (_) => setState(() => _plan = f.TimerPlan(mode: mode, focusMin: p.$2, shortMin: p.$3, longMin: p.$4, cycles: p.$5)),
            ),
        ]),
      ] else if (mode == f.TimerMode.stopwatch)
        const Text('Counts up until you stop. Study time is saved when you stop.')
      else ...[
        Text('Minutes', style: text.titleSmall),
        Wrap(spacing: 8, children: [
          for (final m in const [10, 15, 25, 45, 60, 90])
            ChoiceChip(label: Text('$m'), selected: _plan.focusMin == m, onSelected: (_) => setState(() => _plan = _plan.copyWith(focusMin: m))),
        ]),
      ],
      const SizedBox(height: 24),
      FilledButton.icon(key: const Key('focus-start'), onPressed: _start, icon: const Icon(Icons.play_arrow), label: const Text('Start')),
    ];
  }

  List<Widget> _running(f.ActiveTimer a, int now, TextTheme text) {
    final remaining = f.remainingMs(a, now);
    final shown = remaining == null ? f.clock(f.elapsedMs(a, now)) : f.clock(remaining, up: true);
    final running = f.isRunning(a);
    return [
      Text(_phaseName(a), style: text.titleMedium, textAlign: TextAlign.center),
      const SizedBox(height: 8),
      Center(
        child: ProgressRing(
          key: const Key('focus-ring'),
          value: f.progress(a, now),
          size: 240,
          stroke: 12,
          child: Text(
            shown,
            key: const Key('focus-clock'),
            style: text.displayMedium,
            textAlign: TextAlign.center,
            semanticsLabel: remaining == null ? '$shown elapsed' : '$shown left',
          ),
        ),
      ),
      const SizedBox(height: 8),
      Text(
        a.plan.mode == f.TimerMode.pomodoro ? 'Focus sessions done: ${a.done}' : _modeLabels[a.plan.mode]!,
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 16),
      Wrap(alignment: WrapAlignment.center, spacing: 12, children: [
        running
            ? FilledButton.tonalIcon(key: const Key('focus-pause'), onPressed: () => _set(f.pauseTimer(a, _now)), icon: const Icon(Icons.pause), label: const Text('Pause'))
            : FilledButton.icon(key: const Key('focus-resume'), onPressed: () => _set(f.resumeTimer(a, _now)), icon: const Icon(Icons.play_arrow), label: const Text('Resume')),
        if (a.plan.mode == f.TimerMode.pomodoro)
          OutlinedButton.icon(key: const Key('focus-skip'), onPressed: _skip, icon: const Icon(Icons.skip_next), label: Text(a.phase == f.Phase.focus ? 'Finish early' : 'Skip break')),
        OutlinedButton.icon(key: const Key('focus-stop'), onPressed: _stop, icon: const Icon(Icons.stop), label: const Text('Stop')),
      ]),
    ];
  }
}
