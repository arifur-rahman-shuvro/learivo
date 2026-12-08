import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/focus_days.dart';

void main() {
  ({String day, String status, int seconds}) s(String d, int sec, [String st = 'completed']) => (day: d, status: st, seconds: sec);

  test('seven days, oldest first, empty days are zero, cancelled never counts', () {
    final r = focusLastDays([s('2026-12-08', 1500), s('2026-12-08', 600), s('2026-12-06', 300), s('2026-12-07', 900, 'cancelled'), s('2026-11-01', 999)], '2026-12-08');
    expect(r.length, 7);
    expect(r.first.day, '2026-12-02');
    expect(r.last, (day: '2026-12-08', seconds: 2100));
    expect(r.firstWhere((d) => d.day == '2026-12-06').seconds, 300);
    expect(r.firstWhere((d) => d.day == '2026-12-07').seconds, 0);
    expect(r.fold<int>(0, (a, d) => a + d.seconds), 2400, reason: 'older sessions are outside the window');
  });

  test('crosses a month and a year boundary', () {
    final r = focusLastDays([s('2025-12-31', 60)], '2026-01-02');
    expect(r.map((d) => d.day), ['2025-12-27', '2025-12-28', '2025-12-29', '2025-12-30', '2025-12-31', '2026-01-01', '2026-01-02']);
    expect(r[4].seconds, 60);
  });

  test('weekday letters', () {
    expect(weekdayLetter('2026-12-07'), 'M'); // Monday
    expect(weekdayLetter('2026-12-13'), 'S'); // Sunday
    expect(weekdayLetter('2026-12-11'), 'F');
  });
}
