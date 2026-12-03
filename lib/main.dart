import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mental_zen/core/firebase/firebase_bootstrap.dart';
import 'package:mental_zen/core/router/app_router.dart';
import 'package:mental_zen/core/theme/app_theme.dart';

/// ============================================================================
/// Mental Zen — Entry Point
/// ============================================================================
/// Builds on Flutter + Material 3 + Riverpod + go_router.
/// Runs cleanly in local mock mode out of the box, and connects to Firebase
/// automatically once Wilder runs `flutterfire configure`.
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

    return MaterialApp.router(
      title: 'Mental Zen',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: router,
    );
  }
}
