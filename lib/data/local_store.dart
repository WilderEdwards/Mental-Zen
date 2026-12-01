import 'dart:convert';

import 'package:mental_zen/models/journal_entry.dart';
import 'package:mental_zen/models/mood_entry.dart';
import 'package:mental_zen/models/reminder_item.dart';
import 'package:mental_zen/models/user_profile.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ============================================================================
/// Local Store — the on-device database
/// ============================================================================
/// There is no deployed backend, so everything a person writes lives in this
/// app's own preferences on the phone. The class is deliberately dumb: it
/// encodes one list under one key and decodes it back. The notifiers keep the
/// seeds, the merging and the revision rules.
///
/// Every method fails soft. A widget test has no plugin behind
/// [SharedPreferences], and a full disk fails the same way: the caller keeps
/// its in-memory state and nothing throws at the user.
/// ============================================================================
class LocalStore {
  LocalStore._();

  static const _moodsKey = 'mz.moods.v1';
  static const _journalKey = 'mz.journal.v1';
  static const _remindersKey = 'mz.reminders.v1';
  static const _savedKey = 'mz.savedResources.v1';
  static const _profileKey = 'mz.profile.v1';
  static const _sessionKey = 'mz.session.v1';

  /// Owned by the journal editor, but a deleted account should take it too.
  static const journalDraftKey = 'mental_zen_journal_draft_v1';

  static Future<SharedPreferences?> _prefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  static Future<String?> _read(String key) async {
    try {
      return (await _prefs())?.getString(key);
    } catch (_) {
      return null;
    }
  }

  static Future<void> _write(String key, Object value) async {
    try {
      await (await _prefs())?.setString(key, jsonEncode(value));
    } catch (_) {
      // Keep the in-memory state; losing one write is better than a crash.
    }
  }

  // --- mood check-ins ------------------------------------------------------

  /// Null means "this device has never stored a check-in", which lets the
  /// notifier keep its demo week instead of showing an empty chart.
  static Future<Map<String, MoodEntry>?> loadMoods() async {
    final raw = await _read(_moodsKey);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final out = <String, MoodEntry>{};
      decoded.forEach((localDate, value) {
        if (value is! Map<String, dynamic>) return;
        final entry = _moodFromJson(value, localDate);
        if (entry != null) out[localDate] = entry;
      });
      return out;
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveMoods(Map<String, MoodEntry> moods) => _write(
        _moodsKey,
        {
          for (final entry in moods.entries)
            entry.key: _moodToJson(entry.value),
        },
      );

  static Map<String, dynamic> _moodToJson(MoodEntry entry) => {
        'rating': entry.rating,
        'timezone': entry.timezone,
        'updatedAt': entry.updatedAt.toIso8601String(),
        if (entry.note != null && entry.note!.isNotEmpty) 'note': entry.note,
      };

  static MoodEntry? _moodFromJson(Map<String, dynamic> json, String localDate) {
    final rating = (json['rating'] as num?)?.toInt();
    // A rating outside one to five would throw in the constructor, so a
    // corrupted row is dropped rather than trusted.
    if (rating == null || rating < 1 || rating > 5) return null;
    return MoodEntry(
      localDate: localDate,
      rating: rating,
      timezone: (json['timezone'] as String?) ?? 'America/New_York',
      updatedAt:
          DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
              DateTime.now(),
      note: json['note'] as String?,
    );
  }

  // --- journal -------------------------------------------------------------

  static Future<List<JournalEntry>?> loadJournal() async {
    final raw = await _read(_journalKey);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return [
        for (final value in decoded)
          if (value is Map<String, dynamic>) _journalFromJson(value),
      ];
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveJournal(List<JournalEntry> entries) => _write(
        _journalKey,
        [
          for (final entry in entries)
            {
              'id': entry.id,
              'title': entry.title,
              'body': entry.body,
              'tags': entry.tags,
              'revision': entry.revision,
              'updatedAt': entry.updatedAt.toIso8601String(),
              if (entry.deletedAt != null)
                'deletedAt': entry.deletedAt!.toIso8601String(),
            },
        ],
      );

  static JournalEntry _journalFromJson(Map<String, dynamic> json) {
    final rawTags = (json['tags'] as List<dynamic>?) ?? const [];
    return JournalEntry(
      id: (json['id'] as String?) ?? 'j-${json.hashCode.abs()}',
      title: (json['title'] as String?) ?? '',
      body: (json['body'] as String?) ?? '',
      tags: rawTags.map((tag) => tag.toString()).take(JournalEntry.maxTags).toList(),
      revision: (json['revision'] as num?)?.toInt() ?? 1,
      updatedAt:
          DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
              DateTime.now(),
      deletedAt: DateTime.tryParse(json['deletedAt'] as String? ?? ''),
    );
  }

  // --- reminders -----------------------------------------------------------

  static Future<List<ReminderItem>?> loadReminders() async {
    final raw = await _read(_remindersKey);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return [
        for (final value in decoded)
          if (value is Map<String, dynamic>) _reminderFromJson(value),
      ];
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveReminders(List<ReminderItem> reminders) => _write(
        _remindersKey,
        [
          for (final item in reminders)
            {
              'id': item.id,
              'title': item.title,
              'localDate': item.localDate,
              'hour': item.hour,
              'minute': item.minute,
              'enabled': item.enabled,
              'type': item.type,
              'repeatDaily': item.repeatDaily,
            },
        ],
      );

  static ReminderItem _reminderFromJson(Map<String, dynamic> json) {
    return ReminderItem(
      id: (json['id'] as String?) ?? 'rem-${json.hashCode.abs()}',
      title: (json['title'] as String?) ?? 'Mood check-in',
      localDate: (json['localDate'] as String?) ?? '',
      hour: ((json['hour'] as num?)?.toInt() ?? 19).clamp(0, 23),
      minute: ((json['minute'] as num?)?.toInt() ?? 0).clamp(0, 59),
      enabled: (json['enabled'] as bool?) ?? true,
      type: (json['type'] as String?) ?? 'mood',
      repeatDaily: (json['repeatDaily'] as bool?) ?? true,
    );
  }

  // --- saved support resources --------------------------------------------

  static Future<Set<String>?> loadSavedResources() async {
    try {
      final stored = (await _prefs())?.getStringList(_savedKey);
      return stored?.toSet();
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveSavedResources(Set<String> ids) async {
    try {
      await (await _prefs())?.setStringList(_savedKey, ids.toList());
    } catch (_) {}
  }

  // --- profile and session -------------------------------------------------

  static Future<UserProfile?> loadProfile() async {
    final raw = await _read(_profileKey);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final uid = json['uid'] as String?;
      final email = json['email'] as String?;
      if (uid == null || email == null) return null;
      return UserProfile(
        uid: uid,
        email: email,
        name: (json['name'] as String?) ?? 'Adi',
        timezone: (json['timezone'] as String?) ?? 'America/New_York',
        aiConsent: (json['aiConsent'] as bool?) ?? true,
        remindersEnabled: (json['remindersEnabled'] as bool?) ?? true,
        quietHoursStart: (json['quietHoursStart'] as num?)?.toInt() ?? 22,
        quietHoursEnd: (json['quietHoursEnd'] as num?)?.toInt() ?? 7,
        dailyReminderCap: (json['dailyReminderCap'] as num?)?.toInt() ?? 2,
        hasCompletedSetup: (json['hasCompletedSetup'] as bool?) ?? false,
        avatarPath: json['avatarPath'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveProfile(UserProfile profile) => _write(
        _profileKey,
        {
          'uid': profile.uid,
          'email': profile.email,
          'name': profile.name,
          'timezone': profile.timezone,
          'aiConsent': profile.aiConsent,
          'remindersEnabled': profile.remindersEnabled,
          'quietHoursStart': profile.quietHoursStart,
          'quietHoursEnd': profile.quietHoursEnd,
          'dailyReminderCap': profile.dailyReminderCap,
          'hasCompletedSetup': profile.hasCompletedSetup,
          if (profile.avatarPath != null) 'avatarPath': profile.avatarPath,
        },
      );

  /// Ends the session without touching the profile, so signing back in
  /// restores the name and preferences rather than resetting them.
  static Future<void> setSignedIn(bool signedIn) async {
    try {
      final prefs = await _prefs();
      if (prefs == null) return;
      if (signedIn) {
        await prefs.setBool(_sessionKey, true);
      } else {
        await prefs.remove(_sessionKey);
      }
    } catch (_) {}
  }

  static Future<bool> isSignedIn() async {
    try {
      return (await _prefs())?.getBool(_sessionKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Deleting an account is the one path that does remove the writing.
  static Future<void> clearAll() async {
    try {
      final prefs = await _prefs();
      if (prefs == null) return;
      for (final key in [
        _moodsKey,
        _journalKey,
        _remindersKey,
        _savedKey,
        _profileKey,
        _sessionKey,
        journalDraftKey,
      ]) {
        await prefs.remove(key);
      }
    } catch (_) {}
  }
}
