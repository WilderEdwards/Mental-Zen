import 'package:mental_zen/models/reminder_item.dart';

/// ============================================================================
/// Reminder Planner (notification-fatigue rules)
/// ============================================================================
/// Pure, testable decision of which reminders are actually delivered. Used by
/// the Reminders screen (to explain suppression), the local scheduler and the
/// push handler, so all three always agree.
///
/// Rules, in order:
///   1. Reminders off in preferences  -> everything suppressed.
///   2. Disabled reminder             -> not delivered (no reason shown).
///   3. Inside quiet hours            -> suppressed, does NOT use the cap.
///   4. Earliest reminders win the daily cap; later ones are suppressed.
/// ============================================================================
enum SuppressionReason { remindersOff, quietHours, dailyCap }

class PlannedReminder {
  const PlannedReminder(this.item, {this.suppressedBy});

  final ReminderItem item;
  final SuppressionReason? suppressedBy;

  bool get delivers => item.enabled && suppressedBy == null;
}

class ReminderPlanner {
  ReminderPlanner._();

  /// Plans one day of reminders. [items] may be in any order.
  static List<PlannedReminder> plan({
    required List<ReminderItem> items,
    required bool remindersEnabled,
    required int quietStart,
    required int quietEnd,
    required int dailyCap,
  }) {
    final sorted = [...items]
      ..sort((a, b) => (a.hour * 60 + a.minute) - (b.hour * 60 + b.minute));
    var delivered = 0;
    return [
      for (final item in sorted)
        PlannedReminder(
          item,
          suppressedBy: _reasonFor(
            item,
            remindersEnabled: remindersEnabled,
            quietStart: quietStart,
            quietEnd: quietEnd,
            capReached: () => delivered >= dailyCap,
            onDeliver: () => delivered++,
          ),
        ),
    ];
  }

  static SuppressionReason? _reasonFor(
    ReminderItem item, {
    required bool remindersEnabled,
    required int quietStart,
    required int quietEnd,
    required bool Function() capReached,
    required void Function() onDeliver,
  }) {
    if (!item.enabled) return null;
    if (!remindersEnabled) return SuppressionReason.remindersOff;
    if (item.isInQuietHours(quietStart: quietStart, quietEnd: quietEnd)) {
      return SuppressionReason.quietHours;
    }
    if (capReached()) return SuppressionReason.dailyCap;
    onDeliver();
    return null;
  }

  /// Whether a server push arriving at [hour] may be shown: outside quiet
  /// hours, and only if today's scheduled reminders left room under the cap.
  static bool allowPush({
    required int hour,
    required bool remindersEnabled,
    required int quietStart,
    required int quietEnd,
    required int dailyCap,
    required int deliveredToday,
  }) {
    if (!remindersEnabled) return false;
    final probe = ReminderItem(
      id: 'push',
      title: 'push',
      localDate: '',
      hour: hour,
      minute: 0,
      enabled: true,
      type: 'mood',
    );
    if (probe.isInQuietHours(quietStart: quietStart, quietEnd: quietEnd)) {
      return false;
    }
    return deliveredToday < dailyCap;
  }
}
