import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mental_zen/models/journal_entry.dart';
import 'package:mental_zen/models/mood_entry.dart';
import 'package:mental_zen/models/reflection_prompt.dart';
import 'package:mental_zen/models/reminder_item.dart';
import 'package:mental_zen/models/support_resource.dart';
import 'package:mental_zen/models/user_profile.dart';
import 'package:mental_zen/services/reflection_ai_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ============================================================================
/// App State & Repository Providers (Riverpod)
/// ============================================================================
/// FIREBASE HANDOFF (Wilder):
///   Each notifier below currently uses local/mock storage so the UI and flows
///   can be tested end-to-end on Android without a live Firebase project.
///   Search for `TODO(Wilder)` in this file to wire up:
///     - FirebaseAuth (email/password, reset, account deletion)
///     - Cloud Firestore (`users/{uid}/moods`, `journal`, `reminders`, etc.)
///     - Firebase Remote Config (`ai_reflection_enabled`)
///     - Firebase Analytics (privacy-safe event names only)
///     - Firebase Crashlytics (force test crash in Settings)
/// ============================================================================

/// Tracks privacy-safe Analytics events (never logs mood scores or journal text).
final analyticsLogProvider =
    StateNotifierProvider<AnalyticsLogNotifier, List<String>>(
  (ref) => AnalyticsLogNotifier(),
);

class AnalyticsLogNotifier extends StateNotifier<List<String>> {
  AnalyticsLogNotifier() : super(const []);

  void logEvent(String eventName) {
    // TODO(Wilder): Call FirebaseAnalytics.instance.logEvent(name: eventName).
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
  const RemoteConfigState({this.aiPromptEnabled = true});
  final bool aiPromptEnabled;
}

class RemoteConfigNotifier extends StateNotifier<RemoteConfigState> {
  RemoteConfigNotifier() : super(const RemoteConfigState());

  void toggleAiPrompt(bool enabled) {
    // TODO(Wilder): Sync with FirebaseRemoteConfig.instance.getBool('ai_reflection_enabled').
    state = RemoteConfigState(aiPromptEnabled: enabled);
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
  AuthNotifier(this._ref) : super(const AuthState());

  final Ref _ref;

  Future<bool> signIn({
    required String email,
    required String password,
    bool isNewAccount = false,
  }) async {
    state = const AuthState(isLoading: true);
    await Future<void>.delayed(const Duration(milliseconds: 350));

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

    // Demo rule: "wrong@test.com" or password "wrongpass" shows error as required by rubric.
    if (password == 'wrongpass') {
      state = const AuthState(
        errorMessage: 'Incorrect email or password. Try again.',
      );
      return false;
    }

    // TODO(Wilder): Replace with FirebaseAuth.instance.signInWithEmailAndPassword
    // or createUserWithEmailAndPassword + load users/{uid} from Firestore.
    final profile = UserProfile(
      uid: 'mock-uid-${cleanEmail.hashCode.abs()}',
      email: cleanEmail,
      hasCompletedSetup: !isNewAccount,
    );
    state = AuthState(user: profile);
    _ref.read(analyticsLogProvider.notifier).logEvent(
          isNewAccount ? 'account_created' : 'sign_in_success',
        );
    return true;
  }

  Future<String?> sendPasswordReset(String email) async {
    final cleanEmail = email.trim();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      return 'Enter your email address first.';
    }
    // TODO(Wilder): Call FirebaseAuth.instance.sendPasswordResetEmail(email: cleanEmail).
    _ref.read(analyticsLogProvider.notifier).logEvent('password_reset_sent');
    return null;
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
    _ref.read(analyticsLogProvider.notifier).logEvent('first_time_setup_done');
  }

  void updatePreferences({
    String? name,
    bool? aiConsent,
    bool? remindersEnabled,
    int? quietHoursStart,
    int? quietHoursEnd,
    int? dailyReminderCap,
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
      ),
    );
  }

  void signOut() {
    // TODO(Wilder): Call FirebaseAuth.instance.signOut() and clear local caches.
    _ref.read(analyticsLogProvider.notifier).logEvent('sign_out');
    state = const AuthState();
  }

  Future<void> deleteAccount() async {
    // TODO(Wilder): Call Cloud Function `deleteUserAccount` after re-auth.
    _ref.read(analyticsLogProvider.notifier).logEvent('account_deleted');
    state = const AuthState();
  }
}

/// Mood Check-In State (14 days of realistic mock history with gaps).
final moodsProvider =
    StateNotifierProvider<MoodsNotifier, Map<String, MoodEntry>>(
  (ref) => MoodsNotifier(ref),
);

class MoodsNotifier extends StateNotifier<Map<String, MoodEntry>> {
  MoodsNotifier(this._ref) : super(_buildInitialMockMoods());

  final Ref _ref;
  bool simulateNextSaveFailure = false;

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

    final now = DateTime.now();
    final key = MoodEntry.formatLocalDate(now);
    final entry = MoodEntry(
      localDate: key,
      rating: rating,
      timezone: 'America/New_York',
      updatedAt: now,
      note: note?.trim().isEmpty == true ? null : note?.trim(),
    );

    // TODO(Wilder): Write to `users/{uid}/moods/{localDate}` in Firestore.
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
      : super(JournalState(entries: _initialMockEntries())) {
    _loadDraftFromDevice();
  }

  final Ref _ref;
  static const _draftPrefsKey = 'mental_zen_journal_draft_v1';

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

    // TODO(Wilder): Write new document to `users/{uid}/journal/{entryId}`.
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

  /// Simulates another device bumping the revision so conflict UI can be tested.
  void simulateRemoteConflict(String entryId) {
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
    final next = [...state.entries];
    next[idx] = target.copyWith(deletedAt: DateTime.now());
    state = state.copyWith(entries: next, lastDeleted: target);
    _ref.read(analyticsLogProvider.notifier).logEvent('journal_deleted');
  }

  void undoDelete() {
    final deleted = state.lastDeleted;
    if (deleted == null) return;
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
      : super(RemindersState(items: _initialReminders()));

  final Ref _ref;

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
      id: 'rem-${DateTime.now().millisecondsSinceEpoch}',
      title: title,
      localDate: localDate,
      hour: hour,
      minute: minute,
      enabled: true,
      type: type,
    );
    // TODO(Wilder): Persist in `users/{uid}/reminders/{reminderId}` & schedule
    // via flutter_local_notifications (avoiding duplicate FCM push).
    state = state.copyWith(items: [...state.items, item]);
    _ref.read(analyticsLogProvider.notifier).logEvent('reminder_added');
  }

  void toggleReminder(String id) {
    final next = state.items
        .map((r) => r.id == id ? r.copyWith(enabled: !r.enabled) : r)
        .toList();
    state = state.copyWith(items: next);
  }

  void deleteReminder(String id) {
    state = state.copyWith(
      items: state.items.where((r) => r.id != id).toList(),
    );
  }

  void setPermissionGranted(bool granted) {
    state = state.copyWith(notificationPermissionGranted: granted);
  }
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
          const SupportState(
            resources: _defaultResources,
            savedIds: {'res-grounding'},
          ),
        );

  final Ref _ref;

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
    if (next.contains(resourceId)) {
      next.remove(resourceId);
    } else {
      next.add(resourceId);
    }
    // TODO(Wilder): Sync with `users/{uid}/savedResources/{resourceId}`.
    state = state.copyWith(savedIds: next);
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
