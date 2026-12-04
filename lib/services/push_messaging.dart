import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:mental_zen/core/firebase/firebase_bootstrap.dart';

/// Handles the push side of reminders.
///
/// The app schedules reminders locally with flutter_local_notifications, so
/// this only exists for the case where the process is dead and the scheduled
/// function sends instead. The data payload carries a route so a tap lands on
/// the mood check-in or the editor rather than the home tab.
class PushMessaging {
  PushMessaging._();

  static const String channelId = 'mental_zen_reminders';

  /// Route from a tap that launched the app, if there was one.
  static Future<String?> initialRoute() async {
    if (!FirebaseBootstrap.isFirebaseReady) return null;
    try {
      final message = await FirebaseMessaging.instance.getInitialMessage();
      return message?.data['route'] as String?;
    } catch (error) {
      if (kDebugMode) debugPrint('[PushMessaging] initial message: $error');
      return null;
    }
  }

  /// Route from a tap while the app was already running.
  static void listenForTaps(void Function(String route) open) {
    if (!FirebaseBootstrap.isFirebaseReady) return;
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      final route = message.data['route'] as String?;
      if (route != null && route.isNotEmpty) open(route);
    });
  }
}
