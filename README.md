# Mental Zen — Private Mental Wellness Journal

Mental Zen is a private, non-clinical mental wellness journal and mood tracker for Android built with **Flutter**, **Material 3**, **Riverpod**, **`go_router`**, and **Firebase** (Auth, Cloud Firestore, Cloud Functions, Cloud Storage, FCM, Remote Config, Crashlytics, Analytics).

---

## Product Case Study

### Audience & Problem
- **Intended Users**: Undergraduate college students managing daily academic stress who want a low-friction, private space to track mood and reflect without clinical judgment or notification fatigue.
- **Problem**: Many wellness apps expose sensitive journal text to third-party analytics/LLMs, overwhelm users with unrequested notifications, or present sparse mood logs as misleading continuous trends.
- **Constraints & Non-Clinical Boundary**: Mental Zen is **not** a clinical or diagnostic tool. Every insight, trend, and support sheet includes an explicit non-diagnostic disclosure, and an **Urgent Help (988 / Crisis Text Line / GSU Counseling Center)** sheet is reachable from every screen header.

### MVP Scope & Measured Outcomes
- **Private-by-Default Storage**: Owner-only `users/{uid}` Firestore & Storage security rules with forward-only `revision` conflict checks (`23/23` rules tests passing against local emulators).
- **DST-Safe Mood Check-In**: One `1–5` rating per local calendar date (`YYYY-MM-DD`) with retry-preserving error recovery.
- **Private Journal**: Device-local draft autosave (`SharedPreferences`), up to 5 tags, tag filtering, soft-delete with Undo, and optimistic concurrency.
- **Honest Trends & Featured AI Logic**: 7/14-day Apple Sleep–inspired timeline that breaks on missing days, plus an optional Gemini reflection prompt (`generateReflectionPrompt`) that sends **only** `{pattern, coverageBucket}` (never journal text, tags, dates, or PII) and falls back to `"What stood out about today?"` on `<3` entries, opt-out, timeout, or unsafe output (`13/13` Flutter tests & `8/8` Cloud Functions tests passing).
- **Fatigue-Free Reminders**: Month/Week calendar, overnight quiet hours (`22:00–07:00`), and Remote Config daily cap (`daily_reminder_cap`), with clear UI explanations for suppressed reminders.

---

## Screenshots

| First Launch | Sign In | Today Dashboard | Mood Check-In |
| :---: | :---: | :---: | :---: |
| ![First Launch](docs/screenshots/01_launch.png) | ![Sign In](docs/screenshots/02_signin.png) | ![Today](docs/screenshots/03_today.png) | ![Mood Check-In](docs/screenshots/04_mood_checkin.png) |

| Journal Library | Private Journal Editor | Mood Timeline & AI Prompt | AI Privacy Debug Info |
| :---: | :---: | :---: | :---: |
| ![Journal Library](docs/screenshots/05_journal.png) | ![Journal Editor](docs/screenshots/06_journal_editor.png) | ![Trends AI](docs/screenshots/07b_trends_ai.png) | ![Trends Debug](docs/screenshots/07c_trends_debug.png) |

| Reminders & Quiet Hours | Support Resources | Profile & AI Eval Controls | Urgent Help (Crisis Sheet) |
| :---: | :---: | :---: | :---: |
| ![Reminders](docs/screenshots/08_reminders.png) | ![Support](docs/screenshots/09_support.png) | ![Settings](docs/screenshots/10_settings.png) | ![Crisis Sheet](docs/screenshots/11_crisis_sheet.png) |

---

## Architecture & Data Flow

```mermaid
flowchart LR
    UI["Flutter UI (Material 3 + go_router)"] --> Providers["Riverpod Providers & UserDataStore"]
    Providers --> Auth["Firebase Auth"]
    Providers --> Firestore["Cloud Firestore (users/{uid}/...)"]
    Providers --> Storage["Cloud Storage (users/{uid}/avatar)"]
    Providers --> Functions["Cloud Functions (us-central1)"]
    Functions --> Gemini["Gemini API (Coarse pattern only)"]
    Functions --> Firestore
    Providers --> Local["SharedPreferences & Local Notifications"]
```

### Feature Map
- `lib/screens/onboarding/` — First Launch, Sign In, and First-Time Setup
- `lib/screens/today/` — Today dashboard & 1–5 Mood Check-In (`MoodEntry`)
- `lib/screens/journal/` — Journal Library (tag filters, soft delete/Undo) & borderless Editor (autosave, revision conflicts)
- `lib/screens/trends/` — 7D/14D Mood Timeline chart & Featured AI Reflection Prompt
- `lib/screens/reminders/` — Month/Week calendar & `ReminderPlanner` (quiet hours + daily cap)
- `lib/screens/support/` — Categorized non-clinical resources, bookmarking, & `CrisisSheet`
- `lib/screens/settings/` — Profile, weekly goal, AI consent, Remote Config & fixed AI evaluation test cases
- `functions/index.js` — `deleteUserAccount`, `updateWeeklyInsight`, `countJournalTags`, `sendDailyCheckin`, `generateReflectionPrompt`
- `firestore.rules` & `storage.rules` — Owner-only access, schema validation, and forward-only revisions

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
1. Get a key from Google AI Studio (`https://aistudio.google.com/apikey`).
2. Copy `functions/.env.example` to `functions/.env.local` (git-ignored):
   ```bash
   cp functions/.env.example functions/.env.local
   ```
3. Paste your key into `functions/.env.local`:
   ```env
   GEMINI_API_KEY=your-actual-key
   ```

### 4. Start Emulators, Seed Synthetic Demo Data & Run App
```bash
# Terminal 1: Start Auth, Firestore, Functions & Storage emulators
firebase emulators:start --project mentalzen-48dbc --only auth,firestore,functions,storage

# Terminal 2: Seed synthetic demo account (adi@student.gsu.edu / mentalzen123)
node functions/seed_demo.js

# Terminal 3: Launch Android emulator & run app
flutter emulators --launch Vixel_6a
flutter run
```
> Emulator UI is available at `http://localhost:4000`. If emulators are not running, the app safely falls back to local mock mode.

---

## Running Tests

```bash
# Flutter static analysis & unit/widget tests (13 tests)
flutter analyze
flutter test

# Cloud Functions unit tests (8 tests)
cd functions && npm test

# Firestore & Storage security rules tests (23 tests across 4 suites)
cd rules-test && npm test
```

## Build Release APK
```bash
flutter build apk --release
```
Download prebuilt APK: [v1.0.0 Release](https://github.com/WilderEdwards/Mental-Zen/releases/tag/v1.0.0)

---

## Team Ownership & Attribution

- **Adi Tauqir (`aditauqir`)** — Frontend UI, Material 3 theme, `go_router` navigation, Today/Mood Check-In, Journal Library & Editor with autosave, Apple Sleep–style Trends chart, Reminders calendar, Support & Crisis Sheet, Profile/Settings, Featured AI Reflection service & evaluation test cases, and `seed_demo.js`.
  - Key PR & commits: PR `#2` (`0fcf6c0`), `eda500e`..`c998a00`, `ec3d436`, `198742e`
- **Wilder Edwards (`WilderEdwards`)** — Firebase integration (`firebase_bootstrap.dart`), Auth & Google Sign-In, `UserDataStore` Firestore sync, `firestore.rules` & `storage.rules`, `rules-test` emulator suite, `ReminderPlanner` & local/FCM notifications, Cloud Functions (`deleteUserAccount`, `updateWeeklyInsight`, `countJournalTags`, `sendDailyCheckin`), Remote Config & Crashlytics.
  - Key PR & commits: PR `#3` (`ba35050`), `1af3a13`..`eb03964`

---

## Known Limitations & Next Work
- **Offline Queue**: Mood & journal writes rely on Firestore persistence and local draft autosave; an explicit offline sync status indicator would improve clarity on flaky campus Wi-Fi.
- **Multi-Week Insights**: Current Cloud Function window covers 14 local days; extending to 30/90-day summaries is a natural next step.
- **Automated Integration Tests**: UI flows are currently verified via widget tests and manual emulator walkthroughs; adding end-to-end `integration_test` scripts would further harden regression coverage.
