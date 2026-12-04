# Mental Zen

A private wellness journal and mood tracker for Android built with Flutter, Material 3, Riverpod, `go_router`, and Firebase.

## Features
- **Authentication**: Email/password, password reset, Google Sign-In, and full account deletion (`deleteUserAccount`).
- **Mood Check-In**: One 1–5 rating per local calendar date (`YYYY-MM-DD`, DST-safe) with retry-preserving error handling.
- **Private Journal**: Device-local draft autosave (`SharedPreferences`), up to 5 tags, tag filtering, soft-delete with Undo, and server-revision conflict detection.
- **Mood Trends & Featured AI Logic**: Apple Sleep–inspired 7/14-day chart with breaks on missing days, plus an optional Gemini reflection prompt (`generateReflectionPrompt`) that sends only a coarse mood pattern (no journal text, tags, dates, or PII) and falls back to `"What stood out about today?"`.
- **Reminders**: Month/Week calendar, local scheduling (`flutter_local_notifications`), FCM `daily-checkin` topic, quiet hours, and Remote Config daily cap (`daily_reminder_cap`).
- **Support & Crisis Access**: Curated non-clinical resources, bookmarking, and a Crisis Sheet reachable from every page header.

---

## Setup & Running Locally

### 1. Prerequisites
- Flutter SDK (`>= 3.47.2`)
- Android Studio + Android Emulator (AVD, e.g. `Vixel_6a`)
- Node.js 20+ & Java 21+ (for Firebase Emulators)
- Firebase CLI: `npm install -g firebase-tools`

### 2. Install Dependencies
```bash
flutter pub get
cd functions && npm install && cd ..
cd rules-test && npm install && cd ..
```

### 3. Add Your Gemini API Key (for Hosted AI Prompt)
1. Get a free key from Google AI Studio (`https://aistudio.google.com/apikey`).
2. Copy `functions/.env.example` to `functions/.env.local` (git-ignored):
   ```bash
   cp functions/.env.example functions/.env.local
   ```
3. Paste your key into `functions/.env.local`:
   ```env
   GEMINI_API_KEY=your-actual-key
   ```

### 4. Start Emulators & Run on Android Emulator
```bash
# Terminal 1: Start Auth, Firestore, Functions & Storage emulators
firebase emulators:start --project mentalzen-48dbc --only auth,firestore,functions,storage

# Terminal 2: Launch Android emulator & run app
flutter emulators --launch Vixel_6a
flutter run
```
> Emulator UI is available at `http://localhost:4000`. If emulators are not running, the app safely falls back to local mock mode.

---

## Running Tests
```bash
# Flutter static analysis & unit/widget tests
flutter analyze
flutter test

# Cloud Functions unit tests
cd functions && npm test

# Firestore & Storage security rules tests (with emulators)
cd rules-test && npm test
```

## Build Release APK
```bash
flutter build apk --release
```
Output: `build/app/outputs/flutter-apk/app-release.apk`.
