import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:mental_zen/models/reminder_item.dart';
import 'package:mental_zen/models/user_profile.dart';
import 'package:mental_zen/services/reminder_planner.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// ============================================================================
/// Notification Service (local reminders + Firebase Cloud Messaging)
/// ============================================================================
///   - Reminders the user creates are scheduled on the device with
///     flutter_local_notifications, after `ReminderPlanner` drops anything in
///     quiet hours or over the daily cap.
///   - FCM delivers the daily push from the `sendDailyCheckin` function to the
///     `daily-checkin` topic. Android shows it in the background; while the
///     app is open we show it ourselves.
///   - Tapping any reminder opens Today.
///
/// Nothing here runs in widget tests: [initialize] is only called from main().
/// ============================================================================
class NotificationService {
  NotificationService._();

  static const reminderTopic = 'daily-checkin';
  static const _channelId = 'mental_zen_reminders';
  static const _channelName = 'Check-in reminders';
  static const _todayRoute = '/today';

  /// Scheduled reminders use ids 1..n; a foreground push uses 1000.
  static const _pushNotificationId = 1000;

  static final _local = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static bool _messagingReady = false;
  static List<int> _scheduledIds = const [];

  /// Set by the app once the router exists; receives deep-link routes.
  static void Function(String route)? onOpenRoute;

  /// A route from a notification that launched the app before the router
  /// was ready. Consumed by [takePendingRoute].
  static String? _pendingRoute;

  /// Result of the last permission request (true until asked).
  static bool permissionGranted = true;

  static bool get isReady => _ready;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: 'Gentle mood and journal check-ins.',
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

  /// Starts handling foreground pushes and push taps. Call once, after
  /// Firebase is initialized.
  static Future<void> initializeMessaging() async {
    FirebaseMessaging.onMessage.listen(_showForegroundPush);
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
  /// has reminders on, so turning reminders off stops the push too.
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
  /// preferences change.
  static Future<void> syncReminders(
    List<ReminderItem> items,
    UserProfile? user,
  ) async {
    if (!_ready) return;
    for (final id in _scheduledIds) {
      await _local.cancel(id);
    }
    _scheduledIds = const [];
    if (user == null) return;

    final plan = ReminderPlanner.plan(
      items: items,
      remindersEnabled: user.remindersEnabled,
      quietStart: user.quietHoursStart,
      quietEnd: user.quietHoursEnd,
      dailyCap: user.dailyReminderCap,
    );
    final location = _locationFor(user.timezone);
    final ids = <int>[];
    for (final planned in plan) {
      if (!planned.delivers) continue;
      final item = planned.item;
      final when = _nextFire(item, location);
      if (when == null) continue;
      final id = ids.length + 1;
      await _local.zonedSchedule(
        id,
        item.title,
        item.type == 'journal'
            ? 'A few quiet minutes for your journal?'
            : 'How are you feeling right now?',
        when,
        _details,
        payload: jsonEncode({'route': _todayRoute}),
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

  /// Android doesn't show pushes while the app is open, so show it here.
  static Future<void> _showForegroundPush(RemoteMessage message) async {
    final notification = message.notification;
    if (notification == null || !_ready) return;
    await _local.show(
      _pushNotificationId,
      notification.title,
      notification.body,
      _details,
      payload: jsonEncode(message.data),
    );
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
