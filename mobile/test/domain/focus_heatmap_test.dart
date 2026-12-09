import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/domain/focus_heatmap.dart';

void main() {
  // 2026-12-09 is a Wednesday.
  ({String day, String status, int seconds}) s(String day, int seconds, [String status = 'completed']) => (day: day, status: status, seconds: seconds);

  test('12 weeks of 7 days, Monday first, ending with this week; future days are empty', () {
    final h = focusHeatmap([s('2026-12-09', 600)], '2026-12-09');
    expect(h, hasLength(12));
    expect(h.every((w) => w.length == 7), isTrue);
    expect(h.first.first.day, '2026-09-21'); // Monday, 11 weeks before this week's Monday (2026-12-07)
    expect(h.last.first.day, '2026-12-07');
    expect(h.last[2].day, '2026-12-09');
    expect(h.last[3].seconds, 0);
    expect(h.last[3].level, 0);
  });

  test('levels are quarters of the busiest day; cancelled sessions and empty days are level 0', () {
    final h = focusHeatmap([
      s('2026-12-07', 4000),
      s('2026-12-08', 1000),
      s('2026-12-08', 500),
      s('2026-12-09', 100),
      s('2026-12-06', 9999, 'cancelled'),
    ], '2026-12-09');
    final week = h.last;
    expect(week[0].level, 4); // the busiest day
    expect(week[1].seconds, 1500);
    expect(week[1].level, 2); // 1500 / 4000 = 0.375 -> 2
    expect(week[2].level, 1);
    expect(h[10][6].day, '2026-12-06');
    expect(h[10][6].seconds, 0);
  });

  test('no sessions at all gives an all-empty grid', () {
    final h = focusHeatmap(const [], '2026-12-09');
    expect(h.expand((w) => w).every((c) => c.level == 0 && c.seconds == 0), isTrue);
  });
}
