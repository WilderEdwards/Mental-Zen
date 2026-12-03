import 'package:mental_zen/models/reminder_item.dart';

/// ============================================================================
/// Reminder Planner (notification-fatigue rules)
/// ============================================================================
/// Pure, testable decision of which reminders are actually delivered. Used by
/// the Reminders screen (to explain suppression) and the local scheduler, so
/// both always agree.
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
    // earliest first, so the earliest reminders win the cap
    final sorted = [...items]
      ..sort((a, b) => (a.hour * 60 + a.minute) - (b.hour * 60 + b.minute));
    final result = <PlannedReminder>[];
    var delivered = 0;
    for (final item in sorted) {
      SuppressionReason? reason;
      if (!item.enabled) {
        reason = null;
      } else if (!remindersEnabled) {
        reason = SuppressionReason.remindersOff;
      } else if (item.isInQuietHours(
        quietStart: quietStart,
        quietEnd: quietEnd,
      )) {
        reason = SuppressionReason.quietHours;
      } else if (delivered >= dailyCap) {
        reason = SuppressionReason.dailyCap;
      } else {
        delivered++;
      }
      result.add(PlannedReminder(item, suppressedBy: reason));
    }
    return result;
  }
}
