// Port of the web focus timer engine (focus/domain/engine.ts). It holds no clock of its own:
// every function is given "now", and time is worked out from timestamps, so it stays right after
// the phone slept or the app was closed. Tested against fixtures made by the web code.
import 'dart:math' as math;

import 'js_math.dart';

enum TimerMode { pomodoro, stopwatch, countdown, custom }

enum Phase { focus, short, long }

const minSessionSeconds = 60;
const maxSessionSeconds = 86400;

class TimerPlan {
  const TimerPlan({
    this.mode = TimerMode.pomodoro,
    this.focusMin = 25,
    this.shortMin = 5,
    this.longMin = 15,
    this.cycles = 4,
    this.autoBreak = true,
    this.autoFocus = false,
  });
  final TimerMode mode;
  final int focusMin, shortMin, longMin, cycles;
  final bool autoBreak, autoFocus;

  TimerPlan copyWith({TimerMode? mode, int? focusMin}) => TimerPlan(
        mode: mode ?? this.mode,
        focusMin: focusMin ?? this.focusMin,
        shortMin: shortMin,
        longMin: longMin,
        cycles: cycles,
        autoBreak: autoBreak,
        autoFocus: autoFocus,
      );

  Map<String, dynamic> toJson() => {
        'mode': mode.name,
        'focusMin': focusMin,
        'shortMin': shortMin,
        'longMin': longMin,
        'cycles': cycles,
        'autoBreak': autoBreak,
        'autoFocus': autoFocus,
      };

  @override
  bool operator ==(Object other) => other is TimerPlan && other.toString() == toString();
  @override
  int get hashCode => toString().hashCode;
  @override
  String toString() => '$mode $focusMin $shortMin $longMin $cycles $autoBreak $autoFocus';
}

/// What is on the timer right now. Plain data so it can be stored and restored.
class ActiveTimer {
  const ActiveTimer({
    required this.id,
    required this.plan,
    required this.phase,
    required this.done,
    required this.startedAt,
    required this.runningSince,
    required this.carriedMs,
  });
  final String id;
  final TimerPlan plan;
  final Phase phase;
  final int done;
  final int startedAt;

  /// When it last started running; null while paused.
  final int? runningSince;

  /// Milliseconds that ran before [runningSince].
  final int carriedMs;

  ActiveTimer copyWith({String? id, int? startedAt, int? runningSince, bool clearRunning = false, int? carriedMs, Phase? phase, int? done}) => ActiveTimer(
        id: id ?? this.id,
        plan: plan,
        phase: phase ?? this.phase,
        done: done ?? this.done,
        startedAt: startedAt ?? this.startedAt,
        runningSince: clearRunning ? null : (runningSince ?? this.runningSince),
        carriedMs: carriedMs ?? this.carriedMs,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'plan': plan.toJson(),
        'phase': phase.name,
        'done': done,
        'startedAt': startedAt,
        'runningSince': runningSince,
        'carriedMs': carriedMs,
      };
}

/// A finished focus session, ready to save. Breaks never become records.
class FocusRecord {
  const FocusRecord({
    required this.id,
    required this.kind,
    required this.status,
    required this.startedAt,
    required this.endedAt,
    required this.focusSeconds,
    required this.plannedSeconds,
    required this.localDay,
  });
  final String id;
  final TimerMode kind;

  /// completed, interrupted or cancelled.
  final String status;
  final DateTime startedAt, endedAt;
  final int focusSeconds;
  final int? plannedSeconds;
  final String localDay;
}

int _minutesToMs(int min) => jsRound(min * 60000.0).toInt();

int _breakMin(ActiveTimer t) => t.phase == Phase.long ? t.plan.longMin : t.plan.shortMin;

int? plannedMs(ActiveTimer t) {
  if (t.plan.mode == TimerMode.stopwatch) return t.phase == Phase.focus ? null : _minutesToMs(_breakMin(t));
  if (t.phase == Phase.focus) return _minutesToMs(t.plan.focusMin);
  return _minutesToMs(_breakMin(t));
}

/// Time that has really run. A clock that jumped backwards adds nothing and never subtracts.
int elapsedMs(ActiveTimer t, int now) {
  final running = t.runningSince == null ? 0 : math.max(0, now - t.runningSince!);
  final total = t.carriedMs + running;
  final plan = plannedMs(t);
  return math.min(plan ?? maxSessionSeconds * 1000, math.max(0, total));
}

int? remainingMs(ActiveTimer t, int now) {
  final plan = plannedMs(t);
  return plan == null ? null : math.max(0, plan - elapsedMs(t, now));
}

/// 0 to 1. A stopwatch has no end, so it fills once an hour.
double progress(ActiveTimer t, int now) {
  final plan = plannedMs(t) ?? 3600000;
  final e = plannedMs(t) == null ? elapsedMs(t, now) % 3600000 : elapsedMs(t, now);
  return math.min(1, e / plan);
}

bool isRunning(ActiveTimer t) => t.runningSince != null;

bool isFinished(ActiveTimer t, int now) {
  final plan = plannedMs(t);
  return plan != null && elapsedMs(t, now) >= plan;
}

/// The moment a running phase reached its end (used when the app was closed past that point).
int? endedAtMs(ActiveTimer t) {
  final plan = plannedMs(t);
  if (plan == null || t.runningSince == null) return null;
  return t.runningSince! + math.max(0, plan - t.carriedMs);
}

ActiveTimer startTimer(TimerPlan plan, int now, String id) =>
    ActiveTimer(id: id, plan: plan, phase: Phase.focus, done: 0, startedAt: now, runningSince: now, carriedMs: 0);

ActiveTimer pauseTimer(ActiveTimer t, int now) =>
    t.runningSince == null ? t : t.copyWith(carriedMs: elapsedMs(t, now), clearRunning: true);

ActiveTimer resumeTimer(ActiveTimer t, int now) =>
    t.runningSince != null || isFinished(t, now) ? t : t.copyWith(runningSince: now);

/// Back to zero, paused, same phase. The session id is renewed.
ActiveTimer resetTimer(ActiveTimer t, int now, String id) => t.copyWith(id: id, startedAt: now, clearRunning: true, carriedMs: 0);

ActiveTimer restartTimer(ActiveTimer t, int now, String id) => resetTimer(t, now, id).copyWith(runningSince: now);

String _two(int n) => n.toString().padLeft(2, '0');

String localDayOf(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';
}

/// Turns the focus phase into a record. Only focus time that really ran is counted. Under a minute
/// is "cancelled"; a phase cut short is "interrupted"; one that ran to its end (or a stopwatch
/// finished on purpose) is "completed".
FocusRecord? toRecord(ActiveTimer t, int now, {required bool finished}) {
  if (t.phase != Phase.focus) return null;
  final seconds = math.min(maxSessionSeconds, elapsedMs(t, now) ~/ 1000);
  final plan = plannedMs(t);
  final ranToEnd = plan != null && elapsedMs(t, now) >= plan;
  final String status;
  if (seconds < minSessionSeconds) {
    status = 'cancelled';
  } else if (ranToEnd || (plan == null && !finished)) {
    status = 'completed';
  } else {
    status = 'interrupted';
  }
  final end = math.max(t.startedAt, now);
  return FocusRecord(
    id: t.id,
    kind: t.plan.mode,
    status: status,
    startedAt: DateTime.fromMillisecondsSinceEpoch(t.startedAt, isUtc: true),
    endedAt: DateTime.fromMillisecondsSinceEpoch(end, isUtc: true),
    focusSeconds: seconds,
    plannedSeconds: plan == null ? null : jsRound(plan / 1000).toInt(),
    localDay: localDayOf(t.startedAt),
  );
}

class Step {
  const Step(this.next, this.record);

  /// The timer after the step; null when the run is over.
  final ActiveTimer? next;

  /// The session to save, if a focus phase just ended.
  final FocusRecord? record;
}

ActiveTimer _nextFocus(ActiveTimer t, int now, String id, bool run) => ActiveTimer(
      id: id,
      plan: t.plan,
      phase: Phase.focus,
      done: t.done,
      startedAt: now,
      runningSince: run ? now : null,
      carriedMs: 0,
    );

/// The phase ran its full time: save the focus session and move on.
Step finishPhase(ActiveTimer t, int now, String newId) {
  final at = endedAtMs(t) ?? now;
  final record = toRecord(t, math.min(now, at), finished: true);
  if (t.plan.mode == TimerMode.stopwatch || t.plan.mode == TimerMode.countdown) return Step(null, record);
  if (t.phase == Phase.focus) {
    final done = t.done + 1;
    final phase = done % math.max(1, t.plan.cycles) == 0 ? Phase.long : Phase.short;
    return Step(
      ActiveTimer(id: newId, plan: t.plan, phase: phase, done: done, startedAt: now, runningSince: t.plan.autoBreak ? now : null, carriedMs: 0),
      record,
    );
  }
  return Step(_nextFocus(t, now, newId, t.plan.autoFocus), null);
}

/// Skip the rest of a break and get the next focus ready (paused, one tap to start).
ActiveTimer skipBreak(ActiveTimer t, int now, String newId) => t.phase == Phase.focus ? t : _nextFocus(t, now, newId, false);

/// Skip ahead from a focus phase: saves what was done, then offers the break.
Step nextSession(ActiveTimer t, int now, String newId) {
  if (t.phase != Phase.focus) return Step(skipBreak(t, now, newId), null);
  final record = toRecord(t, now, finished: false);
  if (t.plan.mode == TimerMode.stopwatch || t.plan.mode == TimerMode.countdown) return Step(null, record);
  final done = t.done + (record != null && record.status != 'cancelled' ? 1 : 0);
  final phase = done > 0 && done % math.max(1, t.plan.cycles) == 0 ? Phase.long : Phase.short;
  return Step(ActiveTimer(id: newId, plan: t.plan, phase: phase, done: done, startedAt: now, runningSince: null, carriedMs: 0), record);
}

/// The student ends the run: whatever focus time ran is saved.
FocusRecord? stopTimer(ActiveTimer t, int now) => toRecord(t, now, finished: false);

/// "25:00", or "1:05:09" from an hour.
String clock(int ms, {bool up = false}) {
  final total = math.max(0, up ? (ms / 1000).ceil() : ms ~/ 1000);
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  return h > 0 ? '$h:${_two(m)}:${_two(s)}' : '${_two(m)}:${_two(s)}';
}

/// "1h 05m", "25 min", "40 s" for totals.
String duration(num seconds) {
  final s = math.max(0, jsRound(seconds.toDouble()).toInt());
  if (s < 60) return '$s s';
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  if (h == 0) return '$m min';
  return '${h}h ${_two(m)}m';
}

int? _num(Object? v) => v is num && v.isFinite ? v.toInt() : null;

TimerPlan? cleanPlan(Object? raw) {
  if (raw is! Map) return null;
  final mode = TimerMode.values.where((m) => m.name == raw['mode']);
  if (mode.isEmpty) return null;
  int n(Object? v, int lo, int hi, int d) => v is num && v.isFinite ? math.min(hi, math.max(lo, jsRound(v.toDouble()).toInt())) : d;
  return TimerPlan(
    mode: mode.first,
    focusMin: n(raw['focusMin'], 1, 600, 25),
    shortMin: n(raw['shortMin'], 1, 120, 5),
    longMin: n(raw['longMin'], 1, 180, 15),
    cycles: n(raw['cycles'], 1, 12, 4),
    autoBreak: raw['autoBreak'] != false,
    autoFocus: raw['autoFocus'] == true,
  );
}

/// Checks a restored object before trusting it (storage can hold anything).
ActiveTimer? cleanActive(Object? raw) {
  if (raw is! Map) return null;
  final plan = cleanPlan(raw['plan']);
  final startedAt = raw['startedAt'] is num && (raw['startedAt'] as num).isFinite ? (raw['startedAt'] as num).toInt() : null;
  final carried = raw['carriedMs'] is num && (raw['carriedMs'] as num).isFinite ? (raw['carriedMs'] as num).toDouble() : null;
  final done = raw['done'] is num && (raw['done'] as num).isFinite ? (raw['done'] as num).toDouble() : null;
  final running = raw['runningSince'] == null ? null : _num(raw['runningSince']);
  final phases = Phase.values.where((p) => p.name == raw['phase']);
  final id = raw['id'];
  if (id is! String || id.length < 8 || plan == null || phases.isEmpty || startedAt == null || carried == null || carried < 0 || done == null || done < 0) return null;
  if (raw['runningSince'] != null && running == null) return null;
  return ActiveTimer(id: id, plan: plan, phase: phases.first, done: done.floor(), startedAt: startedAt, runningSince: running, carriedMs: carried.toInt());
}

/// Monday of the week that holds this day (YYYY-MM-DD).
String weekStartOf(String day) {
  final p = day.split('-').map(int.parse).toList();
  final d = DateTime(p[0], p[1], p[2]);
  final back = (d.weekday + 6) % 7; // Monday = 0
  final m = DateTime(d.year, d.month, d.day - back);
  return '${m.year.toString().padLeft(4, '0')}-${_two(m.month)}-${_two(m.day)}';
}

/// Study time from saved sessions. Cancelled ones (under a minute) never count.
class FocusTotals {
  const FocusTotals(this.today, this.week, this.total, this.sessions);
  final int today, week, total, sessions;
}

FocusTotals focusTotals(Iterable<({String day, String status, int seconds})> sessions, String today) {
  final ws = weekStartOf(today);
  var t = 0, w = 0, all = 0, n = 0;
  for (final s in sessions) {
    if (s.status == 'cancelled') continue;
    n++;
    all += s.seconds;
    if (s.day == today) t += s.seconds;
    if (s.day.compareTo(ws) >= 0 && s.day.compareTo(today) <= 0) w += s.seconds;
  }
  return FocusTotals(t, w, all, n);
}
