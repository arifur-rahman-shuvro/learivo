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
