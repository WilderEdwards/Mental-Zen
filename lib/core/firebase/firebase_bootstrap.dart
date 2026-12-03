import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:mental_zen/firebase_options.dart';

/// ============================================================================
/// Firebase Bootstrap
/// ============================================================================
/// Connects to the `mentalzen-48dbc` Firebase project using the options that
/// `flutterfire configure` generated in `lib/firebase_options.dart`.
///
/// On success:
///   - `isFirebaseReady == true`, so the notifiers in
///     `lib/providers/app_providers.dart` sync with Auth/Firestore.
///   - Flutter framework and platform errors are reported to Crashlytics.
///
/// If initialization fails (no network on first launch, widget tests, etc.),
/// `isFirebaseReady` stays `false` and the app runs in local mock mode.
/// ============================================================================
class FirebaseBootstrap {
  FirebaseBootstrap._();

  static bool isFirebaseReady = false;
  static String statusMessage =
      'Running in local mock mode (Firebase not configured yet).';

  static Future<void> initialize() async {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      ).timeout(const Duration(seconds: 3));
      isFirebaseReady = true;
      statusMessage = 'Firebase connected (mentalzen-48dbc).';
      _wireCrashlytics();
    } catch (e) {
      isFirebaseReady = false;
      statusMessage =
          'Local mock mode active. Firebase could not be reached at launch.';
      if (kDebugMode) {
        debugPrint('[FirebaseBootstrap] $statusMessage ($e)');
      }
    }
  }

  /// Sends uncaught Flutter + async errors to Crashlytics.
  /// Crash reports never include journal text or mood scores: we only attach
  /// the stack trace that Flutter provides.
  static void _wireCrashlytics() {
    FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
    PlatformDispatcher.instance.onError = (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      return true;
    };
  }
}
