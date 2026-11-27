import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mental_zen/models/firestore_time.dart';

/// Mirrors `users/{uid}/moods/{localDate}` in Firestore.
///
/// One rating (integer 1–5) per local calendar date (`YYYY-MM-DD`).
/// Using local year/month/day avoids UTC midnight drift across DST changes.
class MoodEntry {
  const MoodEntry({
    required this.localDate,
    required this.rating,
    required this.timezone,
    required this.updatedAt,
    this.note,
  }) : assert(rating >= 1 && rating <= 5, 'Rating must be between 1 and 5.');

  final String localDate; // YYYY-MM-DD
  final int rating; // 1..5
  final String timezone;
  final DateTime updatedAt;
  final String? note;

  /// Formats any [DateTime] into a DST-safe local `YYYY-MM-DD` key.
  static String formatLocalDate(DateTime dt) {
    final local = dt.isUtc ? dt.toLocal() : dt;
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Human label for each 1–5 rating.
  static String labelFor(int rating) {
    switch (rating) {
      case 1:
        return 'Struggling';
      case 2:
        return 'Low';
      case 3:
        return 'Okay';
      case 4:
        return 'Good';
      case 5:
        return 'Very good';
      default:
        return 'Okay';
    }
  }

  MoodEntry copyWith({
    String? localDate,
    int? rating,
    String? timezone,
    DateTime? updatedAt,
    String? note,
  }) {
    return MoodEntry(
      localDate: localDate ?? this.localDate,
      rating: rating ?? this.rating,
      timezone: timezone ?? this.timezone,
      updatedAt: updatedAt ?? this.updatedAt,
      note: note ?? this.note,
    );
  }

  Map<String, dynamic> toMap({bool serverTimestamp = false}) => {
        'localDate': localDate,
        'rating': rating,
        'timezone': timezone,
        'updatedAt': serverTimestamp ? FieldValue.serverTimestamp() : updatedAt,
        if (note != null && note!.isNotEmpty) 'note': note,
      };

  factory MoodEntry.fromMap(String docId, Map<String, dynamic> map) {
    return MoodEntry(
      localDate: (map['localDate'] as String?) ?? docId,
      rating: (map['rating'] as num).toInt().clamp(1, 5),
      timezone: (map['timezone'] as String?) ?? 'America/New_York',
      updatedAt: parseFirestoreDate(map['updatedAt']) ?? DateTime.now(),
      note: map['note'] as String?,
    );
  }
}
