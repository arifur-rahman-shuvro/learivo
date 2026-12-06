/// A daily study reminder, as the student set it. Kept on this phone.
class ReminderSettings {
  const ReminderSettings({this.enabled = false, this.hour = 19, this.minute = 0});
  final bool enabled;
  final int hour, minute;

  ReminderSettings copyWith({bool? enabled, int? hour, int? minute}) =>
      ReminderSettings(enabled: enabled ?? this.enabled, hour: hour ?? this.hour, minute: minute ?? this.minute);

  Map<String, dynamic> toJson() => {'enabled': enabled, 'hour': hour, 'minute': minute};

  /// Checks stored data before trusting it.
  static ReminderSettings clean(Object? raw) {
    if (raw is! Map) return const ReminderSettings();
    int n(Object? v, int lo, int hi, int d) => v is num && v.isFinite ? v.toInt().clamp(lo, hi) : d;
    return ReminderSettings(enabled: raw['enabled'] == true, hour: n(raw['hour'], 0, 23, 19), minute: n(raw['minute'], 0, 59, 0));
  }
}

/// The next reminder times: one a day for [days] days, none in the past. Today's is skipped when the
/// student has already practised today. Each is worked out on the phone's own calendar, so a clock
/// change (daylight saving) never moves them.
List<DateTime> nextReminders(DateTime now, ReminderSettings s, {required bool practisedToday, int days = 7}) {
  if (!s.enabled) return const [];
  final out = <DateTime>[];
  for (var i = 0; i < days; i++) {
    final at = DateTime(now.year, now.month, now.day + i, s.hour, s.minute);
    if (!at.isAfter(now)) continue;
    if (i == 0 && practisedToday) continue;
    out.add(at);
  }
  return out;
}

String timeText(int hour, int minute) {
  final h12 = hour % 12 == 0 ? 12 : hour % 12;
  return '$h12:${minute.toString().padLeft(2, '0')} ${hour < 12 ? 'am' : 'pm'}';
}
