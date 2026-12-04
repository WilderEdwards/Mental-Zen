# AI Usage Log - Mental Zen

Course / Track: Mobile App Development Final Project (Undergraduate)
Team: Adi Tauqir & Wilder Edwards
Policy: We wrote and verified all the app code ourselves. We only used AI for two things: making synthetic demo data in `functions/seed_demo.js` and finding a Firestore rules `permission-denied` bug during sign in.

---

## Entry 1
#### Synthetic demo data
*Tool: Gemini*

- Date: 2026-12-03
- Purpose: We needed fake mood and journal entries for testing and the live demo (`functions/seed_demo.js`) so we dont use any real user data.
- What AI gave us: 14 days of sample mood ratings with missing-day gaps on days -3, -7, and -10, 5 sample journal entries with tags, and sample reminders including a 22:30 one to show quiet hours suppression.
- How we checked it: We checked that `seed_demo.js` only points at the local Firebase Auth and Firestore emulators (`localhost:9099`, `localhost:8080`), uses the fake demo login `adi@student.gsu.edu`, and has no real PII or production keys.

---

## Entry 2
#### Debugging sign in and account creation permission-denied error
*Tool: Gemini (diagnosis only)*

- Date: 2026-12-03
- Problem: Signing in or making an account on the Vixel 6a emulator failed when writing `users/{uid}` with Firestore `permission-denied`.
- What AI found: `UserProfile.toMap()` sends the `weeklyGoal` field when creating or updating `users/{uid}`, and `firestore.rules` had an `onlyKeys(...)` allowlist in `validProfile()` that didnt include `'weeklyGoal'` yet.
- What we did and verified:
  - We edited `validProfile()` in `firestore.rules` (lines 35-45) to allow `'weeklyGoal'` and check `d.weeklyGoal is int && d.weeklyGoal >= 1 && d.weeklyGoal <= 7`.
  - The running Firestore emulator hot-reloaded the rules, and tapping Sign in on Vixel 6a loaded the profile and went right into `Today`.
  - Ran `rules-test` against the emulators and all 23 tests passed.
