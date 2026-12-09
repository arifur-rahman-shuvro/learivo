import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/focus_days.dart';

void main() {
  moreTests();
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

void moreTests() {
  ({String day, String status, int seconds}) s(String d, int sec, [String st = 'completed']) => (day: d, status: st, seconds: sec);

  test('weeks start on Monday, sum their days, skip cancelled, 12 by default', () {
    // 2026-12-09 is a Wednesday; its week starts Monday 2026-12-07.
    final r = focusLastWeeks([s('2026-12-07', 100), s('2026-12-13', 50), s('2026-12-06', 30), s('2026-12-08', 999, 'cancelled')], '2026-12-09');
    expect(r, hasLength(12));
    expect(r.last, (day: '2026-12-07', seconds: 150)); // Mon and Sun of the same week
    expect(r[10], (day: '2026-11-30', seconds: 30)); // Sunday 12-06 belongs to the week before
    expect(r.first.day, '2026-09-21');
  });

  test('months cross a year boundary and use the first of the month as the label day', () {
    final r = focusLastMonths([s('2026-01-15', 60), s('2025-12-31', 40), s('2025-02-01', 7)], '2026-01-20', months: 3);
    expect(r.map((e) => e.day), ['2025-11-01', '2025-12-01', '2026-01-01']);
    expect(r.map((e) => e.seconds), [0, 40, 60]);
    expect(monthShort('2025-12-01'), 'Dec');
  });
}
