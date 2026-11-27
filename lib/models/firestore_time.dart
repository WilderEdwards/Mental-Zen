import 'package:cloud_firestore/cloud_firestore.dart';

/// Reads a timestamp written by either side of the app.
///
/// Firestore hands back a [Timestamp], a locally built model holds a
/// [DateTime], and anything restored from a SharedPreferences draft is a
/// string. All three should land in the same place.
DateTime? parseFirestoreDate(dynamic value) {
  if (value == null) return null;
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  if (value is num) return DateTime.fromMillisecondsSinceEpoch(value.toInt());
  return DateTime.tryParse(value.toString());
}
