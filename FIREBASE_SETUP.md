# Optional: connecting a live Firebase project

Project id: `mentalzen-48dbc`. **This is not needed to run or demo the app.**
Everything a person writes is stored on the phone by
`lib/data/local_store.dart`, and the app opens on the seeded Today screen once
you sign in. Nothing in this document is required for the deliverable.

It stays in the repository for two reasons: the code underneath is written and
tested, and someone may want the hosted version later. Read it as a route, not a
task list.

The repository side is already wired. What would be left is console work and two
deploys, none of which can be done from a code editor. Nothing below has been
run against the live project; every command was checked against a local
emulator.

## What is already in the repo

- `lib/firebase_options.dart` is a placeholder that throws on purpose. The
  `flutterfire configure` command below replaces it.
- `lib/core/firebase/firebase_bootstrap.dart` initialises core, Auth, Firestore
  with the offline cache, Analytics, Crashlytics, Remote Config and the Android
  reminder channel. Any failure leaves `isFirebaseReady` false.
- `lib/data/firebase_store.dart` is the only file that talks to Auth, Firestore
  and the callables. Every method returns early when nobody is signed in.
- `lib/data/local_store.dart` is what the app actually uses today. It writes the
  same documents to the device, and the providers switch to `FirebaseStore` only
  when `FirebaseBootstrap.isFirebaseReady` turns true.
- `lib/providers/app_providers.dart` subscribes to Firestore when a session
  starts and unsubscribes when it ends. Signing out clears the in-memory lists.
- `firestore.rules`, `storage.rules`, `firestore.indexes.json`, `firebase.json`
  and `.firebaserc` are ready to deploy.
- `functions/` holds four functions: `generateReflectionPrompt`,
  `deleteUserAccount`, `generateWeeklyInsight` and `sendReminder`, plus
  `weeklyInsightSweep` on a Monday schedule.
- `rules-test/` runs the real rules file against the Firestore emulator.

## Before the first command

The FlutterFire CLI is already activated on this machine with
`dart pub global activate flutterfire_cli`. Its launcher shells out to `dart`,
so it only starts in a terminal where Flutter's bin directory is on the path.
From a fresh PowerShell window:

```powershell
$env:Path = "C:\Users\wilde\flutter\bin;$env:LOCALAPPDATA\Pub\Cache\bin;$env:Path"
flutterfire --version
```

Cloud Functions, Secret Manager and the two scheduled jobs need the Blaze
(pay-as-you-go) plan. Blaze is not a trial and has no expiry: it is the plan you
stay on, and it asks for a payment method on file rather than a payment. The
separate three-hundred-dollar, ninety-day Google Cloud credit is a different
thing and is not needed here. This plan gate is the reason the project ships on
local storage instead.

The free monthly allowance would cover this project with a wide margin: two
million function invocations, four hundred thousand GB-seconds and two hundred
thousand CPU-seconds, five gigabytes of egress, and three scheduled jobs against
the two this repo defines. At a few dozen prompt calls a day the bill would be
zero, so the cost is not the objection; the card is.

If the project is ever connected, set a one-dollar budget alert anyway.
`maxInstances` is already capped at five and the prompt quota at thirty a day.

## Without the functions

The app is built to lose them quietly. The prompt falls back to the twelve fixed
ones with the reason printed under it, the Trends summary line stays hidden
rather than inventing numbers, and reminder pushes simply do not arrive. The one
visible difference is the delete button: it calls a function, gets a 404 and
shows an error. On a project with no functions deployed, either skip that button
or demo against the emulator, where the function exists and works.

## Step by step

Run these from the repository root.

**1. Log in.** `firebase login` opens a browser tab. Use the Google account that
owns `mentalzen-48dbc`, then confirm with `firebase projects:list`.

**2. Console first.** In the Firebase console for the project:

- **Authentication** → Sign-in method → Email/Password on. Google sign-in is
  not wired; see the gap list below.
- **Firestore** → create a database in production mode, `us-central1`. The rules
  deploy fails until this exists.
- **Storage** → create the default bucket, for the same reason.
- **Remote Config** → add `ai_reflection_enabled` (boolean, `true`) and
  `daily_reminder_cap` (number, `2`), then press **Publish**. Values stay
  invisible to the app until they are published.

**3. Generate the app config.**

```powershell
flutterfire configure --project=mentalzen-48dbc --platforms=android --yes
```

Leaving the flags off works too, and then it asks which platforms to configure;
pick Android only, because there is no `web/` or `ios/` folder in this repo to
put the config into. It writes the real `lib/firebase_options.dart` and drops
`android/app/google-services.json`. Newer versions also append the
google-services Gradle plugin, so run `git diff android/` afterwards. If the
plugin line appeared, revert it: the bootstrap passes `DefaultFirebaseOptions`
explicitly, `google-services.json` is gitignored, and a committed plugin line
breaks the build for anyone without that file.

**4. Deploy the rules before the first sign-up.**

```powershell
firebase deploy --only firestore:rules,firestore:indexes,storage --project mentalzen-48dbc
```

Order matters. Registration creates `users/{uid}`, and a database in production
mode denies that write until the rules are live. Deploying first avoids a
confusing "permission denied" on the sign-up screen.

**5. Deploy the functions.**

```powershell
npm --prefix functions install
firebase functions:secrets:set GEMINI_API_KEY --project mentalzen-48dbc
firebase deploy --only functions --project mentalzen-48dbc
```

There is no predeploy hook, so the `npm install` is required rather than
optional. The secret command asks for the value at the prompt; paste a key from
AI Studio. Answer yes when it offers to enable the Secret Manager API. The
functions live in `us-central1`, which is what `FirebaseFunctions.instance`
expects by default.

**6. Run it.**

```powershell
flutter run
```

## What working looks like

- Signing up lands on setup, then Today with no history. The mock week
  disappears the moment the session starts, which is the visible sign that
  Firestore is answering.
- One check-in, then the console shows `users/{uid}/moods/2026-…` with a
  `rating` and a server `updatedAt`.
- Settings → **Refresh Remote Config** replaces "Using local defaults" with a
  fetch time.
- Trends shows the one-line week summary once the insight function has written
  `users/{uid}/insights/{week}`. It says nothing before that, rather than
  inventing numbers.
- Three logged days produce a model prompt; two produce a fixed one with the
  "log at least 3 days" reason underneath.

## When it fails

- `PERMISSION_DENIED` on sign-up means step 4 was skipped.
- `Your project must be on the Blaze plan` is the plan gate above.
- `Cannot find module 'firebase-admin'` means the `npm install` did not run.
- `NOT_FOUND` or `internal` from the prompt call usually means the secret is
  missing or the functions are in a different region.
- A blank Trends line with data in Firestore means the scheduled insight has not
  run yet; the callable fires when the tab opens, so give it a moment.

## The AI contract as built

The device sends `entryCount`, `average`, `direction`, `spread`, two tags and the
date range, and nothing else. The function rejects unknown fields, so an entry
body cannot be smuggled through the payload. It then checks consent in the
profile, spends one unit of a thirty-a-day quota, calls Gemini with a four
second abort, and filters the answer for length, digits, statements and clinical
or causal wording. Every failure returns one of twelve fixed prompts rather than
an error, so the card always has something to show. The device checks the answer
again before drawing it.

## Emulator

```powershell
firebase emulators:start --only auth,firestore,functions
flutter run --dart-define=USE_FIREBASE_EMULATOR=true
```

The functions emulator needs the key locally. Put `GEMINI_API_KEY=...` in
`functions/.secret.local`; that file is ignored by Git.

## Tests

```powershell
flutter test
npm --prefix functions test
firebase emulators:exec --only firestore "node --test rules-test/rules.test.js"
```

The rules suite covers the four cases in the proposal: an allowed read, a
cross-user read, a read with no session and a score of six. It also checks the
revision bump, the tag and body caps, the server timestamp rule, the profile
field set, the reminder clock and the two function-owned paths.

## Still open

- Google sign-in. It needs the `google_sign_in` package and a SHA-1 fingerprint
  registered for the Android app. Email and password work now.
- The avatar upload screen. The Storage rule and the `avatarPath` field exist,
  but nothing in Settings uploads an image yet.
- Local notification scheduling on the device. Reminders are delivered by the
  scheduled function, which needs a real device token to prove end to end.
- FCM taps and reminder delivery have not been run on a phone. Treat them as
  written, not verified.
