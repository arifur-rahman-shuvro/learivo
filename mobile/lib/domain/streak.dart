/// Port of dayKey and streak in src/modules/workspace/domain/insights.ts.

/// "2026-12-05" in the student's own time zone.
String dayKey(DateTime d) {
  final x = d.toLocal();
  String p(int n) => n.toString().padLeft(2, '0');
  return '${x.year}-${p(x.month)}-${p(x.day)}';
}

String _shiftDay(String key, int days) {
  final parts = key.split('-').map(int.parse).toList();
  return dayKey(DateTime(parts[0], parts[1], parts[2] + days, 12));
}

/// Days in a row with at least one answer, counting back from today. A streak that was alive
/// yesterday still counts today, so it is not shown as lost before the student has studied.
int streak(Set<String> activeDays, DateTime today) {
  var key = dayKey(today);
  if (!activeDays.contains(key)) key = _shiftDay(key, -1);
  var n = 0;
  while (activeDays.contains(key)) {
    n++;
    key = _shiftDay(key, -1);
  }
  return n;
}
