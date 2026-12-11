import 'dart:async';
import '../../app/widgets/icon_badge.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../sync/sync_controller.dart';
import '../../domain/goals.dart';
import '../../domain/insights.dart' show dueForecast;
import '../../domain/widget_summary.dart';
import '../../platform/home_widget.dart';
import '../../domain/reminder.dart';
import '../../platform/notifier.dart';
import '../../app/theme.dart';
import '../../app/widgets/progress_ring.dart';
import '../../app/app_lock.dart';
import '../account/account_screen.dart';
import '../notes/notes_screen.dart';
import '../progress/achievements_screen.dart';
import '../focus/focus_screen.dart';
import '../games/games_screen.dart';
import 'exam_card.dart';
import '../practice/player_screen.dart';
import '../review/review_session_screen.dart';

/// Home: today's progress, streak, due cards and the way back into an unfinished session.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});
  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int _answered = 0, _goal = 20, _streak = 0, _due = 0;
  Attempt? _resume;
  ExamTarget _exam = const ExamTarget();
  int _examTotal = 0, _examSeen = 0;
  List<PlanDay> _plan = [];
  bool _loading = true;
  ReminderSettings _reminder = const ReminderSettings();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final ws = ref.read(workspaceRepositoryProvider);
    final answered = await ws.answeredToday();
    final goal = await ws.dailyGoal();
    final streak = await ws.currentStreak();
    final due = (await ref.read(reviewRepositoryProvider).due()).length;
    final resume = await ref.read(attemptsRepositoryProvider).inProgress();
    final exam = await ws.examTarget();
    final live = liveSubjects(exam.subjectIds, [for (final t in await ws.topSubjects()) t.id]);
    final scope = exam.date == null ? (total: 0, seen: 0) : await ws.examScope(live);
    final now = DateTime.now();
    var plan = <PlanDay>[];
    if (exam.date != null) {
      final dues = (await ref.read(statsRepositoryProvider).load()).dues;
      plan = weekPlan(exam.date, scope.total, scope.seen, dueForecast(dues, now), now);
    }
    final reminders = ref.read(reminderServiceProvider);
    final reminder = await reminders.load();
    if (reminder.enabled) await reminders.refresh(reminder, practisedToday: answered > 0);
    unawaited(ref.read(backgroundSyncProvider).ensure());
    // The home-screen widget shows the same three numbers. Never fails the screen.
    unawaited(ref.read(homeWidgetProvider).publish(WidgetSummary(due: due, streak: streak, answered: answered, goal: goal, day: WidgetSummary.dayOf(now))));
    if (!mounted) return;
    setState(() {
      _reminder = reminder;
      _exam = exam;
      _examTotal = scope.total;
      _examSeen = scope.seen;
      _plan = plan;
      _answered = answered;
      _goal = goal;
      _streak = streak;
      _due = due;
      _resume = resume;
      _loading = false;
    });
  }

  Future<void> _push(Widget screen) async {
    await Navigator.of(context, rootNavigator: true).push<void>(MaterialPageRoute(builder: (_) => screen));
    ref.read(syncControllerProvider.notifier).kick();
    await _load();
  }

  Future<void> _editExam() async {
    final saved = await showDialog<bool>(context: context, builder: (_) => ExamDialog(exam: _exam));
    if (saved == true) {
      ref.read(syncControllerProvider.notifier).kick();
      await _load();
    }
  }

  Future<void> _editGoal() async {
    final c = TextEditingController(text: '$_goal');
    final n = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Daily goal'),
        content: TextField(
          controller: c,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Questions per day (1 to 500)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final v = int.tryParse(c.text.trim());
              if (v != null && v >= 1 && v <= 500) Navigator.pop(ctx, v);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (n == null) return;
    await ref.read(workspaceRepositoryProvider).setDailyGoal(n);
    ref.read(syncControllerProvider.notifier).kick();
    await _load();
  }

  Future<void> _applyReminder(ReminderSettings s) async {
    final svc = ref.read(reminderServiceProvider);
    await svc.save(s);
    await svc.refresh(s, practisedToday: _answered > 0);
    if (mounted) setState(() => _reminder = s);
  }

  Future<void> _setReminder(bool on) async {
    if (on) {
      var allowed = false;
      try {
        allowed = await ref.read(notifierProvider).requestPermission();
      } catch (_) {}
      if (!allowed) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Alerts are off. Turn on notifications for Learivo in the phone settings, then try again.')));
        }
        return;
      }
    }
    await _applyReminder(_reminder.copyWith(enabled: on));
  }

  Future<void> _setLock(bool on) async {
    final r = await ref.read(appLockProvider.notifier).setEnabled(on);
    if (!mounted || r == LockToggle.done) return;
    final msg = r == LockToggle.notSupported
        ? 'Set a screen lock (PIN, pattern or fingerprint) in the phone settings first.'
        : 'The app lock was not changed.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: _reminder.hour, minute: _reminder.minute));
    if (t == null) return;
    await _applyReminder(_reminder.copyWith(hour: t.hour, minute: t.minute));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(syncControllerProvider.select((s) => s.generation), (_, _) => _load());
    final text = Theme.of(context).textTheme;
    final done = _answered >= _goal;
    return Scaffold(
      appBar: AppBar(title: const Text('Home'), actions: [
        IconButton(
          key: const Key('open-account'),
          tooltip: 'Account',
          icon: const Icon(Icons.account_circle_outlined),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AccountScreen())),
        ),
      ]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () async {
                ref.read(syncControllerProvider.notifier).kick();
                await _load();
              },
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(children: [
                      ProgressRing(
                        key: const Key('today-ring'),
                        value: _goal == 0 ? 0 : _answered / _goal,
                        child: Icon(done ? Icons.check_rounded : Icons.bolt_rounded, color: context.tokens.accent),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Today', style: text.labelLarge?.copyWith(color: context.tokens.textMuted)),
                          Text('$_answered of $_goal answered', style: text.titleLarge),
                          Text(done ? 'Goal reached. Well done.' : '${_goal - _answered} to go.'),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(onPressed: _editGoal, style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(48, 40)), child: const Text('Change goal')),
                          ),
                        ]),
                      ),
                    ]),
                  ),
                ),
                ExamCard(exam: _exam, total: _examTotal, seen: _examSeen, plan: _plan, now: DateTime.now(), onEdit: _editExam),
                Card(
                  child: SwitchListTile(
                    key: const Key('lock-switch'),
                    secondary: const Icon(Icons.lock_outline),
                    title: const Text('App lock'),
                    subtitle: const Text('Ask for your fingerprint, face or phone PIN when you open the app after being away.'),
                    value: ref.watch(appLockProvider).enabled,
                    onChanged: _setLock,
                  ),
                ),
                Card(
                  child: SwitchListTile(
                    key: const Key('reminder-switch'),
                    secondary: const Icon(Icons.notifications_outlined),
                    title: const Text('Daily study reminder'),
                    subtitle: Text(_reminder.enabled ? 'Every day at ${timeText(_reminder.hour, _reminder.minute)}. Tap to change the time.' : 'Off'),
                    value: _reminder.enabled,
                    onChanged: _setReminder,
                  ),
                ),
                if (_reminder.enabled)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const Key('reminder-time'),
                      onPressed: _pickTime,
                      icon: const Icon(Icons.schedule),
                      label: Text('Reminder time: ${timeText(_reminder.hour, _reminder.minute)}'),
                    ),
                  ),
                Card(
                  child: ListTile(
                    key: const Key('open-focus'),
                    leading: IconBadge(icon: Icons.timer_outlined),
                    title: const Text('Focus timer'),
                    subtitle: const Text('Pomodoro, stopwatch or countdown. Study time is saved.'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context, rootNavigator: true).push<void>(MaterialPageRoute(builder: (_) => const FocusScreen())),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: IconBadge(icon: Icons.local_fire_department_outlined),
                    title: Text(_streak == 0 ? 'No streak yet' : '$_streak day${_streak == 1 ? '' : 's'} in a row'),
                    subtitle: Text(_streak == 0 ? 'Answer a question today to start one.' : 'Keep it going today.'),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: IconBadge(icon: Icons.replay),
                    title: Text(_due == 0 ? 'No cards due' : '$_due card${_due == 1 ? '' : 's'} due'),
                    trailing: FilledButton(
                      onPressed: _due == 0 ? null : () => _push(const ReviewSessionScreen()),
                      child: const Text('Start review'),
                    ),
                  ),
                ),
                if (_resume != null)
                  Card(
                    child: ListTile(
                      leading: IconBadge(icon: Icons.play_circle_outline),
                      title: const Text('Resume your session'),
                      subtitle: Text('${_resume!.questionCount} questions'),
                      onTap: () => _push(PlayerScreen(attemptId: _resume!.id)),
                    ),
                  ),
                Card(
                  child: ListTile(
                    leading: IconBadge(icon: Icons.emoji_events_outlined),
                    title: const Text('Achievements'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _push(const AchievementsScreen()),
                  ),
                ),
                Card(
                  child: ListTile(
                    leading: IconBadge(icon: Icons.sticky_note_2_outlined),
                    title: const Text('Notes'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _push(const NotesScreen()),
                  ),
                ),
                Card(
                  child: ListTile(
                    key: const Key('open-games'),
                    leading: IconBadge(icon: Icons.sports_esports_outlined),
                    title: const Text('Games'),
                    subtitle: const Text('Brain Gym and Break Room'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _push(const GamesScreen()),
                  ),
                ),
              ]),
            ),
    );
  }
}
