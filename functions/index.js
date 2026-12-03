// ============================================================================
// Mental Zen — Cloud Functions (2nd gen)
// ============================================================================
//   deleteUserAccount    callable   Wipes users/{uid}, avatar and Auth record.
//   updateWeeklyInsight  Firestore  users/{uid}/moods/{date} -> insights/{week}
//   syncReminderTopic    Firestore  users/{uid} -> FCM topic subscription
//   sendDailyCheckin     schedule   Data-only push to the reminder topic.
//   purgeDeletedJournal  schedule   Hard-deletes soft-deleted journal entries.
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
const { weekDates, weekKey, buildInsight } = require("./insights");

initializeApp();
setGlobalOptions({ region: "us-central1", maxInstances: 5 });

const db = getFirestore();
const REMINDER_TOPIC = "daily-checkin";
const PURGE_AFTER_MS = 24 * 60 * 60 * 1000;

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

/** Recomputes the week's insight whenever a mood is created/edited/deleted. */
exports.updateWeeklyInsight = onDocumentWritten(
  "users/{uid}/moods/{localDate}",
  async (event) => {
    const { uid, localDate } = event.params;
    if (!/^\d{4}-\d{2}-\d{2}$/.test(localDate)) return;
    const moods = db.collection("users").doc(uid).collection("moods");
    const dates = weekDates(localDate);
    const snaps = await db.getAll(...dates.map((d) => moods.doc(d)));
    const ratings = snaps.map((s) => (s.exists ? s.get("rating") : null));
    await db
      .collection("users")
      .doc(uid)
      .collection("insights")
      .doc(weekKey(localDate))
      .set({
        ...buildInsight(ratings),
        weekStart: dates[0],
        updatedAt: FieldValue.serverTimestamp(),
      });
  },
);

/**
 * Keeps the device subscribed to the reminder topic only while the user has
 * reminders on. Handles token refresh, opt-out and profile deletion.
 */
exports.syncReminderTopic = onDocumentWritten("users/{uid}", async (event) => {
  const before = event.data?.before?.data() ?? {};
  const after = event.data?.after?.data() ?? {};
  const wasOn = Boolean(before.fcmToken && before.remindersEnabled);
  const isOn = Boolean(after.fcmToken && after.remindersEnabled);
  const sameToken = before.fcmToken === after.fcmToken;
  if (wasOn === isOn && sameToken) return;

  const messaging = getMessaging();
  if (wasOn && (!isOn || !sameToken)) {
    await messaging
      .unsubscribeFromTopic(before.fcmToken, REMINDER_TOPIC)
      .catch((e) => logger.warn("unsubscribe failed", { code: e.code }));
  }
  if (isOn) {
    await messaging.subscribeToTopic(after.fcmToken, REMINDER_TOPIC);
  }
});

/**
 * Data-only message: the app decides whether to show it, applying the
 * user's quiet hours and daily cap on-device, so no per-user schedule or
 * mood data ever leaves the phone.
 */
exports.sendDailyCheckin = onSchedule(
  { schedule: "0 19 * * *", timeZone: "America/New_York" },
  async () => {
    const id = await getMessaging().send({
      topic: REMINDER_TOPIC,
      data: {
        type: "checkin",
        title: "Mood check-in",
        body: "How are you feeling this evening?",
        route: "/mood-check-in",
      },
      android: { priority: "high" },
    });
    logger.info("daily check-in sent", { id });
  },
);

/** Hard-deletes journal entries soft-deleted more than 24 hours ago. */
exports.purgeDeletedJournal = onSchedule(
  { schedule: "0 3 * * *", timeZone: "America/New_York" },
  async () => {
    const cutoff = new Date(Date.now() - PURGE_AFTER_MS).toISOString();
    // deletedAt is an ISO string; a range filter skips null (active) entries.
    const stale = await db
      .collectionGroup("journal")
      .where("deletedAt", "<", cutoff)
      .limit(400)
      .get();
    const batch = db.batch();
    stale.docs.forEach((doc) => batch.delete(doc.ref));
    await batch.commit();
    logger.info("purged deleted journal entries", { count: stale.size });
  },
);
