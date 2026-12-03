import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:mental_zen/models/mood_entry.dart';
import 'package:mental_zen/models/reminder_item.dart';
import 'package:mental_zen/models/user_profile.dart';
import 'package:mental_zen/services/reminder_planner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// ============================================================================
/// Notification Service (local reminders + Firebase Cloud Messaging)
/// ============================================================================
/// Delivery model:
///   - Reminders the user creates are scheduled ON DEVICE with
///     flutter_local_notifications, after `ReminderPlanner` removes anything
///     inside quiet hours or over the daily cap.
///   - The server sends one DATA-ONLY push a day to the `daily-checkin` topic.
///     The app (foreground or background) decides whether to show it with the
///     same planner rules, so pushes never bypass quiet hours or the cap.
///   - Tapping any notification deep-links to its `route` payload.
///
/// Nothing here runs in widget tests: [initialize] is only called from main().
/// ============================================================================
class NotificationService {
  NotificationService._();

  static const reminderTopic = 'daily-checkin';
  static const _channelId = 'mental_zen_reminders';
  static const _channelName = 'Check-in reminders';
  static const _prefsKey = 'mental_zen_reminder_rules_v1';
  static const _pushCountKey = 'mental_zen_pushes_shown_v1';

  /// Scheduled reminder ids live in [1, 1000); pushes use 1000.
  static const _pushNotificationId = 1000;

  static final _local = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static List<int> _scheduledIds = const [];

  /// Set by the app once the router exists; receives deep-link routes.
  static void Function(String route)? onOpenRoute;

  /// A route from a notification that launched the app before the router
  /// was ready. Consumed by [takePendingRoute].
  static String? _pendingRoute;

  static bool get isReady => _ready;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: 'Gentle mood and journal check-ins.',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    ),
  );

  /// Initializes local notifications and timezone data.
  /// Returns whether the user has granted notification permission.
  static Future<bool> initialize() async {
    tz_data.initializeTimeZones();
    await _local.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: (r) => _open(r.payload),
    );
    final launch = await _local.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      _pendingRoute = _routeFrom(launch!.notificationResponse?.payload);
    }
    final android = _local.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: 'Gentle mood and journal check-ins.',
      ),
    );
    permissionGranted = await android?.requestNotificationsPermission() ?? false;
    _ready = true;
    return permissionGranted;
  }

  /// Result of the last permission request (true until asked).
  static bool permissionGranted = true;

  static bool _messagingReady = false;

  /// Starts handling foreground pushes and notification taps. Call once,
  /// after Firebase is initialized.
  static Future<void> initializeMessaging() async {
    FirebaseMessaging.onMessage.listen(_showPushIfAllowed);
    FirebaseMessaging.onMessageOpenedApp
        .listen((m) => _open(jsonEncode(m.data)));
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) _pendingRoute = _routeFrom(jsonEncode(initial.data));
    _messagingReady = true;
  }

  /// This device's FCM token, or null when FCM is unavailable (no Google
  /// Play services, offline on first launch).
  static Future<String?> currentToken() async {
    if (!_messagingReady) return null;
    try {
      return await FirebaseMessaging.instance.getToken();
    } catch (e) {
      debugPrint('[Notifications] FCM token unavailable: $e');
      return null;
    }
  }

  static Stream<String> get onTokenRefresh =>
      FirebaseMessaging.instance.onTokenRefresh;

  /// Subscribes this device to the daily check-in topic only while the user
  /// has reminders on. (The `syncReminderTopic` Cloud Function mirrors this
  /// server-side from `users/{uid}.fcmToken`.)
  static Future<void> setTopicSubscription(bool subscribed) async {
    if (!_messagingReady) return;
    try {
      if (subscribed) {
        await FirebaseMessaging.instance.subscribeToTopic(reminderTopic);
      } else {
        await FirebaseMessaging.instance.unsubscribeFromTopic(reminderTopic);
      }
    } catch (e) {
      debugPrint('[Notifications] topic update failed: $e');
    }
  }

  static String? takePendingRoute() {
    final route = _pendingRoute;
    _pendingRoute = null;
    return route;
  }

  /// Re-schedules every reminder from scratch whenever reminders or
  /// preferences change. Also saves the rules for the background isolate.
  static Future<void> syncReminders(
    List<ReminderItem> items,
    UserProfile? user,
  ) async {
    if (!_ready) return;
    for (final id in _scheduledIds) {
      await _local.cancel(id);
    }
    _scheduledIds = const [];
    if (user == null) {
      await _saveRules(null, const []);
      return;
    }

    final plan = ReminderPlanner.plan(
      items: items,
      remindersEnabled: user.remindersEnabled,
      quietStart: user.quietHoursStart,
      quietEnd: user.quietHoursEnd,
      dailyCap: user.dailyReminderCap,
    );
    final delivered = plan.where((p) => p.delivers).map((p) => p.item).toList();
    final location = _locationFor(user.timezone);
    final ids = <int>[];
    for (var i = 0; i < delivered.length && i < 999; i++) {
      final item = delivered[i];
      final when = _nextFire(item, location);
      if (when == null) continue;
      final id = i + 1;
      await _local.zonedSchedule(
        id,
        item.title,
        item.type == 'journal'
            ? 'A few quiet minutes for your journal?'
            : 'How are you feeling right now?',
        when,
        _details,
        payload: jsonEncode({
          'route': item.type == 'journal' ? '/journal/editor' : '/mood-check-in',
        }),
        // Inexact: no exact-alarm permission needed, and Android may batch
        // it by a few minutes to save battery.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents:
            item.repeatDaily ? DateTimeComponents.time : null,
      );
      ids.add(id);
    }
    _scheduledIds = ids;
    await _saveRules(user, delivered);
  }

  static tz.Location _locationFor(String name) {
    try {
      return tz.getLocation(name);
    } catch (_) {
      return tz.getLocation('America/New_York');
    }
  }

  static tz.TZDateTime? _nextFire(ReminderItem item, tz.Location location) {
    final now = tz.TZDateTime.now(location);
    if (item.repeatDaily) {
      var next = tz.TZDateTime(
        location, now.year, now.month, now.day, item.hour, item.minute);
      if (!next.isAfter(now)) next = next.add(const Duration(days: 1));
      return next;
    }
    final parts = item.localDate.split('-').map(int.tryParse).toList();
    if (parts.length != 3 || parts.contains(null)) return null;
    final once = tz.TZDateTime(
        location, parts[0]!, parts[1]!, parts[2]!, item.hour, item.minute);
    return once.isAfter(now) ? once : null;
  }

  /// Stores only scheduling rules (hours, cap, reminder times) on device so
  /// the background push handler can apply them. No mood data is stored.
  static Future<void> _saveRules(
    UserProfile? user,
    List<ReminderItem> delivered,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    if (user == null) {
      await prefs.remove(_prefsKey);
      return;
    }
    await prefs.setString(
      _prefsKey,
      jsonEncode({
        'enabled': user.remindersEnabled,
        'quietStart': user.quietHoursStart,
        'quietEnd': user.quietHoursEnd,
        'cap': user.dailyReminderCap,
        'minutes': [for (final r in delivered) r.hour * 60 + r.minute],
      }),
    );
  }

  /// Applies quiet hours + cap to a data-only push, then shows it.
  /// Safe to call from the background isolate.
  static Future<void> _showPushIfAllowed(RemoteMessage message) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null) return; // Signed out on this device.
    final rules = jsonDecode(raw) as Map<String, dynamic>;
    final now = DateTime.now();
    final today = MoodEntry.formatLocalDate(now);
    final pushes = jsonDecode(prefs.getString(_pushCountKey) ?? '{}')
        as Map<String, dynamic>;
    final pushesToday = (pushes[today] as int?) ?? 0;
    final minutesNow = now.hour * 60 + now.minute;
    final firedSoFar = ((rules['minutes'] as List<dynamic>?) ?? const [])
        .whereType<int>()
        .where((m) => m <= minutesNow)
        .length;

    final allowed = ReminderPlanner.allowPush(
      hour: now.hour,
      remindersEnabled: rules['enabled'] as bool? ?? true,
      quietStart: rules['quietStart'] as int? ?? 22,
      quietEnd: rules['quietEnd'] as int? ?? 7,
      dailyCap: rules['cap'] as int? ?? 2,
      deliveredToday: firedSoFar + pushesToday,
    );
    if (!allowed) {
      debugPrint('[Notifications] push suppressed by quiet hours/cap');
      return;
    }
    if (!_ready) {
      await _local.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
    }
    await _local.show(
      _pushNotificationId,
      message.data['title'] as String? ?? 'Mood check-in',
      message.data['body'] as String? ?? 'How are you feeling?',
      _details,
      payload: jsonEncode(message.data),
    );
    await prefs.setString(_pushCountKey, jsonEncode({today: pushesToday + 1}));
  }

  static String? _routeFrom(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final route = (jsonDecode(payload) as Map<String, dynamic>)['route'];
      // Only allow in-app paths, never external URLs.
      if (route is String && route.startsWith('/')) return route;
    } catch (_) {}
    return null;
  }

  static void _open(String? payload) {
    final route = _routeFrom(payload);
    if (route == null) return;
    final open = onOpenRoute;
    if (open != null) {
      open(route);
    } else {
      _pendingRoute = route;
    }
  }
}

/// Background/terminated-state FCM handler (runs in its own isolate).
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await NotificationService._showPushIfAllowed(message);
}
