import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mental_zen/core/firebase/firebase_bootstrap.dart';
import 'package:mental_zen/core/router/app_router.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/providers/app_providers.dart';
import 'package:mental_zen/services/notification_service.dart';

/// ============================================================================
/// Mental Zen — Entry Point
/// ============================================================================
/// Builds on Flutter + Material 3 + Riverpod + go_router.
/// Connects to Firebase when reachable (otherwise runs in local mock mode),
/// then sets up reminders and push notifications.
/// ============================================================================
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.transparent,
    ),
  );
  await FirebaseBootstrap.initialize();
  if (FirebaseBootstrap.isFirebaseReady) {
    // Must be registered before runApp so terminated-state pushes are handled.
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  }
  try {
    await NotificationService.initialize();
    if (FirebaseBootstrap.isFirebaseReady) {
      await NotificationService.initializeMessaging();
    }
  } catch (e) {
    debugPrint('[main] notifications unavailable: $e');
  }

  runApp(
    const ProviderScope(
      child: MentalZenApp(),
    ),
  );
}

class MentalZenApp extends ConsumerWidget {
  const MentalZenApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    // Keeps scheduled reminders + FCM token in sync without rebuilding the app.
    ref.listen(notificationSyncProvider, (_, _) {});
    NotificationService.onOpenRoute = router.go;
    final pending = NotificationService.takePendingRoute();
    if (pending != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => router.go(pending));
    }

    return MaterialApp.router(
      title: 'Mental Zen',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: router,
    );
  }
}
