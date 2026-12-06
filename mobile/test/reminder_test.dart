import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/data/reminder_service.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/domain/reminder.dart';

import 'focus_test.dart' show FakeAlerts;

void main() {
  const on = ReminderSettings(enabled: true, hour: 19, minute: 30);

  test('one reminder a day for a week; today is skipped once its time has passed', () {
    final morning = DateTime(2026, 12, 7, 8);
    final list = nextReminders(morning, on, practisedToday: false);
    expect(list, hasLength(7));
    expect(list.first, DateTime(2026, 12, 7, 19, 30));
    expect(list.last, DateTime(2026, 12, 13, 19, 30));

    final night = DateTime(2026, 12, 7, 21);
    expect(nextReminders(night, on, practisedToday: false).first, DateTime(2026, 12, 8, 19, 30));
  });

  test('already practised today skips only today; off gives nothing; month ends roll over', () {
    final morning = DateTime(2026, 12, 7, 8);
    expect(nextReminders(morning, on, practisedToday: true).first, DateTime(2026, 12, 8, 19, 30));
    expect(nextReminders(morning, const ReminderSettings(), practisedToday: false), isEmpty);
    final newYear = nextReminders(DateTime(2026, 12, 30, 8), on, practisedToday: false);
    expect(newYear[2], DateTime(2027, 1, 1, 19, 30));
  });

  test('stored settings are cleaned and the time reads in 12-hour form', () {
    expect(ReminderSettings.clean('junk').enabled, isFalse);
    final s = ReminderSettings.clean({'enabled': true, 'hour': 99, 'minute': -4});
    expect([s.enabled, s.hour, s.minute], [true, 23, 0]);
    expect(timeText(0, 5), '12:05 am');
    expect(timeText(12, 0), '12:00 pm');
    expect(timeText(19, 30), '7:30 pm');
  });

  test('refresh clears the week and schedules each remaining day with its own id', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final alerts = FakeAlerts();
    final svc = ReminderService(db, alerts, now: () => DateTime(2026, 12, 7, 8));
    await svc.save(on);
    expect((await svc.load()).minute, 30);
    await svc.refresh(await svc.load(), practisedToday: true);
    expect(alerts.cancelled, hasLength(7));
    expect(alerts.scheduled.map((a) => a.id), [7401, 7402, 7403, 7404, 7405, 7406]);
    expect(alerts.scheduled.first.at, DateTime(2026, 12, 8, 19, 30));

    alerts.scheduled.clear();
    await svc.refresh(const ReminderSettings(), practisedToday: false);
    expect(alerts.scheduled, isEmpty, reason: 'switching it off leaves no alert behind');
  });
}
