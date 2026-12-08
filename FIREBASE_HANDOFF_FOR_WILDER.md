# Firebase Handoff Guide (for Wilder)

> **Status (Dec 3).** The app ships on local storage: `lib/data/local_store.dart`
> writes check-ins, journal entries, reminders, saved resources and the session
> to the device, and they survive a restart. Nothing is deployed to Firebase,
> because the four functions need the Blaze plan and its payment method. The
> Firebase version of the same layer (`lib/data/firebase_store.dart`, the four
> functions, the rules and their emulator suite) is written, analysed and
> passing, but dormant: it only activates after `flutterfire configure`. See
> [FIREBASE_SETUP.md](FIREBASE_SETUP.md) if that ever changes. The sections below
> describe the schema and the services, so read them as the contract the local
> store and the dormant layer both follow.

This frontend was built on branch `aditauqir-front` with **complete mock/local repositories** so all 13 wireframe screens, charts, offline drafts, conflict dialogs, and AI fixed test cases work out of the box.

## 1. Connect the Firebase Project
1. Install/verify FlutterFire CLI:
   ```bash
   dart pub global activate flutterfire_cli
   flutterfire configure
   ```
   This generates `lib/firebase_options.dart` and `android/app/google-services.json`.
2. In `android/build.gradle.kts` and `android/app/build.gradle.kts`, apply the `com.google.gms.google-services` and `com.google.firebase.crashlytics` plugins (per `flutterfire configure`).
3. In `lib/core/firebase/firebase_bootstrap.dart`:
   - Import `package:mental_zen/firebase_options.dart`.
   - Pass `options: DefaultFirebaseOptions.currentPlatform` to `Firebase.initializeApp(...)`.

## 2. Enable Required Firebase Services (Rubric 1–8 + AI)
1. **Authentication**: Enable **Email/Password** (and optionally Google Sign-In) in Firebase Console -> Authentication -> Sign-in method.
   - Wire `AuthNotifier` in `lib/providers/app_providers.dart` (`TODO(Wilder)` markers) to `FirebaseAuth.instance`.
2. **Cloud Firestore**: Create database in production mode.
   - Schema used by our Dart models (`lib/models/`):
     - `users/{uid}` -> `UserProfile` (`timezone`, `aiConsent`, `remindersEnabled`, `quietHoursStart`, `quietHoursEnd`, `dailyReminderCap`, `hasCompletedSetup`)
     - `users/{uid}/moods/{localDate}` -> `MoodEntry` (`localDate`, `rating` 1..5, `timezone`, `updatedAt`, `note`)
     - `users/{uid}/journal/{entryId}` -> `JournalEntry` (`title`, `body`, `tags` <= 5, `revision`, `updatedAt`, `deletedAt`)
     - `users/{uid}/reminders/{reminderId}` -> `ReminderItem`
     - `users/{uid}/savedResources/{resourceId}` -> saved resource IDs
     - `resources/{resourceId}` -> public read, restricted write
   - **Security Rules**: Deny by default; allow `request.auth != null && request.auth.uid == uid`; validate `rating is int && rating >= 1 && rating <= 5`, `tags.size() <= 5`, `body.size() <= 5000`.
3. **Cloud Storage**: Enable Storage for optional user avatars (`users/{uid}/avatar.jpg`), owner-only read/write, max 2 MB image.
4. **Cloud Messaging (FCM)**: Configure Android notification channel; avoid duplicating local notifications from `flutter_local_notifications`.
5. **Cloud Functions**:
   - `deleteUserAccount`: deletes `users/{uid}` subcollections + Auth record.
   - `generateWeeklyInsight`: writes `users/{uid}/insights/{period}`.
   - `generateReflectionPrompt`: calls Gemini API using **only** `CoarseMoodPattern` (never journal text, tags, dates, raw ratings, or PII), with a 4-second timeout and `ReflectionPromptResult.isSafePrompt()` validation.
6. **Remote Config**: Add boolean parameter `ai_reflection_enabled` (default `true`) and wire `RemoteConfigNotifier` in `lib/providers/app_providers.dart`.
7. **Firebase Analytics**: Wire `AnalyticsLogNotifier.logEvent` to `FirebaseAnalytics.instance.logEvent`. Never log mood scores, prompt inputs, or journal text.
8. **Crashlytics**: Wire `FlutterError.onError` and the `Test Crashlytics` button in `lib/screens/settings/settings_screen.dart` to `FirebaseCrashlytics.instance.crash()`.
