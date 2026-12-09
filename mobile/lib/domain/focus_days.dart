/// Study seconds for each of the last [days] days ending on [today] (YYYY-MM-DD), oldest first.
/// Days with no session are included with 0. Cancelled sessions never count, as in the totals.
List<({String day, int seconds})> focusLastDays(Iterable<({String day, String status, int seconds})> sessions, String today, {int days = 7}) {
  String two(int n) => n.toString().padLeft(2, '0');
  final p = today.split('-').map(int.parse).toList();
  final list = <({String day, int seconds})>[];
  for (var i = days - 1; i >= 0; i--) {
    final d = DateTime(p[0], p[1], p[2] - i);
    final key = '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}';
    var sum = 0;
    for (final s in sessions) {
      if (s.status != 'cancelled' && s.day == key) sum += s.seconds;
    }
    list.add((day: key, seconds: sum));
  }
  return list;
}

/// Short weekday letter for a YYYY-MM-DD day: M T W T F S S.
String weekdayLetter(String day) {
  final p = day.split('-').map(int.parse).toList();
  return 'MTWTFSS'[(DateTime(p[0], p[1], p[2]).weekday + 6) % 7];
}

String _two(int n) => n.toString().padLeft(2, '0');
String _dayKey(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

/// Study seconds for each of the last [weeks] weeks (Monday start, the week of [today] last).
/// `day` is the Monday of the week. Cancelled sessions never count. Same as the web's weekly chart.
List<({String day, int seconds})> focusLastWeeks(Iterable<({String day, String status, int seconds})> sessions, String today, {int weeks = 12}) {
  final p = today.split('-').map(int.parse).toList();
  final t = DateTime(p[0], p[1], p[2]);
  final monday = DateTime(t.year, t.month, t.day - (t.weekday - 1));
  final sums = <String, int>{};
  for (final s in sessions) {
    if (s.status == 'cancelled') continue;
    final q = s.day.split('-').map(int.parse).toList();
    final d = DateTime(q[0], q[1], q[2]);
    final key = _dayKey(DateTime(d.year, d.month, d.day - (d.weekday - 1)));
    sums[key] = (sums[key] ?? 0) + s.seconds;
  }
  return [
    for (var i = 0; i < weeks; i++)
      () {
        final key = _dayKey(DateTime(monday.year, monday.month, monday.day - 7 * (weeks - 1 - i)));
        return (day: key, seconds: sums[key] ?? 0);
      }(),
  ];
}

/// Study seconds for each of the last [months] calendar months; `day` is the first of the month.
List<({String day, int seconds})> focusLastMonths(Iterable<({String day, String status, int seconds})> sessions, String today, {int months = 12}) {
  final p = today.split('-').map(int.parse).toList();
  final sums = <String, int>{};
  for (final s in sessions) {
    if (s.status == 'cancelled') continue;
    final ym = s.day.substring(0, 7);
    sums[ym] = (sums[ym] ?? 0) + s.seconds;
  }
  return [
    for (var i = 0; i < months; i++)
      () {
        final d = DateTime(p[0], p[1] - (months - 1 - i), 1);
        final key = _dayKey(d);
        return (day: key, seconds: sums[key.substring(0, 7)] ?? 0);
      }(),
  ];
}

const _monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// Short month name for a YYYY-MM-DD day: Jan, Feb, ...
String monthShort(String day) => _monthNames[int.parse(day.split('-')[1]) - 1];
