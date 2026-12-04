import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:mental_zen/models/journal_entry.dart';
import 'package:mental_zen/models/mood_entry.dart';
import 'package:mental_zen/models/reflection_prompt.dart';
import 'package:mental_zen/models/reminder_item.dart';
import 'package:mental_zen/models/support_resource.dart';
import 'package:mental_zen/models/user_profile.dart';
import 'package:mental_zen/services/notification_service.dart';
import 'package:mental_zen/services/reflection_ai_service.dart';
import 'package:mental_zen/services/user_data_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ============================================================================
/// App State & Repository Providers (Riverpod)
/// ============================================================================
/// Two modes, chosen once at launch by `FirebaseBootstrap`:
///   - Live (`UserDataStore.isLive`): FirebaseAuth session, real-time
///     Firestore listeners scoped to `users/{uid}`, Remote Config, Analytics.
///   - Mock: the original local seed data, so widget tests and an offline
///     demo still run without a Firebase project.
/// Screens call the same notifier methods in both modes.
/// ============================================================================

/// Tracks privacy-safe Analytics events (never logs mood scores or journal text).
final analyticsLogProvider =
    StateNotifierProvider<AnalyticsLogNotifier, List<String>>(
  (ref) => AnalyticsLogNotifier(),
);

class AnalyticsLogNotifier extends StateNotifier<List<String>> {
  AnalyticsLogNotifier() : super(const []);

  /// Only the event name is sent: no parameters, so mood scores, prompt
  /// inputs and journal text can never reach Analytics.
  void logEvent(String eventName) {
    if (UserDataStore.isLive) {
      unawaited(FirebaseAnalytics.instance.logEvent(name: eventName));
    }
    final time = DateTime.now();
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    state = ['[$hh:$mm] $eventName', ...state.take(19)];
  }
}

/// Remote Config state (allows live toggle of AI Reflection without app update).
final remoteConfigProvider =
    StateNotifierProvider<RemoteConfigNotifier, RemoteConfigState>(
  (ref) => RemoteConfigNotifier(),
);

class RemoteConfigState {
  const RemoteConfigState({
    this.aiPromptEnabled = true,
    this.dailyReminderCap = 2,
  });
  final bool aiPromptEnabled;
  final int dailyReminderCap;
}

class RemoteConfigNotifier extends StateNotifier<RemoteConfigState> {
  RemoteConfigNotifier() : super(const RemoteConfigState()) {
    if (UserDataStore.isLive) unawaited(_init());
  }

  static const aiFlagKey = 'ai_reflection_enabled';
  static const dailyCapKey = 'daily_reminder_cap';
  StreamSubscription<RemoteConfigUpdate>? _updates;

  Future<void> _init() async {
    final rc = FirebaseRemoteConfig.instance;
    try {
      await rc.setDefaults(const {aiFlagKey: true, dailyCapKey: 2});
      await rc.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 10),
          minimumFetchInterval: kDebugMode
              ? Duration.zero
              : const Duration(hours: 1),
        ),
      );
      await rc.fetchAndActivate();
      _applyFromServer();
      // Real-time listener: flipping the flag in the console updates the
      // Trends screen within seconds (live demo toggle).
      _updates = rc.onConfigUpdated.listen((_) async {
        await rc.activate();
        _applyFromServer();
      });
    } catch (e) {
      // Offline or fetch throttled: keep the default (enabled).
      debugPrint('[RemoteConfig] fetch failed: $e');
    }
  }

  void _applyFromServer() {
    if (!mounted) return;
    final rc = FirebaseRemoteConfig.instance;
    final cap = rc.getInt(dailyCapKey);
    state = RemoteConfigState(
      aiPromptEnabled: rc.getBool(aiFlagKey),
      dailyReminderCap: cap > 0 ? cap : 2,
    );
  }

  /// Local override from Settings (for demos without console access).
  void toggleAiPrompt(bool enabled) {
    state = RemoteConfigState(
      aiPromptEnabled: enabled,
      dailyReminderCap: state.dailyReminderCap,
    );
  }

  @override
  void dispose() {
    _updates?.cancel();
    super.dispose();
  }
}

/// Auth & User Profile state.
final authProvider = StateNotifierProvider<AuthNotifier, AuthState>(
  (ref) => AuthNotifier(ref),
);

class AuthState {
  const AuthState({
    this.user,
    this.isLoading = false,
    this.errorMessage,
  });

  final UserProfile? user;
  final bool isLoading;
  final String? errorMessage;

  bool get isSignedIn => user != null;
}

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(this._ref) : super(const AuthState()) {
    if (UserDataStore.isLive) {
      // Restores the persisted FirebaseAuth session on relaunch and clears
      // state if the token is revoked or the account is deleted elsewhere.
      _authSub = FirebaseAuth.instance.authStateChanges().listen((user) async {
        if (user == null) {
          if (state.user != null) state = const AuthState();
          return;
        }
        if (state.user?.uid == user.uid) return;
        try {
          final profile = await _loadProfile(user);
          // signIn() may have already set (and setup may have changed) state.
          if (mounted && state.user?.uid != user.uid) {
            state = AuthState(user: profile);
          }
        } catch (e) {
          debugPrint('[Auth] profile load failed: $e');
        }
      });
    }
  }

  final Ref _ref;
  StreamSubscription<User?>? _authSub;

  /// Reads `users/{uid}`, creating it with private defaults on first sign-in.
  Future<UserProfile> _loadProfile(User user) async {
    final ref = UserDataStore.userDoc(user.uid);
    final snap = await ref.get();
    final data = snap.data();
    if (data != null) {
      return UserProfile.fromMap(user.uid, user.email ?? '', data);
    }
    final fresh = UserProfile(
      uid: user.uid,
      email: user.email ?? '',
      name: _defaultName(user.email ?? ''),
    );
    await UserDataStore.commit(ref.set(fresh.toMap()));
    return fresh;
  }

  static String _defaultName(String email) {
    final local = email.split('@').first;
    if (local.isEmpty) return 'Friend';
    return local[0].toUpperCase() + local.substring(1);
  }

  /// Maps FirebaseAuth error codes to calm, non-technical messages.
  static String _authMessage(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        return 'Incorrect email or password. Try again.';
      case 'email-already-in-use':
        return 'An account already exists for that email. Sign in instead.';
      case 'invalid-email':
        return 'Enter a valid email address.';
      case 'weak-password':
        return 'Password must be at least 6 characters.';
      case 'too-many-requests':
        return 'Too many attempts. Wait a moment and try again.';
      case 'network-request-failed':
        return 'No connection. Check your network and try again.';
      default:
        return 'Could not sign in right now. Please try again.';
    }
  }

  Future<bool> signIn({
    required String email,
    required String password,
    bool isNewAccount = false,
  }) async {
    state = const AuthState(isLoading: true);

    final cleanEmail = email.trim();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      state = const AuthState(errorMessage: 'Enter a valid email address.');
      return false;
    }
    if (password.length < 6) {
      state = const AuthState(
        errorMessage: 'Password must be at least 6 characters.',
      );
      return false;
    }

    if (UserDataStore.isLive) {
      try {
        final auth = FirebaseAuth.instance;
        final cred = isNewAccount
            ? await auth.createUserWithEmailAndPassword(
                email: cleanEmail,
                password: password,
              )
            : await auth.signInWithEmailAndPassword(
                email: cleanEmail,
                password: password,
              );
        final profile = await _loadProfile(cred.user!);
        state = AuthState(user: profile);
      } on FirebaseAuthException catch (e) {
        state = AuthState(errorMessage: _authMessage(e));
        return false;
      } on FirebaseException {
        state = const AuthState(
          errorMessage:
              'Signed in, but your profile could not load. Try again.',
        );
        return false;
      }
    } else {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      // Mock-mode demo rule: password "wrongpass" shows the invalid path.
      if (password == 'wrongpass') {
        state = const AuthState(
          errorMessage: 'Incorrect email or password. Try again.',
        );
        return false;
      }
      state = AuthState(
        user: UserProfile(
          uid: 'mock-uid-${cleanEmail.hashCode.abs()}',
          email: cleanEmail,
          hasCompletedSetup: !isNewAccount,
        ),
      );
    }

    _ref
        .read(analyticsLogProvider.notifier)
        .logEvent(isNewAccount ? 'account_created' : 'sign_in_success');
    return true;
  }

  // google sign in, then hand the google token to firebase auth
  bool _googleReady = false;

  Future<bool> signInWithGoogle() async {
    if (!UserDataStore.isLive) {
      state = const AuthState(errorMessage: 'Google sign-in needs Firebase.');
      return false;
    }
    state = const AuthState(isLoading: true);
    try {
      if (!_googleReady) {
        // web client id from google-services.json (client_type 3)
        await GoogleSignIn.instance.initialize(
          serverClientId:
              '697096942739-rb8cr2glhvh62bjomui31esk0cgobmrc.apps.googleusercontent.com',
        );
        _googleReady = true;
      }
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        state = const AuthState(
          errorMessage: 'Google did not send a sign-in token. Try again.',
        );
        return false;
      }
      final cred = await FirebaseAuth.instance.signInWithCredential(
        GoogleAuthProvider.credential(idToken: idToken),
      );
      final profile = await _loadProfile(cred.user!);
      state = AuthState(user: profile);
    } on GoogleSignInException catch (e) {
      // closing the account picker isn't an error
      if (e.code == GoogleSignInExceptionCode.canceled) {
        state = const AuthState();
      } else {
        state = const AuthState(
          errorMessage: 'Google sign-in failed. Try again or use email.',
        );
      }
      return false;
    } on FirebaseAuthException catch (e) {
      state = AuthState(errorMessage: _authMessage(e));
      return false;
    }
    _ref.read(analyticsLogProvider.notifier).logEvent('sign_in_google');
    return true;
  }

  Future<String?> sendPasswordReset(String email) async {
    final cleanEmail = email.trim();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      return 'Enter your email address first.';
    }
    if (UserDataStore.isLive) {
      try {
        await FirebaseAuth.instance.sendPasswordResetEmail(email: cleanEmail);
      } on FirebaseAuthException catch (e) {
        // Don't reveal whether an account exists for this email.
        if (e.code == 'invalid-email') return 'Enter a valid email address.';
        if (e.code == 'network-request-failed') {
          return 'No connection. Check your network and try again.';
        }
      }
    }
    _ref.read(analyticsLogProvider.notifier).logEvent('password_reset_sent');
    return null;
  }

  /// Writes the current profile to `users/{uid}` (merge).
  void _persistProfile() {
    final user = state.user;
    if (user == null || !UserDataStore.isLive) return;
    unawaited(
      UserDataStore.commit(
        UserDataStore.userDoc(user.uid)
            .set(user.toMap(), SetOptions(merge: true)),
      ).catchError((Object e) => debugPrint('[Auth] profile save failed: $e')),
    );
  }

  void completeSetup({required bool enableReminders, required bool aiConsent}) {
    final current = state.user;
    if (current == null) return;
    state = AuthState(
      user: current.copyWith(
        hasCompletedSetup: true,
        remindersEnabled: enableReminders,
        aiConsent: aiConsent,
      ),
    );
    _persistProfile();
    _ref.read(analyticsLogProvider.notifier).logEvent('first_time_setup_done');
  }

  void updatePreferences({
    String? name,
    bool? aiConsent,
    bool? remindersEnabled,
    int? quietHoursStart,
    int? quietHoursEnd,
    int? dailyReminderCap,
    int? weeklyGoal,
    String? avatarUrl,
  }) {
    final current = state.user;
    if (current == null) return;
    state = AuthState(
      user: current.copyWith(
        name: name,
        aiConsent: aiConsent,
        remindersEnabled: remindersEnabled,
        quietHoursStart: quietHoursStart,
        quietHoursEnd: quietHoursEnd,
        dailyReminderCap: dailyReminderCap,
        weeklyGoal: weeklyGoal,
        avatarUrl: avatarUrl,
      ),
    );
    _persistProfile();
  }

  void signOut() {
    _ref.read(analyticsLogProvider.notifier).logEvent('sign_out');
    final uid = state.user?.uid;
    if (UserDataStore.isLive) {
      unawaited(() async {
        // Stop pushes to this device before the session ends (afterwards
        // the rules would no longer let us touch users/{uid}).
        await NotificationService.setTopicSubscription(false);
        // so the account picker shows again next time
        if (_googleReady) await GoogleSignIn.instance.signOut();
        if (uid != null) {
          await UserDataStore.commit(
            UserDataStore.userDoc(uid).update({'fcmToken': null}),
          ).catchError((Object e) => debugPrint('[Auth] token clear: $e'));
        }
        await FirebaseAuth.instance.signOut();
      }());
    }
    // Data notifiers watch the uid and drop their cached entries on sign-out.
    state = const AuthState();
  }

  /// Permanently deletes the account and every `users/{uid}` document.
  ///
  /// Server path: the `deleteUserAccount` Cloud Function removes all
  /// subcollections and the Auth record with admin rights, so nothing is left
  /// behind if the app is closed mid-delete.
  /// Returns an error message, or null on success.
  Future<String?> deleteAccount() async {
    if (UserDataStore.isLive) {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return 'You are signed out. Sign in again first.';
      try {
        await FirebaseFunctions.instance
            .httpsCallable('deleteUserAccount')
            .call<void>()
            .timeout(const Duration(seconds: 20));
        await FirebaseAuth.instance.signOut();
      } on FirebaseFunctionsException catch (e) {
        debugPrint('[Auth] deleteUserAccount failed: ${e.code}');
        return 'Could not delete your account right now. Nothing was removed '
            'from your device. Please try again.';
      } on TimeoutException {
        return 'Deleting is taking longer than expected. Check your '
            'connection and try again.';
      }
    }
    _ref.read(analyticsLogProvider.notifier).logEvent('account_deleted');
    state = const AuthState();
    return null;
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }
}

/// Mood Check-In State (14 days of realistic mock history with gaps).
final moodsProvider =
    StateNotifierProvider<MoodsNotifier, Map<String, MoodEntry>>(
  (ref) => MoodsNotifier(ref),
);

class MoodsNotifier extends StateNotifier<Map<String, MoodEntry>> {
  MoodsNotifier(this._ref)
    : super(UserDataStore.isLive ? const {} : _buildInitialMockMoods()) {
    if (UserDataStore.isLive) {
      _ref.listen<String?>(
        authProvider.select((s) => s.user?.uid),
        (_, uid) => _bindTo(uid),
        fireImmediately: true,
      );
    }
  }

  final Ref _ref;
  bool simulateNextSaveFailure = false;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;

  /// How many recent days to keep in memory (Trends shows up to 14).
  static const int historyWindow = 60;

  /// Real-time listener on `users/{uid}/moods`, newest first. Firestore's
  /// offline cache serves the last snapshot immediately when offline.
  void _bindTo(String? uid) {
    _sub?.cancel();
    _sub = null;
    state = const {};
    if (uid == null) return;
    _sub = UserDataStore.moods(uid)
        .orderBy('localDate', descending: true)
        .limit(historyWindow)
        .snapshots()
        .listen((snap) {
          state = {
            for (final doc in snap.docs)
              doc.id: MoodEntry.fromMap(doc.id, doc.data()),
          };
        }, onError: (Object e) => debugPrint('[Moods] listener error: $e'));
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  static Map<String, MoodEntry> _buildInitialMockMoods() {
    final now = DateTime.now();
    // Intentionally skip day -4 and -10 so the 14-day chart shows gaps!
    final sampleOffsets = <int, int>{
      1: 4,
      2: 5,
      3: 4,
      5: 3,
      6: 2,
      7: 3,
      8: 4,
      9: 4,
      11: 5,
      12: 4,
      13: 3,
    };
    final map = <String, MoodEntry>{};
    for (final entry in sampleOffsets.entries) {
      final dt = now.subtract(Duration(days: entry.key));
      final key = MoodEntry.formatLocalDate(dt);
      map[key] = MoodEntry(
        localDate: key,
        rating: entry.value,
        timezone: 'America/New_York',
        updatedAt: dt,
        note: entry.key == 1 ? 'Walked outside after class.' : null,
      );
    }
    return map;
  }

  MoodEntry? get todayMood {
    final key = MoodEntry.formatLocalDate(DateTime.now());
    return state[key];
  }

  /// Saves mood for today's local date. Returns error message if save fails
  /// (so the UI keeps the user's selection for retry).
  Future<String?> saveTodayMood({
    required int rating,
    String? note,
  }) async {
    if (simulateNextSaveFailure) {
      simulateNextSaveFailure = false;
      return 'Network unavailable. Your choice is still here — tap Save to retry.';
    }

    if (rating < 1 || rating > 5) {
      return 'Choose a mood from 1 to 5 before saving.';
    }

    final now = DateTime.now();
    final key = MoodEntry.formatLocalDate(now);
    final user = _ref.read(authProvider).user;
    final entry = MoodEntry(
      localDate: key,
      rating: rating,
      timezone: user?.timezone ?? 'America/New_York',
      updatedAt: now,
      note: note?.trim().isEmpty == true ? null : note?.trim(),
    );

    if (UserDataStore.isLive) {
      if (user == null) return 'You are signed out. Sign in to save.';
      try {
        // Doc id = local date, so re-saving today revises the same entry
        // instead of creating a duplicate (one mood per day).
        await UserDataStore.commit(
          UserDataStore.moods(user.uid).doc(key).set(entry.toMap()),
        );
      } on FirebaseException catch (e) {
        debugPrint('[Moods] save failed: ${e.code}');
        return 'Could not save right now. Your choice is still here — tap Save to retry.';
      }
    }
    state = {...state, key: entry};
    _ref.read(analyticsLogProvider.notifier).logEvent('mood_saved');
    return null;
  }

  /// Returns mood entries from the last 7 local days (oldest -> newest).
  List<MoodEntry> last7Days() {
    final now = DateTime.now();
    final list = <MoodEntry>[];
    for (int i = 6; i >= 0; i--) {
      final key = MoodEntry.formatLocalDate(now.subtract(Duration(days: i)));
      final m = state[key];
      if (m != null) list.add(m);
    }
    return list;
  }
}

/// Journal Library & Editor State (with local draft autosave + undo + conflict).
final journalProvider =
    StateNotifierProvider<JournalNotifier, JournalState>(
  (ref) => JournalNotifier(ref),
);

class JournalState {
  const JournalState({
    required this.entries,
    this.draftTitle = '',
    this.draftBody = '',
    this.draftTags = const [],
    this.draftEntryId,
    this.lastDeleted,
  });

  final List<JournalEntry> entries;
  final String draftTitle;
  final String draftBody;
  final List<String> draftTags;
  final String? draftEntryId;
  final JournalEntry? lastDeleted;

  List<JournalEntry> get activeEntries =>
      entries.where((e) => !e.isDeleted).toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  bool get hasUnsavedDraft =>
      draftTitle.trim().isNotEmpty || draftBody.trim().isNotEmpty;

  JournalState copyWith({
    List<JournalEntry>? entries,
    String? draftTitle,
    String? draftBody,
    List<String>? draftTags,
    String? draftEntryId,
    bool clearDraftEntryId = false,
    JournalEntry? lastDeleted,
    bool clearLastDeleted = false,
  }) {
    return JournalState(
      entries: entries ?? this.entries,
      draftTitle: draftTitle ?? this.draftTitle,
      draftBody: draftBody ?? this.draftBody,
      draftTags: draftTags ?? this.draftTags,
      draftEntryId:
          clearDraftEntryId ? null : (draftEntryId ?? this.draftEntryId),
      lastDeleted:
          clearLastDeleted ? null : (lastDeleted ?? this.lastDeleted),
    );
  }
}

class JournalNotifier extends StateNotifier<JournalState> {
  JournalNotifier(this._ref)
    : super(
        JournalState(
          entries: UserDataStore.isLive ? const [] : _initialMockEntries(),
        ),
      ) {
    _loadDraftFromDevice();
    if (UserDataStore.isLive) {
      _ref.listen<String?>(
        authProvider.select((s) => s.user?.uid),
        (_, uid) => _bindTo(uid),
        fireImmediately: true,
      );
    }
  }

  final Ref _ref;
  static const _draftPrefsKey = 'mental_zen_journal_draft_v1';
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;
  String? _uid;

  /// Real-time listener on active (not soft-deleted) entries, newest first.
  /// Uses the composite index (deletedAt ASC, updatedAt DESC) declared in
  /// `firestore.indexes.json`.
  void _bindTo(String? uid) {
    _sub?.cancel();
    _sub = null;
    _uid = uid;
    state = state.copyWith(entries: const [], clearLastDeleted: true);
    if (uid == null) return;
    _sub = UserDataStore.journal(uid)
        .where('deletedAt', isNull: true)
        .orderBy('updatedAt', descending: true)
        .snapshots()
        .listen((snap) {
          state = state.copyWith(
            entries: [
              for (final doc in snap.docs)
                JournalEntry.fromMap(doc.id, doc.data()),
            ],
          );
        }, onError: (Object e) => debugPrint('[Journal] listener error: $e'));
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  static List<JournalEntry> _initialMockEntries() {
    final now = DateTime.now();
    return [
      JournalEntry(
        id: 'j-1',
        title: 'Morning',
        body:
            'Slept a little better. Took ten minutes before checking my phone and made tea.',
        tags: const ['morning', 'calm'],
        revision: 2,
        updatedAt: now.subtract(const Duration(days: 1, hours: 3)),
      ),
      JournalEntry(
        id: 'j-2',
        title: 'After class',
        body:
            'Lab ran late, but walking back through the quad helped clear my head.',
        tags: const ['campus', 'walk'],
        revision: 1,
        updatedAt: now.subtract(const Duration(days: 2, hours: 5)),
      ),
      JournalEntry(
        id: 'j-3',
        title: 'Library evening',
        body:
            'Finished the reading earlier than expected and called my sister on the way home.',
        tags: const ['study', 'family'],
        revision: 1,
        updatedAt: now.subtract(const Duration(days: 4, hours: 2)),
      ),
      JournalEntry(
        id: 'j-4',
        title: 'Sunday reset',
        body:
            'Cleaned my desk, prepped lunch for Monday, and listened to rain outside.',
        tags: const ['reset', 'rest'],
        revision: 1,
        updatedAt: now.subtract(const Duration(days: 6, hours: 6)),
      ),
      JournalEntry(
        id: 'j-5',
        title: 'Midterm prep',
        body:
            'Felt overwhelmed around noon, did two minutes of box breathing and broke the list into small steps.',
        tags: const ['breathing', 'focus'],
        revision: 1,
        updatedAt: now.subtract(const Duration(days: 9, hours: 4)),
      ),
    ];
  }

  Future<void> _loadDraftFromDevice() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_draftPrefsKey);
    if (raw == null) return;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      state = state.copyWith(
        draftTitle: (map['title'] as String?) ?? '',
        draftBody: (map['body'] as String?) ?? '',
        draftTags: ((map['tags'] as List<dynamic>?) ?? const [])
            .map((e) => e.toString())
            .toList(),
        draftEntryId: map['entryId'] as String?,
      );
    } catch (_) {}
  }

  Future<void> saveDraftLocally({
    required String title,
    required String body,
    required List<String> tags,
    String? entryId,
  }) async {
    state = state.copyWith(
      draftTitle: title,
      draftBody: body,
      draftTags: tags,
      draftEntryId: entryId,
      clearDraftEntryId: entryId == null,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _draftPrefsKey,
      jsonEncode({
        'title': title,
        'body': body,
        'tags': tags,
        'entryId': entryId,
      }),
    );
  }

  Future<void> clearDraft() async {
    state = state.copyWith(
      draftTitle: '',
      draftBody: '',
      draftTags: const [],
      clearDraftEntryId: true,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_draftPrefsKey);
  }

  /// Saves an entry, checking [expectedRevision] for optimistic concurrency.
  Future<void> saveEntry({
    String? id,
    required String title,
    required String body,
    required List<String> tags,
    int? expectedRevision,
    bool forceOverwrite = false,
  }) async {
    final now = DateTime.now();
    final trimmedTitle = title.trim().isEmpty ? 'Untitled' : title.trim();
    final cleanTags = tags.take(JournalEntry.maxTags).toList();
    final cleanBody = body.trim();
    if (cleanBody.length > JournalEntry.maxBodyLength) {
      throw const JournalValidationException(
        'Entries can be up to ${JournalEntry.maxBodyLength} characters.',
      );
    }

    final uid = _uid;
    if (UserDataStore.isLive && uid != null) {
      await _saveEntryLive(
        uid: uid,
        id: id,
        title: trimmedTitle,
        body: cleanBody,
        tags: cleanTags,
        expectedRevision: expectedRevision,
        forceOverwrite: forceOverwrite,
        now: now,
      );
      await clearDraft();
      _ref
          .read(analyticsLogProvider.notifier)
          .logEvent(id == null ? 'journal_created' : 'journal_updated');
      return;
    }

    if (id != null) {
      final idx = state.entries.indexWhere((e) => e.id == id);
      if (idx != -1) {
        final existing = state.entries[idx];
        if (!forceOverwrite &&
            expectedRevision != null &&
            existing.revision != expectedRevision) {
          throw JournalRevisionConflictException(existing);
        }
        final updated = existing.copyWith(
          title: trimmedTitle,
          body: body.trim(),
          tags: cleanTags,
          revision: existing.revision + 1,
          updatedAt: now,
        );
        final next = [...state.entries];
        next[idx] = updated;
        state = state.copyWith(entries: next);
        await clearDraft();
        _ref.read(analyticsLogProvider.notifier).logEvent('journal_updated');
        return;
      }
    }

    final created = JournalEntry(
      id: 'j-${now.millisecondsSinceEpoch}',
      title: trimmedTitle,
      body: body.trim(),
      tags: cleanTags,
      revision: 1,
      updatedAt: now,
    );
    state = state.copyWith(entries: [created, ...state.entries]);
    await clearDraft();
    _ref.read(analyticsLogProvider.notifier).logEvent('journal_created');
  }

  /// Optimistic concurrency on the server: a transaction re-reads the entry
  /// and refuses to overwrite if another device bumped `revision` since the
  /// editor opened. Needs a connection; if offline, the draft stays on device.
  Future<void> _saveEntryLive({
    required String uid,
    required String? id,
    required String title,
    required String body,
    required List<String> tags,
    required int? expectedRevision,
    required bool forceOverwrite,
    required DateTime now,
  }) async {
    final col = UserDataStore.journal(uid);
    if (id == null) {
      final created = JournalEntry(
        id: col.doc().id,
        title: title,
        body: body,
        tags: tags,
        revision: 1,
        updatedAt: now,
      );
      await UserDataStore.commit(col.doc(created.id).set(created.toMap()));
      return;
    }

    final docRef = col.doc(id);
    try {
      await FirebaseFirestore.instance
          .runTransaction((tx) async {
            final snap = await tx.get(docRef);
            final data = snap.data();
            final serverRevision = (data?['revision'] as num?)?.toInt() ?? 0;
            if (data != null &&
                !forceOverwrite &&
                expectedRevision != null &&
                serverRevision != expectedRevision) {
              throw JournalRevisionConflictException(
                JournalEntry.fromMap(snap.id, data),
              );
            }
            tx.set(docRef, {
              'title': title,
              'body': body,
              'tags': tags,
              'revision': serverRevision + 1,
              'updatedAt': now.toIso8601String(),
              'deletedAt': null,
            });
          })
          .timeout(UserDataStore.writeTimeout * 2);
    } on JournalRevisionConflictException {
      rethrow;
    } on TimeoutException {
      throw const JournalValidationException(
        'No connection. Your draft is saved on this device — try again when online.',
      );
    } on FirebaseException catch (e) {
      debugPrint('[Journal] save failed: ${e.code}');
      throw const JournalValidationException(
        'Could not save right now. Your draft is saved on this device.',
      );
    }
  }

  /// Simulates another device bumping the revision so conflict UI can be tested.
  /// In live mode this writes a real server-side change.
  void simulateRemoteConflict(String entryId) {
    final uid = _uid;
    if (UserDataStore.isLive && uid != null) {
      unawaited(
        UserDataStore.journal(uid)
            .doc(entryId)
            .update({
              'revision': FieldValue.increment(1),
              'updatedAt': DateTime.now().toIso8601String(),
            })
            .catchError((Object e) => debugPrint('[Journal] simulate: $e')),
      );
      return;
    }
    final idx = state.entries.indexWhere((e) => e.id == entryId);
    if (idx == -1) return;
    final existing = state.entries[idx];
    final next = [...state.entries];
    next[idx] = existing.copyWith(
      revision: existing.revision + 1,
      body: '${existing.body}\n\n[Updated from another device]',
      updatedAt: DateTime.now(),
    );
    state = state.copyWith(entries: next);
  }

  void deleteEntry(String id) {
    final idx = state.entries.indexWhere((e) => e.id == id);
    if (idx == -1) return;
    final target = state.entries[idx];
    final deletedAt = DateTime.now();
    final next = [...state.entries];
    next[idx] = target.copyWith(deletedAt: deletedAt);
    state = state.copyWith(entries: next, lastDeleted: target);
    final uid = _uid;
    if (UserDataStore.isLive && uid != null) {
      // Soft delete so Undo works; the `purgeDeletedJournal` Cloud Function
      // hard-deletes it after the undo window.
      unawaited(
        UserDataStore.commit(
          UserDataStore.journal(uid)
              .doc(id)
              .update({'deletedAt': deletedAt.toIso8601String()}),
        ).catchError((Object e) => debugPrint('[Journal] delete: $e')),
      );
    }
    _ref.read(analyticsLogProvider.notifier).logEvent('journal_deleted');
  }

  void undoDelete() {
    final deleted = state.lastDeleted;
    if (deleted == null) return;
    final uid = _uid;
    if (UserDataStore.isLive && uid != null) {
      // The live listener drops soft-deleted entries, so restore on the server
      // and let the snapshot bring it back.
      state = state.copyWith(clearLastDeleted: true);
      unawaited(
        UserDataStore.commit(
          UserDataStore.journal(uid)
              .doc(deleted.id)
              .update({'deletedAt': null}),
        ).catchError((Object e) => debugPrint('[Journal] undo: $e')),
      );
      _ref
          .read(analyticsLogProvider.notifier)
          .logEvent('journal_delete_undone');
      return;
    }
    final idx = state.entries.indexWhere((e) => e.id == deleted.id);
    if (idx == -1) return;
    final next = [...state.entries];
    next[idx] = next[idx].copyWith(clearDeletedAt: true);
    state = state.copyWith(entries: next, clearLastDeleted: true);
    _ref.read(analyticsLogProvider.notifier).logEvent('journal_delete_undone');
  }
}

/// Reminders State (Month/Week calendar + quiet hours + daily cap).
final remindersProvider =
    StateNotifierProvider<RemindersNotifier, RemindersState>(
  (ref) => RemindersNotifier(ref),
);

class RemindersState {
  const RemindersState({
    required this.items,
    this.notificationPermissionGranted = true,
  });

  final List<ReminderItem> items;
  final bool notificationPermissionGranted;

  RemindersState copyWith({
    List<ReminderItem>? items,
    bool? notificationPermissionGranted,
  }) {
    return RemindersState(
      items: items ?? this.items,
      notificationPermissionGranted:
          notificationPermissionGranted ?? this.notificationPermissionGranted,
    );
  }
}

class RemindersNotifier extends StateNotifier<RemindersState> {
  RemindersNotifier(this._ref)
      : super(
          RemindersState(
            items: UserDataStore.isLive ? const [] : _initialReminders(),
            notificationPermissionGranted: NotificationService.isReady
                ? NotificationService.permissionGranted
                : true,
          ),
        ) {
    if (UserDataStore.isLive) {
      _ref.listen<String?>(
        authProvider.select((s) => s.user?.uid),
        (_, uid) => _bindTo(uid),
        fireImmediately: true,
      );
    }
  }

  final Ref _ref;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;
  String? _uid;

  /// Real-time listener on `users/{uid}/reminders`, ordered by time of day
  /// (composite index: hour ASC, minute ASC).
  void _bindTo(String? uid) {
    _sub?.cancel();
    _sub = null;
    _uid = uid;
    state = state.copyWith(items: const []);
    if (uid == null) return;
    _sub = UserDataStore.reminders(uid)
        .orderBy('hour')
        .orderBy('minute')
        .snapshots()
        .listen((snap) {
          state = state.copyWith(
            items: [
              for (final doc in snap.docs)
                ReminderItem.fromMap(doc.id, doc.data()),
            ],
          );
        }, onError: (Object e) => debugPrint('[Reminders] listener error: $e'));
  }

  void _write(Future<void> Function(String uid) op) {
    final uid = _uid;
    if (!UserDataStore.isLive || uid == null) return;
    unawaited(
      UserDataStore.commit(op(uid))
          .catchError((Object e) => debugPrint('[Reminders] write: $e')),
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  static List<ReminderItem> _initialReminders() {
    final todayKey = MoodEntry.formatLocalDate(DateTime.now());
    return [
      ReminderItem(
        id: 'rem-1',
        title: 'Mood check-in',
        localDate: todayKey,
        hour: 19,
        minute: 0,
        enabled: true,
        type: 'mood',
      ),
      ReminderItem(
        id: 'rem-2',
        title: 'Journal reminder',
        localDate: todayKey,
        hour: 20,
        minute: 0,
        enabled: true,
        type: 'journal',
      ),
      ReminderItem(
        id: 'rem-3',
        title: 'Midday pause',
        localDate: todayKey,
        hour: 13,
        minute: 30,
        enabled: false,
        type: 'mood',
      ),
      ReminderItem(
        id: 'rem-4',
        title: 'Late wind-down',
        localDate: todayKey,
        hour: 22,
        minute: 30,
        enabled: true,
        type: 'journal',
      ),
    ];
  }

  void addReminder({
    required String title,
    required String localDate,
    required int hour,
    required int minute,
    required String type,
  }) {
    final item = ReminderItem(
      id: UserDataStore.isLive && _uid != null
          ? UserDataStore.reminders(_uid!).doc().id
          : 'rem-${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      localDate: localDate,
      hour: hour,
      minute: minute,
      enabled: true,
      type: type,
    );
    state = state.copyWith(items: [...state.items, item]);
    _write(
      (uid) => UserDataStore.reminders(uid).doc(item.id).set(item.toMap()),
    );
    _ref.read(analyticsLogProvider.notifier).logEvent('reminder_added');
  }

  void toggleReminder(String id) {
    final next = state.items
        .map((r) => r.id == id ? r.copyWith(enabled: !r.enabled) : r)
        .toList();
    state = state.copyWith(items: next);
    final updated = next.where((r) => r.id == id);
    if (updated.isEmpty) return;
    _write(
      (uid) =>
          UserDataStore.reminders(uid)
              .doc(id)
              .update({'enabled': updated.first.enabled}),
    );
  }

  void deleteReminder(String id) {
    state = state.copyWith(
      items: state.items.where((r) => r.id != id).toList(),
    );
    _write((uid) => UserDataStore.reminders(uid).doc(id).delete());
  }

  void setPermissionGranted(bool granted) {
    state = state.copyWith(notificationPermissionGranted: granted);
  }
}

/// Keeps device notifications in step with the signed-in user:
///   - re-schedules local reminders when reminders or preferences change,
///   - stores this device's FCM token on `users/{uid}` (and on refresh),
///   - subscribes to the daily check-in topic only while reminders are on.
/// Listened to once from `MentalZenApp`; does nothing in widget tests.
final notificationSyncProvider = Provider<void>((ref) {
  if (!NotificationService.isReady) return;

  void reschedule() => unawaited(
        NotificationService.syncReminders(
          ref.read(remindersProvider).items,
          ref.read(authProvider).user,
        ),
      );
  ref.listen(remindersProvider.select((s) => s.items), (_, _) => reschedule());
  ref.listen<UserProfile?>(
    authProvider.select((s) => s.user),
    (prev, user) {
      reschedule();
      if (!UserDataStore.isLive || user == null) return;
      if (prev?.remindersEnabled != user.remindersEnabled ||
          prev?.uid != user.uid) {
        unawaited(
          NotificationService.setTopicSubscription(user.remindersEnabled),
        );
      }
      if (prev?.uid != user.uid) unawaited(_saveFcmToken(user.uid));
    },
    fireImmediately: true,
  );

  if (UserDataStore.isLive) {
    final sub = NotificationService.onTokenRefresh.listen((_) {
      final uid = ref.read(authProvider).user?.uid;
      if (uid != null) unawaited(_saveFcmToken(uid));
    });
    ref.onDispose(sub.cancel);
  }
});

Future<void> _saveFcmToken(String uid) async {
  final token = await NotificationService.currentToken();
  if (token == null) return;
  await UserDataStore.commit(
    UserDataStore.userDoc(uid).set({'fcmToken': token}, SetOptions(merge: true)),
  ).catchError((Object e) => debugPrint('[Notifications] token save: $e'));
}

/// Support Resources & Saved Resources State.
final supportProvider =
    StateNotifierProvider<SupportNotifier, SupportState>(
  (ref) => SupportNotifier(ref),
);

class SupportState {
  const SupportState({
    required this.resources,
    required this.savedIds,
    this.activeFilter = 'All',
  });

  final List<SupportResource> resources;
  final Set<String> savedIds;
  final String activeFilter; // 'All', 'Grounding', 'Saved'

  List<SupportResource> get filteredResources {
    switch (activeFilter) {
      case 'Grounding':
        return resources.where((r) => r.category == 'Grounding').toList();
      case 'Saved':
        return resources.where((r) => savedIds.contains(r.id)).toList();
      default:
        return resources;
    }
  }

  SupportState copyWith({
    List<SupportResource>? resources,
    Set<String>? savedIds,
    String? activeFilter,
  }) {
    return SupportState(
      resources: resources ?? this.resources,
      savedIds: savedIds ?? this.savedIds,
      activeFilter: activeFilter ?? this.activeFilter,
    );
  }
}

class SupportNotifier extends StateNotifier<SupportState> {
  SupportNotifier(this._ref)
    : super(
        SupportState(
          resources: _defaultResources,
          savedIds: UserDataStore.isLive ? const {} : const {'res-grounding'},
        ),
      ) {
    if (UserDataStore.isLive) {
      _ref.listen<String?>(
        authProvider.select((s) => s.user?.uid),
        (_, uid) => _bindTo(uid),
        fireImmediately: true,
      );
    }
  }

  final Ref _ref;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;
  String? _uid;

  /// Saved state lives in `users/{uid}/savedResources/{resourceId}`; the
  /// resource catalogue itself is bundled, reviewed content (see below).
  void _bindTo(String? uid) {
    _sub?.cancel();
    _sub = null;
    _uid = uid;
    state = state.copyWith(savedIds: const {});
    if (uid == null) return;
    _sub = UserDataStore.savedResources(uid).snapshots().listen((snap) {
      state = state.copyWith(savedIds: {for (final doc in snap.docs) doc.id});
    }, onError: (Object e) => debugPrint('[Support] listener error: $e'));
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  static const List<SupportResource> _defaultResources = [
    SupportResource(
      id: 'res-grounding',
      title: 'Grounding exercise',
      category: 'Grounding',
      durationLabel: '2 min',
      description:
          'Try a quick 5-4-3-2-1 grounding exercise. Notice five things you can see, four you can touch, and three you can hear.',
      sourceName: 'Mental Health America',
      sourceUrl: 'https://mhanational.org',
      reviewDate: 'Nov 2026',
    ),
    SupportResource(
      id: 'res-breathing',
      title: 'Box breathing',
      category: 'Grounding',
      durationLabel: '3 min',
      description:
          'Breathe in for four seconds, hold for four, breathe out for four, and rest for four. Repeat at your own pace.',
      sourceName: 'NHS Every Mind Matters',
      sourceUrl: 'https://www.nhs.uk/every-mind-matters/',
      reviewDate: 'Nov 2026',
    ),
    SupportResource(
      id: 'res-478',
      title: '4-7-8 calm breath',
      category: 'Grounding',
      durationLabel: '2 min',
      description:
          'Inhale quietly through your nose for 4 seconds, hold for 7 seconds, and exhale slowly for 8 seconds.',
      sourceName: 'Cleveland Clinic',
      sourceUrl: 'https://health.clevelandclinic.org',
      reviewDate: 'Nov 2026',
    ),
    SupportResource(
      id: 'res-campus',
      title: 'Campus counseling',
      category: 'Campus',
      durationLabel: 'Info',
      description:
          'Free confidential student counseling and same-day walk-in hours at your university wellness center.',
      sourceName: 'GSU Counseling Center',
      sourceUrl: 'https://counselingcenter.gsu.edu',
      reviewDate: 'Nov 2026',
    ),
    SupportResource(
      id: 'res-peer',
      title: 'Student peer support',
      category: 'Campus',
      durationLabel: 'Chat',
      description:
          'Connect with trained student listeners for everyday stress, homesickness, or academic pressure.',
      sourceName: 'Active Minds',
      sourceUrl: 'https://www.activeminds.org',
      reviewDate: 'Nov 2026',
    ),
    SupportResource(
      id: 'res-urgent',
      title: 'Urgent help',
      category: 'Urgent',
      durationLabel: '24/7',
      description:
          'If you are in crisis or need immediate support, call or text 988 in the US and Canada, or contact local emergency services.',
      sourceName: '988 Suicide & Crisis Lifeline',
      sourceUrl: 'https://988lifeline.org',
      reviewDate: 'Nov 2026',
      isUrgent: true,
    ),
  ];

  void setFilter(String filter) {
    state = state.copyWith(activeFilter: filter);
  }

  void toggleSaved(String resourceId) {
    final next = {...state.savedIds};
    final nowSaved = !next.contains(resourceId);
    if (nowSaved) {
      next.add(resourceId);
    } else {
      next.remove(resourceId);
    }
    state = state.copyWith(savedIds: next);
    final uid = _uid;
    if (UserDataStore.isLive && uid != null) {
      final doc = UserDataStore.savedResources(uid).doc(resourceId);
      unawaited(
        UserDataStore.commit(
          nowSaved
              ? doc.set({'savedAt': DateTime.now().toIso8601String()})
              : doc.delete(),
        ).catchError((Object e) => debugPrint('[Support] save: $e')),
      );
    }
    _ref.read(analyticsLogProvider.notifier).logEvent('resource_save_toggled');
  }
}

/// Reflection AI Prompt Provider (used on Trends screen).
final aiTestCaseProvider = StateProvider<AiFixedTestCase>(
  (ref) => AiFixedTestCase.liveUserHistory,
);

final reflectionPromptProvider =
    FutureProvider<ReflectionPromptResult>((ref) async {
  final user = ref.watch(authProvider).user;
  final remote = ref.watch(remoteConfigProvider);
  final moodsNotifier = ref.watch(moodsProvider.notifier);
  // Watch moods map so prompt updates when a new mood is saved.
  ref.watch(moodsProvider);
  final testCase = ref.watch(aiTestCaseProvider);

  const service = ReflectionAiService();
  return service.generatePrompt(
    aiConsent: user?.aiConsent ?? true,
    remoteConfigEnabled: remote.aiPromptEnabled,
    last7DaysMoods: moodsNotifier.last7Days(),
    testCase: testCase,
  );
});
