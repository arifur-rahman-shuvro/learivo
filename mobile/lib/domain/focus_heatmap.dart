/// One square of the study heatmap. [level] is 0 (no study) to 4 (the busiest day).
typedef HeatCell = ({String day, int seconds, int level});

String _key(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Weeks as columns, Monday first, the last [weeks] weeks ending with the week of [today]
/// (YYYY-MM-DD). Same rules as the web app: cancelled sessions do not count, days after today are 0,
/// and the level is the day's share of the busiest day in the whole history (rounded up to quarters).
List<List<HeatCell>> focusHeatmap(Iterable<({String day, String status, int seconds})> sessions, String today, {int weeks = 12}) {
  final p = today.split('-').map(int.parse).toList();
  final t = DateTime(p[0], p[1], p[2]);
  final monday = DateTime(t.year, t.month, t.day - (t.weekday - 1));
  final first = DateTime(monday.year, monday.month, monday.day - 7 * (weeks - 1));
  final sums = <String, int>{};
  for (final s in sessions) {
    if (s.status == 'cancelled') continue;
    sums[s.day] = (sums[s.day] ?? 0) + s.seconds;
  }
  final max = sums.values.fold<int>(0, (m, v) => v > m ? v : m);
  int level(int s) => s <= 0 || max == 0 ? 0 : ((s / max) * 4).ceil().clamp(1, 4);
  final todayKey = _key(t);
  return [
    for (var w = 0; w < weeks; w++)
      [
        for (var d = 0; d < 7; d++)
          () {
            final day = _key(DateTime(first.year, first.month, first.day + w * 7 + d));
            final seconds = day.compareTo(todayKey) > 0 ? 0 : (sums[day] ?? 0);
            return (day: day, seconds: seconds, level: level(seconds));
          }(),
      ],
  ];
}
