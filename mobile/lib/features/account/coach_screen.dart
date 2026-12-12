import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../../domain/coach.dart';
import '../../domain/coach_plan.dart';
import '../../platform/notifier.dart';
import '../auth/auth_repository.dart';

const _kindLabels = {
  'daily': 'Daily study nudge',
  'streak': 'Protect my streak',
  'revision': 'Revision cards due',
  'exam': 'Exam countdown',
  'weak': 'Weak subject',
  'comeback': 'Come back after a break',
  'weekly': 'Weekly summary (Sunday)',
};

const _tones = {'mix': 'Mix', 'motivating': 'Motivating', 'funny': 'Funny', 'firm': 'Firm'};

/// Study Coach settings. Everything stays on this phone.
class CoachScreen extends ConsumerStatefulWidget {
  const CoachScreen({super.key});
  @override
  ConsumerState<CoachScreen> createState() => _CoachScreenState();
}

class _CoachScreenState extends ConsumerState<CoachScreen> {
  CoachSettings? _s;
  String? _note;

  @override
  void initState() {
    super.initState();
    ref.read(coachServiceProvider).load().then((s) {
      if (mounted) setState(() => _s = s);
    });
  }

  Future<void> _apply(CoachSettings s) async {
    setState(() => _s = s);
    final svc = ref.read(coachServiceProvider);
    await svc.save(s);
    await svc.refresh(ref.read(authRepositoryProvider).currentUserId);
  }

  Future<void> _toggle(bool on) async {
    final s = _s!;
    if (on) {
      final ok = await ref.read(notifierProvider).requestPermission();
      if (!ok) {
        if (mounted) setState(() => _note = 'Notifications are blocked for Learivo. Allow them in the phone settings, then try again.');
        return;
      }
    }
    if (mounted) setState(() => _note = null);
    await _apply(s.copyWith(enabled: on));
  }

  Future<void> _pick(String current, void Function(String) set) async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(current.substring(0, 2)), minute: int.parse(current.substring(3, 5))));
    if (t == null) return;
    set('${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
  }

  String _preview(CoachSettings s) {
    try {
      final w = composeCoach('daily', s.tone, const {'name': 'there', 'left': '10 questions', 'goal': '10 questions', 'streak': '3-day', 'streakN': '3', 'due': '5 cards'}, 'preview', DateTime.now().millisecondsSinceEpoch ~/ 86400000);
      return '${w.title}\n${w.body}';
    } catch (_) {
      return 'Preview is not available.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Study coach')),
      body: s == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              Text('Short, honest messages with your real numbers. Nothing leaves this phone, and nothing is sent without a reason: no message in quiet hours, none if you already studied.', style: text.bodyMedium),
              const SizedBox(height: 8),
              SwitchListTile(
                key: const Key('coach-switch'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Turn on the Coach'),
                subtitle: const Text('Replaces the plain daily reminder.'),
                value: s.enabled,
                onChanged: _toggle,
              ),
              if (_note != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_note!, key: const Key('coach-note'), style: text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.error))),
              if (s.enabled) ...[
                Text('Voice', style: text.titleSmall),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  key: const Key('coach-tone'),
                  showSelectedIcon: false,
                  segments: [for (final e in _tones.entries) ButtonSegment(value: e.key, label: Text(e.value))],
                  selected: {s.tone},
                  onSelectionChanged: (v) => _apply(s.copyWith(tone: v.first)),
                ),
                const SizedBox(height: 8),
                Container(
                  key: const Key('coach-preview'),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
                  child: Text(_preview(s)),
                ),
                const SizedBox(height: 8),
                ListTile(
                  key: const Key('coach-study-time'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Study time'),
                  subtitle: Text(s.studyTime),
                  onTap: () => _pick(s.studyTime, (v) => _apply(s.copyWith(studyTime: v))),
                ),
                ListTile(
                  key: const Key('coach-quiet-start'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Quiet hours start'),
                  subtitle: Text(s.quietStart),
                  onTap: () => _pick(s.quietStart, (v) => _apply(s.copyWith(quietStart: v))),
                ),
                ListTile(
                  key: const Key('coach-quiet-end'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Quiet hours end'),
                  subtitle: Text(s.quietEnd),
                  onTap: () => _pick(s.quietEnd, (v) => _apply(s.copyWith(quietEnd: v))),
                ),
                if (s.studyTimeIsQuiet)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text('Your study time falls inside quiet hours, so the daily nudge will stay silent. Move one of them.', key: const Key('coach-quiet-warning'), style: text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.error)),
                  ),
                Text('Most messages per day', style: text.titleSmall),
                const SizedBox(height: 8),
                SegmentedButton<int>(
                  key: const Key('coach-max'),
                  showSelectedIcon: false,
                  segments: const [ButtonSegment(value: 1, label: Text('1')), ButtonSegment(value: 2, label: Text('2')), ButtonSegment(value: 3, label: Text('3'))],
                  selected: {s.maxPerDay},
                  onSelectionChanged: (v) => _apply(s.copyWith(maxPerDay: v.first)),
                ),
                const SizedBox(height: 8),
                for (final k in coachKinds)
                  SwitchListTile(
                    key: Key('coach-kind-$k'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(_kindLabels[k]!),
                    value: s.kindOn(k),
                    onChanged: (v) => _apply(s.copyWith(kinds: {...s.kinds, k: v}..removeWhere((_, on) => on))),
                  ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const Key('coach-test'),
                  onPressed: () async {
                    await ref.read(coachServiceProvider).sendTest();
                    if (mounted) setState(() => _note = null);
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('A test message arrives in a few seconds.')));
                  },
                  icon: const Icon(Icons.send_outlined),
                  label: const Text('Send a test message'),
                ),
                const SizedBox(height: 12),
                Text(
                  'Limits: messages are planned on this phone from your own data and refreshed each time you open the app, so after a few days without opening it the Coach goes quiet. There are no Later or Start buttons on the message, only a tap to open Learivo.',
                  style: text.bodySmall,
                ),
              ],
            ]),
    );
  }
}
