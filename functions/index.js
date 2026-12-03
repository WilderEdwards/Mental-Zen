// ============================================================================
// Mental Zen — Cloud Functions (2nd gen)
// ============================================================================
//   deleteUserAccount    callable   Wipes users/{uid}, avatar and Auth record.
//   updateWeeklyInsight  Firestore  users/{uid}/moods/{date} -> insights/latest
//   sendDailyCheckin     schedule   Push to the reminder topic, opens Today.
//
// Privacy: no function reads journal text, and pushes carry no mood data.
// ============================================================================

const { initializeApp } = require("firebase-admin/app");
const { getAuth } = require("firebase-admin/auth");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");
const { getStorage } = require("firebase-admin/storage");
const { setGlobalOptions, logger } = require("firebase-functions/v2");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { onDocumentWritten } = require("firebase-functions/v2/firestore");
const { onSchedule } = require("firebase-functions/v2/scheduler");
const { windowDates, buildInsight } = require("./insights");

initializeApp();
setGlobalOptions({ region: "us-central1", maxInstances: 5 });

const db = getFirestore();
const REMINDER_TOPIC = "daily-checkin";

/**
 * Permanently deletes the caller's data. Idempotent: safe to retry if the
 * app closes or the network drops halfway through.
 */
exports.deleteUserAccount = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError("unauthenticated", "Sign in to delete your account.");
  }
  const userRef = db.collection("users").doc(uid);
  const profile = (await userRef.get()).data();
  if (profile?.fcmToken) {
    await getMessaging()
      .unsubscribeFromTopic(profile.fcmToken, REMINDER_TOPIC)
      .catch((e) => logger.warn("unsubscribe failed", { code: e.code }));
  }
  await db.recursiveDelete(userRef);
  await getStorage()
    .bucket()
    .deleteFiles({ prefix: `users/${uid}/` })
    .catch((e) => logger.warn("storage cleanup skipped", { code: e.code }));
  await getAuth()
    .deleteUser(uid)
    .catch((e) => {
      if (e.code !== "auth/user-not-found") throw e;
    });
  logger.info("account deleted", { uid });
  return { deleted: true };
});

/**
 * Recomputes the fourteen-day insight whenever a mood is created, edited or
 * deleted. The Trends screen and the prompt read this one document.
 */
exports.updateWeeklyInsight = onDocumentWritten(
  "users/{uid}/moods/{localDate}",
  async (event) => {
    const { uid, localDate } = event.params;
    if (!/^\d{4}-\d{2}-\d{2}$/.test(localDate)) return;
    const moods = db.collection("users").doc(uid).collection("moods");
    const dates = windowDates(localDate);
    const snaps = await db.getAll(...dates.map((d) => moods.doc(d)));
    const ratings = snaps.map((s) => (s.exists ? s.get("rating") : null));
    await db
      .collection("users")
      .doc(uid)
      .collection("insights")
      .doc("latest")
      .set({
        ...buildInsight(ratings),
        windowStart: dates[0],
        windowEnd: localDate,
        updatedAt: FieldValue.serverTimestamp(),
      });
  },
);

/**
 * Daily reminder push. Devices subscribe to the topic only while the user
 * has reminders on; tapping it opens Today.
 */
exports.sendDailyCheckin = onSchedule(
  { schedule: "0 19 * * *", timeZone: "America/New_York" },
  async () => {
    const id = await getMessaging().send({
      topic: REMINDER_TOPIC,
      notification: {
        title: "Mood check-in",
        body: "How are you feeling this evening?",
      },
      data: { route: "/today" },
      android: { notification: { channelId: "mental_zen_reminders" } },
    });
    logger.info("daily check-in sent", { id });
  },
);
