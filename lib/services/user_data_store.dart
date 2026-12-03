import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mental_zen/core/firebase/firebase_bootstrap.dart';

/// ============================================================================
/// User Data Store (Cloud Firestore paths)
/// ============================================================================
/// Single place that knows the Firestore layout, so notifiers never build
/// paths by hand:
///   users/{uid}                          -> UserProfile
///   users/{uid}/moods/{localDate}        -> MoodEntry (one per local day)
///   users/{uid}/journal/{entryId}        -> JournalEntry
///   users/{uid}/reminders/{reminderId}   -> ReminderItem
///   users/{uid}/savedResources/{resId}   -> { savedAt }
///
/// Every path is scoped to the signed-in uid; `firestore.rules` denies any
/// read/write where `request.auth.uid != uid`.
///
/// When Firebase is not configured (tests, offline demo) [isLive] is false and
/// the notifiers keep their local mock data instead.
/// ============================================================================
class UserDataStore {
  UserDataStore._();

  /// How long to wait for a server ack before trusting the offline queue.
  /// Firestore keeps queued writes and syncs them when the network returns.
  static const Duration writeTimeout = Duration(seconds: 5);

  static bool get isLive => FirebaseBootstrap.isFirebaseReady;

  static FirebaseFirestore get _db => FirebaseFirestore.instance;

  static DocumentReference<Map<String, dynamic>> userDoc(String uid) =>
      _db.collection('users').doc(uid);

  static CollectionReference<Map<String, dynamic>> moods(String uid) =>
      userDoc(uid).collection('moods');

  static CollectionReference<Map<String, dynamic>> journal(String uid) =>
      userDoc(uid).collection('journal');

  static CollectionReference<Map<String, dynamic>> reminders(String uid) =>
      userDoc(uid).collection('reminders');

  static CollectionReference<Map<String, dynamic>> savedResources(String uid) =>
      userDoc(uid).collection('savedResources');

  /// Awaits a write, but treats a slow/offline ack as "queued" rather than
  /// failed. Real errors (permission denied, invalid data) still throw.
  static Future<void> commit(Future<void> write) async {
    try {
      await write.timeout(writeTimeout);
    } on TimeoutException {
      // Still queued locally; the snapshot listener already shows the change.
    }
  }
}
