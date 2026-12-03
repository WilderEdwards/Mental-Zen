# Handoff for Adi (Firebase integration)

Your mock frontend is now hooked up to Firebase on the `firebase-integration` branch. This covers what changed in your screens, how to run it, what I need you to review, and what's still yours from the proposal.

`FIREBASE_HANDOFF_FOR_WILDER.md` is done and out of date now. All the `TODO(Wilder)` markers are gone.

## How it runs

We went **local-only** so nobody needs a paid Firebase plan:

- **Auth, Firestore, Functions and Storage** run in the Firebase Emulator Suite on your computer. The app always connects to them (`lib/core/firebase/firebase_bootstrap.dart`).
- **Remote Config, Analytics, Crashlytics and Messaging** have no emulator, so they use the real `mentalzen-48dbc` project. All free.
- If Firebase fails to start (widget tests, for example), the app still falls back to your mock data, so `flutter test` works as before.

### Setup (once)

1. Install the Firebase CLI: `npm i -g firebase-tools`, then `firebase login`.
2. You need **Java 21 or newer** for the emulators. Android Studio's bundled one works:
   `export JAVA_HOME=<android studio>/jbr` (on Wilder's machine: `~/.local/share/JetBrains/Toolbox/apps/android-studio/jbr`).
3. `cd functions && npm install`
4. **Google sign-in on your machine:** your debug keystore has a different SHA-1 from Wilder's. Get yours with
   `keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android | grep SHA1`
   and send it to Wilder (or add it in Firebase console → Project settings → Android app). Email sign-in works without this.

### Every time

```bash
# terminal 1, repo root
firebase emulators:start --project mentalzen-48dbc --only auth,firestore,functions,storage

# terminal 2
flutter emulators --launch <your AVD>
flutter run
```

Use the **Android emulator (AVD)**, not a physical phone: the app reaches your computer at `10.0.2.2`. The emulator UI at http://localhost:4000 shows users, documents and uploaded files, which is handy for the demo.

### Tests

| Command | What it checks |
|---|---|
| `flutter test` | Your existing tests plus `test/reminder_planner_test.dart` (quiet hours / daily cap) |
| `cd functions && npm test` | Trend math: 4/5/6-day boundaries, gaps, non-diagnostic disclaimer |
| `cd rules-test && npm install && npm test` | 23 security-rules tests: cross-account reads denied, rating 0/6/3.5 rejected, 5000/5001 body length, storage owner-only, etc. |
| `cd rules-test && npm run check-functions` | Live end-to-end on the emulators: sign up, log moods, triggers write `insights/latest`, delete account, nothing left behind |

## What changed in your code

`lib/providers/app_providers.dart` has the same notifier names and methods, so your screens didn't need changes for most of this. Each notifier now listens to `users/{uid}/...` in Firestore when signed in, and keeps your seed data in mock mode.

| Area | What's different |
|---|---|
| **Sign in** (`sign_in_screen.dart`) | Real FirebaseAuth. Error messages map from Firebase error codes. New **Continue with Google** button. The `wrongpass` demo rule only applies in mock mode now. |
| **Mood** | Saves to `users/{uid}/moods/{YYYY-MM-DD}`, one doc per day, so re-saving edits it. Uses the profile timezone instead of hard-coded `America/New_York`. Your "simulate next save failure" still works. |
| **Journal** | Saving an existing entry runs a Firestore transaction that checks `revision` on the server, so your conflict dialog now catches real edits from another device. "Simulate remote conflict" writes a real server change in live mode. Delete is still soft (`deletedAt`) so Undo works. |
| **Journal editor** | New `JournalValidationException` (in `journal_entry.dart`) for too-long, offline or failed saves. The editor shows its message in a snackbar, and your local draft is kept. |
| **Reminders screen** | ⚠️ **Behaviour change:** the "Suppressed: …" labels now come from `lib/services/reminder_planner.dart`, the same rule the scheduler uses. Difference from your version: a reminder in quiet hours no longer uses up the daily cap. There's also a new "reminders are off in preferences" reason. |
| **Reminders delivery** | Reminders are actually scheduled now (`lib/services/notification_service.dart`) using `flutter_local_notifications`, after the planner drops quiet-hours and over-cap ones. Tapping any reminder opens **Today**, as the proposal says. |
| **Settings** | Profile photo upload to Storage with a progress bar. "Test Crashlytics" really crashes the app (the report shows in the console on next launch). Delete account calls the `deleteUserAccount` function and shows an error if it fails. |
| **Remote Config** | `ai_reflection_enabled` is fetched at launch and updates live when changed in the console. Your Settings toggle still works as a local override. |
| **Analytics** | Your existing `logEvent` names are sent to Firebase Analytics. Only the event name: no mood scores, prompt inputs or journal text. |
| **Trends / prompt** | Unchanged. Still computed on the phone from `moodsProvider`. |

### Data your prompt work can use

The functions keep one document per user at `users/{uid}/insights/latest` (read-only for the app):

| Field | Meaning |
|---|---|
| `status` | `"ok"` or `"insufficient"` (fewer than 5 logged days in the last 14) |
| `loggedDays`, `minEntries` | How many days are logged, and the threshold (5) |
| `average`, `direction`, `confidence` | Only when `status == "ok"`. `direction` is rising / falling / steady; `confidence` is low (5–9 days) or moderate (10+) |
| `summary`, `disclaimer` | Plain sentences; the disclaimer says it's not a diagnosis |
| `entryCount`, `topTags` | Active journal entries and the two most-used tags (tags only, never entry text) |

That's the "entry count … two most frequent tags" input from section 5 of the proposal.

## Please review

1. **Remote Config and Analytics are yours in the proposal**, but they're wired in my branch. Read `RemoteConfigNotifier` and `AnalyticsLogNotifier` in `app_providers.dart` and either take them over (you'll need to explain them live) or tell me and we'll update the ownership in the README.
2. **The Reminders screen behaviour change** above. Say if you disagree.
3. **AI usage log:** I used Claude for this branch. When you write `AI_Usage_Log.md`, I'll add my entries, including that I rebuilt this branch's history on Dec 3 to remove AI co-author lines from the commit messages (same code and dates, messages only).

## Still yours from the proposal

- [ ] **Reflection prompt with a hosted model.** Proposal: "A hosted model is called from the function". Local plan: add a callable function in `functions/index.js`, put the Gemini key in `functions/.env.local` (already git-ignored), send only the coarse summary, keep your 4-second timeout and safety filter.
- [ ] **Prompt evaluation:** 3 raters × 8 scenarios, usefulness 1–5, harmful/diagnostic claim count, abstention, and one failure write-up. This is the evidence for **MEN-U2**.
- [ ] **Crisis sheet** reachable from every screen with the local and national lines (in the proposal, not built yet).
- [ ] **Weekly goal** in Settings (proposal section 3).
- [ ] **Journal filter by mood and tag** (proposal section 3).
- [ ] **Daily cap from Remote Config** (proposal acceptance criteria: Reminders).
- [ ] **"Cheap entry" challenge evidence:** 5 timed mood entries under 15 s, and a screen-reader check that the scale value is announced.
- [ ] Deck and recording (yours in the proposal).

## Known limits (for the limitations slide)

- The app only works with the emulators running and on an Android emulator, not a physical phone.
- `sendDailyCheckin` is a scheduled function, and scheduled functions don't fire in the emulator. For the push demo, send a test message to the `daily-checkin` topic from Firebase console → Messaging.
- Google sign-in needs each developer's debug SHA-1 registered.
