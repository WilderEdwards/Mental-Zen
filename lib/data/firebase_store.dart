import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:mental_zen/core/firebase/firebase_bootstrap.dart';
import 'package:mental_zen/models/journal_entry.dart';
import 'package:mental_zen/models/mood_entry.dart';
import 'package:mental_zen/models/reminder_item.dart';
import 'package:mental_zen/models/user_profile.dart';

/// A sign-in, reset or deletion the user can read. The message is already
/// written for the screen, so callers show it as it is.
class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// ============================================================================
/// Firestore, Auth and Functions gateway
/// ============================================================================
/// Every call here is a no-op until [FirebaseBootstrap.isFirebaseReady] is true
/// and someone is signed in, so the app keeps running on its local stores when
/// there is no project, no network and no google-services.json.
///
/// Layout (see firestore.rules for the field level checks):
///   users/{uid}
///   users/{uid}/moods/{YYYY-MM-DD}
///   users/{uid}/journal/{entryId}
///   users/{uid}/reminders/{reminderId}
///   users/{uid}/savedResources/{resourceId}
///   users/{uid}/devices/{tokenSuffix}
///   users/{uid}/insights/{YYYY-Www}      written by the function only
///   users/{uid}/meta/{ai|reminders}      written by the function only
/// ============================================================================
class FirebaseStore {
  FirebaseStore._();

  static bool get isAvailable =>      FirebaseBootstrap.isFirebaseReady &&
      FirebaseAuth.instance.currentUser != null;

  static String? get uid => isAvailable ? FirebaseAuth.instance.currentUser!.uid : null;

  static FirebaseFirestore get _db => FirebaseFirestore.instance;

  static DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _db.collection('users').doc(uid);

  static CollectionReference<Map<String, dynamic>> _sub(
    String uid,
    String name,
  ) =>
      _userDoc(uid).collection(name);

  // ------------------------------------------------------------------ account

  /// Creates the account or signs in, then returns the profile document.
  static Future<UserProfile> signIn({
    required String email,
    required String password,
    required bool createAccount,
    int dailyReminderCap = 2,
  }) async {
    try {
      final credential = createAccount
          ? await FirebaseAuth.instance.createUserWithEmailAndPassword(
              email: email,
              password: password,
            )
          : await FirebaseAuth.instance.signInWithEmailAndPassword(
              email: email,
              password: password,
            );

      final user = credential.user;
      if (user == null) {
        throw const AuthFailure('Sign in did not return a user. Try again.');
      }

      return await _loadOrCreateProfile(user, dailyReminderCap: dailyReminderCap);
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(messageForAuthError(error));
    }
  }

  static Future<void> sendPasswordReset(String email) async {
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(messageForAuthError(error));
    }
  }

  static Future<void> signOut() async {
    // Local mode has no session to end, and FirebaseAuth.instance would throw
    // with no app registered.
    if (!isAvailable) return;
    await FirebaseAuth.instance.signOut();
    await _clearCacheQuietly();
  }

  /// The function removes the subcollections, the profile and the auth record.
  static Future<void> deleteAccount() async {
    try {
      await FirebaseFunctions.instance
          .httpsCallable(
            'deleteUserAccount',
            options: HttpsCallableOptions(
              timeout: const Duration(seconds: 30),
            ),
          )
          .call();
      await FirebaseAuth.instance.signOut();
      await _clearCacheQuietly();
    } on FirebaseFunctionsException catch (error) {
      throw AuthFailure(
        error.code == 'unauthenticated'
            ? 'Your session expired. Sign in again to delete the account.'
            : 'The account was not deleted. Try again in a moment.',
      );
    } catch (_) {
      throw const AuthFailure(
        'The account was not deleted. Check your connection and try again.',
      );
    }
  }

  /// Fires when the session starts or ends, with the profile loaded.
  static Stream<UserProfile?> authChanges() async* {
    await for (final user in FirebaseAuth.instance.authStateChanges()) {
      if (user == null) {
        yield null;
        continue;
      }
      try {
        yield await _loadOrCreateProfile(user);
      } catch (error) {
        // Auth succeeded but the profile read failed. Keep the session and let
        // the next snapshot fill in the details rather than bouncing the user
        // back to the sign-in screen.
        if (kDebugMode) debugPrint('[FirebaseStore] profile load: $error');
        yield UserProfile(
          uid: user.uid,
          email: user.email ?? '',
          hasCompletedSetup: true,
        );
      }
    }
  }

  static Future<UserProfile> _loadOrCreateProfile(
    User user, {
    int dailyReminderCap = 2,
  }) async {
    final reference = _userDoc(user.uid);
    final snapshot = await reference.get();
    if (snapshot.exists) {
      return UserProfile.fromMap(user.uid, user.email ?? '', snapshot.data()!);
    }

    final profile = UserProfile(
      uid: user.uid,
      email: user.email ?? '',
      dailyReminderCap: dailyReminderCap,
    );
    await reference.set(profile.toMap());
    return profile;
  }

  static Future<void> saveProfile(UserProfile profile) async {
    if (!isAvailable) return;
    await _userDoc(profile.uid).set(profile.toMap(), SetOptions(merge: true));
  }

  static Future<void> registerDeviceToken() async {
    if (!isAvailable) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.isEmpty) return;
      // The function uses the same suffix to prune dead tokens.
      final id = token.length > 32 ? token.substring(token.length - 32) : token;
      await _sub(uid!, 'devices').doc(id).set({
        'token': token,
        'platform': defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      if (kDebugMode) debugPrint('[FirebaseStore] device token: $error');
    }
  }

  // -------------------------------------------------------------------- moods

  static Stream<List<MoodEntry>> watchMoods(String uid, {int limit = 60}) {
    return _sub(uid, 'moods')
        .orderBy('localDate', descending: true)
        .limit(limit)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => MoodEntry.fromMap(doc.id, doc.data()))
            .toList());
  }

  /// The document id is the local date, so a second tap the same day updates
  /// the same document instead of adding another entry.
  static Future<void> saveMood(String uid, MoodEntry entry) async {
    await _sub(uid, 'moods')
        .doc(entry.localDate)
        .set(entry.toMap(serverTimestamp: true));
  }

  // ------------------------------------------------------------------ journal

  static Stream<List<JournalEntry>> watchJournal(String uid, {int limit = 100}) {
    return _sub(uid, 'journal')
        .orderBy('updatedAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => JournalEntry.fromMap(doc.id, doc.data()))
            .toList());
  }

  /// Writes an entry inside a transaction and bumps `revision`. A stale
  /// `expectedRevision` throws [JournalRevisionConflictException] so the editor
  /// can offer the other version instead of overwriting it.
  static Future<JournalEntry> saveJournalEntry({
    required String uid,
    String? id,
    required String title,
    required String body,
    required List<String> tags,
    int? expectedRevision,
  }) async {
    final collection = _sub(uid, 'journal');
    final reference = id == null ? collection.doc() : collection.doc(id);
    late JournalEntry saved;

    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(reference);
      final data = snapshot.data();
      final currentRevision = (data?['revision'] as num?)?.toInt();

      if (snapshot.exists &&
          expectedRevision != null &&
          currentRevision != expectedRevision) {
        throw JournalRevisionConflictException(
          JournalEntry.fromMap(reference.id, data!),
        );
      }

      saved = JournalEntry(
        id: reference.id,
        title: title,
        body: body,
        tags: tags,
        revision: snapshot.exists ? (currentRevision ?? 1) + 1 : 1,
        updatedAt: DateTime.now(),
      );

      transaction.set(reference, saved.toMap(serverTimestamp: true));
    });

    return saved;
  }

  /// Soft delete keeps the row so Undo can clear the timestamp again.
  static Future<void> setJournalDeleted({
    required String uid,
    required String id,
    required bool deleted,
  }) async {
    await _sub(uid, 'journal').doc(id).update({
      'deletedAt': deleted ? FieldValue.serverTimestamp() : null,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // ----------------------------------------------------------------- reminders

  static Stream<List<ReminderItem>> watchReminders(String uid, {int limit = 50}) {
    return _sub(uid, 'reminders').limit(limit).snapshots().map(
          (snapshot) => snapshot.docs
              .map((doc) => ReminderItem.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  static Future<void> saveReminder(String uid, ReminderItem item) async {
    await _sub(uid, 'reminders')
        .doc(item.id)
        .set(item.toMap(serverTimestamp: true));
  }

  static Future<void> deleteReminder(String uid, String id) async {
    await _sub(uid, 'reminders').doc(id).delete();
  }

  // ----------------------------------------------------------- saved resources

  static Stream<Set<String>> watchSavedResources(String uid) {
    return _sub(uid, 'savedResources').snapshots().map(
          (snapshot) => snapshot.docs.map((doc) => doc.id).toSet(),
        );
  }

  static Future<void> setResourceSaved({
    required String uid,
    required String resourceId,
    required bool saved,
  }) async {
    final reference = _sub(uid, 'savedResources').doc(resourceId);
    if (saved) {
      await reference.set({
        'resourceId': resourceId,
        'savedAt': FieldValue.serverTimestamp(),
      });
    } else {
      await reference.delete();
    }
  }

  // -------------------------------------------------------------------- other

  static Stream<Map<String, dynamic>?> watchLatestInsight(String uid) {
    return _sub(uid, 'insights')
        .orderBy('period', descending: true)
        .limit(1)
        .snapshots()
        .map((snapshot) =>
            snapshot.docs.isEmpty ? null : snapshot.docs.first.data());
  }

  /// Recomputes the week server side. No model call, so it is cheap to run
  /// when the trends tab opens.
  static Future<void> refreshWeeklyInsight() async {
    if (!isAvailable) return;
    try {
      await FirebaseFunctions.instance
          .httpsCallable(
            'generateWeeklyInsight',
            options: HttpsCallableOptions(
              timeout: const Duration(seconds: 20),
            ),
          )
          .call();
    } catch (error) {
      if (kDebugMode) debugPrint('[FirebaseStore] insight: $error');
    }
  }

  /// Event names only. No mood score, no entry text, no prompt input.
  static Future<void> logEvent(String name) async {
    if (!FirebaseBootstrap.isFirebaseReady) return;
    try {
      await FirebaseAnalytics.instance.logEvent(name: name);
    } catch (_) {
      // Analytics is never worth an error on screen.
    }
  }

  static Future<void> _clearCacheQuietly() async {
    try {
      await FirebaseFirestore.instance.clearPersistence();
    } catch (_) {
      // Active listeners block the clear. The next launch still starts clean
      // because the cache is keyed by user document anyway.
    }
  }

  static String messageForAuthError(FirebaseAuthException error) {
    switch (error.code) {
      case 'invalid-email':
        return 'That email address does not look right.';
      case 'email-already-in-use':
        return 'That email already has an account. Sign in instead.';
      case 'weak-password':
        return 'Use at least six characters.';
      case 'wrong-password':
      case 'user-not-found':
      case 'invalid-credential':
        return 'Incorrect email or password. Try again.';
      case 'too-many-requests':
        return 'Too many attempts. Wait a minute and try again.';
      case 'network-request-failed':
        return 'No connection. Check your network and try again.';
      case 'operation-not-allowed':
        return 'Email sign-in is turned off for this project.';
      default:
        return 'Could not sign in. Try again.';
    }
  }
}
