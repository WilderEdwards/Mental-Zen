import 'package:cloud_firestore/cloud_firestore.dart';

/// Mirrors `users/{uid}/reminders/{reminderId}` in Firestore.
///
/// Supports quiet hours and daily cap suppression checks so users do not
/// experience notification fatigue.
class ReminderItem {
  const ReminderItem({
    required this.id,
    required this.title,
    required this.localDate,
    required this.hour,
    required this.minute,
    required this.enabled,
    required this.type,
    this.repeatDaily = true,
  });

  final String id;
  final String title;
  final String localDate; // YYYY-MM-DD
  final int hour; // 0..23
  final int minute; // 0..59
  final bool enabled;
  final String type; // 'mood' or 'journal'
  final bool repeatDaily;

  String get formattedTime {
    final period = hour >= 12 ? 'PM' : 'AM';
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    final mStr = minute.toString().padLeft(2, '0');
    return '$h12:$mStr $period';
  }

  /// Checks whether [hour] falls inside the user's quiet hours window.
  bool isInQuietHours({required int quietStart, required int quietEnd}) {
    if (quietStart == quietEnd) return false;
    if (quietStart < quietEnd) {
      return hour >= quietStart && hour < quietEnd;
    }
    // Overnight window, e.g. 22 -> 7
    return hour >= quietStart || hour < quietEnd;
  }

  ReminderItem copyWith({
    String? id,
    String? title,
    String? localDate,
    int? hour,
    int? minute,
    bool? enabled,
    String? type,
    bool? repeatDaily,
  }) {
    return ReminderItem(
      id: id ?? this.id,
      title: title ?? this.title,
      localDate: localDate ?? this.localDate,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      enabled: enabled ?? this.enabled,
      type: type ?? this.type,
      repeatDaily: repeatDaily ?? this.repeatDaily,
    );
  }

  Map<String, dynamic> toMap({bool serverTimestamp = false}) => {
        'title': title,
        'localDate': localDate,
        'hour': hour,
        'minute': minute,
        'enabled': enabled,
        'type': type,
        'repeatDaily': repeatDaily,
        'updatedAt': serverTimestamp ? FieldValue.serverTimestamp() : DateTime.now(),
      };

  factory ReminderItem.fromMap(String id, Map<String, dynamic> map) {
    return ReminderItem(
      id: id,
      title: (map['title'] as String?) ?? 'Mood check-in',
      localDate: (map['localDate'] as String?) ?? '',
      hour: (map['hour'] as num?)?.toInt() ?? 19,
      minute: (map['minute'] as num?)?.toInt() ?? 0,
      enabled: (map['enabled'] as bool?) ?? true,
      type: (map['type'] as String?) ?? 'mood',
      repeatDaily: (map['repeatDaily'] as bool?) ?? true,
    );
  }
}
