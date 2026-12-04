/// Mirrors `users/{uid}` in Firestore.
///
/// FIREBASE HANDOFF (Wilder):
/// Store under `users/{uid}`. Never include raw journal text or mood scores
/// in analytics or crash reports.
class UserProfile {
  const UserProfile({
    required this.uid,
    required this.email,
    this.name = 'Adi',
    this.timezone = 'America/New_York',
    this.aiConsent = true,
    this.remindersEnabled = true,
    this.quietHoursStart = 22, // 10:00 PM
    this.quietHoursEnd = 7, // 7:00 AM
    this.dailyReminderCap = 2,
    this.weeklyGoal = 5,
    this.hasCompletedSetup = false,
    this.avatarUrl,
  });

  final String uid;
  final String email;
  final String name;
  final String timezone;
  final bool aiConsent;
  final bool remindersEnabled;
  final int quietHoursStart;
  final int quietHoursEnd;
  final int dailyReminderCap;
  final int weeklyGoal;
  final bool hasCompletedSetup;
  final String? avatarUrl;

  UserProfile copyWith({
    String? uid,
    String? email,
    String? name,
    String? timezone,
    bool? aiConsent,
    bool? remindersEnabled,
    int? quietHoursStart,
    int? quietHoursEnd,
    int? dailyReminderCap,
    int? weeklyGoal,
    bool? hasCompletedSetup,
    String? avatarUrl,
  }) {
    return UserProfile(
      uid: uid ?? this.uid,
      email: email ?? this.email,
      name: name ?? this.name,
      timezone: timezone ?? this.timezone,
      aiConsent: aiConsent ?? this.aiConsent,
      remindersEnabled: remindersEnabled ?? this.remindersEnabled,
      quietHoursStart: quietHoursStart ?? this.quietHoursStart,
      quietHoursEnd: quietHoursEnd ?? this.quietHoursEnd,
      dailyReminderCap: dailyReminderCap ?? this.dailyReminderCap,
      weeklyGoal: weeklyGoal ?? this.weeklyGoal,
      hasCompletedSetup: hasCompletedSetup ?? this.hasCompletedSetup,
      avatarUrl: avatarUrl ?? this.avatarUrl,
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'timezone': timezone,
        'aiConsent': aiConsent,
        'remindersEnabled': remindersEnabled,
        'quietHoursStart': quietHoursStart,
        'quietHoursEnd': quietHoursEnd,
        'dailyReminderCap': dailyReminderCap,
        'weeklyGoal': weeklyGoal,
        'hasCompletedSetup': hasCompletedSetup,
        'avatarUrl': avatarUrl,
      };

  factory UserProfile.fromMap(String uid, String email, Map<String, dynamic> map) {
    return UserProfile(
      uid: uid,
      email: email,
      name: (map['name'] as String?) ?? 'Adi',
      timezone: (map['timezone'] as String?) ?? 'America/New_York',
      aiConsent: (map['aiConsent'] as bool?) ?? true,
      remindersEnabled: (map['remindersEnabled'] as bool?) ?? true,
      quietHoursStart: (map['quietHoursStart'] as int?) ?? 22,
      quietHoursEnd: (map['quietHoursEnd'] as int?) ?? 7,
      dailyReminderCap: (map['dailyReminderCap'] as int?) ?? 2,
      weeklyGoal: ((map['weeklyGoal'] as num?)?.toInt() ?? 5).clamp(1, 7),
      hasCompletedSetup: (map['hasCompletedSetup'] as bool?) ?? false,
      avatarUrl: map['avatarUrl'] as String?,
    );
  }
}
