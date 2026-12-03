import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/models/reminder_item.dart';
import 'package:mental_zen/services/reminder_planner.dart';

ReminderItem _reminder(String id, int hour, {bool enabled = true}) {
  return ReminderItem(
    id: id,
    title: id,
    localDate: '2026-12-03',
    hour: hour,
    minute: 0,
    enabled: enabled,
    type: 'mood',
  );
}

Map<String, SuppressionReason?> _plan(
  List<ReminderItem> items, {
  bool remindersEnabled = true,
  int dailyCap = 2,
}) {
  return {
    for (final p in ReminderPlanner.plan(
      items: items,
      remindersEnabled: remindersEnabled,
      quietStart: 22,
      quietEnd: 7,
      dailyCap: dailyCap,
    ))
      p.item.id: p.suppressedBy,
  };
}

void main() {
  group('Reminder planner (notification fatigue)', () {
    test('delivers reminders under the cap and outside quiet hours', () {
      final plan = _plan([_reminder('a', 9), _reminder('b', 19)]);
      expect(plan['a'], isNull);
      expect(plan['b'], isNull);
    });

    test('boundary: the reminder after the cap is suppressed', () {
      final plan = _plan(
        [_reminder('late', 20), _reminder('early', 8), _reminder('mid', 13)],
      );
      // Earliest two win regardless of list order.
      expect(plan['early'], isNull);
      expect(plan['mid'], isNull);
      expect(plan['late'], SuppressionReason.dailyCap);
    });

    test('quiet hours suppress without using up the cap', () {
      final plan = _plan(
        [_reminder('night', 23), _reminder('a', 9), _reminder('b', 19)],
      );
      expect(plan['night'], SuppressionReason.quietHours);
      expect(plan['a'], isNull);
      expect(plan['b'], isNull);
    });

    test('quiet hours edges: 22:00 is quiet, 07:00 is not', () {
      final plan = _plan([_reminder('start', 22), _reminder('end', 7)]);
      expect(plan['start'], SuppressionReason.quietHours);
      expect(plan['end'], isNull);
    });

    test('reminders off in preferences suppresses everything', () {
      final plan = _plan([_reminder('a', 9)], remindersEnabled: false);
      expect(plan['a'], SuppressionReason.remindersOff);
    });

    test('disabled reminders are skipped and do not count toward the cap', () {
      final plan = _plan(
        [_reminder('off', 8, enabled: false), _reminder('a', 9), _reminder('b', 10)],
      );
      expect(plan['off'], isNull);
      expect(plan['a'], isNull);
      expect(plan['b'], isNull);
    });

    test('a cap of 0 suppresses every reminder', () {
      final plan = _plan([_reminder('a', 9)], dailyCap: 0);
      expect(plan['a'], SuppressionReason.dailyCap);
    });

    test('push is blocked in quiet hours and once the cap is used', () {
      bool allow(int hour, int delivered) => ReminderPlanner.allowPush(
            hour: hour,
            remindersEnabled: true,
            quietStart: 22,
            quietEnd: 7,
            dailyCap: 2,
            deliveredToday: delivered,
          );
      expect(allow(19, 1), isTrue);
      expect(allow(19, 2), isFalse);
      expect(allow(23, 0), isFalse);
      expect(allow(3, 0), isFalse);
    });
  });
}
