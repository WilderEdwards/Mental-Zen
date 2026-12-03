import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:mental_zen/firebase_options.dart';

/// ============================================================================
/// Firebase Bootstrap
/// ============================================================================
/// Connects to the `mentalzen-48dbc` Firebase project using the options that
/// `flutterfire configure` generated in `lib/firebase_options.dart`.
/// Auth, Firestore, Functions and Storage run in the local Emulator Suite
/// (`firebase emulators:start`); Remote Config, Analytics, Crashlytics and
/// Messaging have no emulator and use the real project.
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

      // point auth, firestore, functions and storage at the local emulators
      // localhost turns into 10.0.2.2 on the android emulator automatically
      await FirebaseAuth.instance.useAuthEmulator('localhost', 9099);
      FirebaseFirestore.instance.useFirestoreEmulator('localhost', 8080);
      FirebaseFunctions.instance.useFunctionsEmulator('localhost', 5001);
      await FirebaseStorage.instance.useStorageEmulator('localhost', 9199);

      statusMessage = 'Firebase connected (local emulators).';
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
