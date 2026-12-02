import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// ============================================================================
/// Firebase Bootstrap & Handoff Status
/// ============================================================================
/// FIREBASE HANDOFF (for Wilder):
///   1. Run `flutterfire configure` in the repo root to generate
///      `lib/firebase_options.dart` and `android/app/google-services.json`.
///   2. Pass `options: DefaultFirebaseOptions.currentPlatform` to
///      `Firebase.initializeApp(...)` below.
///   3. Once `isFirebaseReady == true`, swap the mock repository providers in
///      `lib/providers/app_providers.dart` to the Firestore/Auth implementations.
///
/// Until Firebase is configured, `isFirebaseReady` safely stays `false` and the
/// app runs in full local/mock mode with zero crashes.
/// ============================================================================
class FirebaseBootstrap {
  FirebaseBootstrap._();

  static bool isFirebaseReady = false;
  static String statusMessage =
      'Running in local mock mode (Firebase not configured yet).';

  static Future<void> initialize() async {
    try {
      // TODO(Wilder): Import `firebase_options.dart` and pass
      // `options: DefaultFirebaseOptions.currentPlatform`.
      await Firebase.initializeApp().timeout(const Duration(seconds: 3));
      isFirebaseReady = true;
      statusMessage = 'Firebase connected.';
    } catch (e) {
      isFirebaseReady = false;
      statusMessage =
          'Local mock mode active. Connect Firebase via flutterfire configure.';
      if (kDebugMode) {
        debugPrint('[FirebaseBootstrap] $statusMessage ($e)');
      }
    }
  }
}
