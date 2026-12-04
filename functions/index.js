// ============================================================================
// Mental Zen — Cloud Functions (2nd gen)
// ============================================================================
//   deleteUserAccount    callable   Wipes users/{uid}, avatar and Auth record.
//   updateWeeklyInsight  Firestore  users/{uid}/moods/{date} -> insights/latest
//   countJournalTags     Firestore  users/{uid}/journal/{id} -> insights/latest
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
  // delete the profile first so the insight triggers see the user is gone
  // and don't write insights back while the rest is being deleted
  await userRef.delete();
  await db.recursiveDelete(userRef);
  await getStorage()
    .bucket("mentalzen-48dbc.firebasestorage.app")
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
    // account is being deleted, don't write anything back
    if (!(await db.collection("users").doc(uid).get()).exists) return;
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
      }, { merge: true });
  },
);

// count the tags on all active journal entries and keep the top two
// only looks at tags, never the title or body
exports.countJournalTags = onDocumentWritten(
  "users/{uid}/journal/{entryId}",
  async (event) => {
    const uid = event.params.uid;
    // account is being deleted, don't write anything back
    if (!(await db.collection("users").doc(uid).get()).exists) return;
    const journal = db.collection("users").doc(uid).collection("journal");
    const snap = await journal.where("deletedAt", "==", null).get();

    // tally up the tags
    const counts = {};
    snap.forEach((doc) => {
      const tags = doc.get("tags") || [];
      for (let i = 0; i < tags.length; i++) {
        counts[tags[i]] = (counts[tags[i]] || 0) + 1;
      }
    });

    // biggest first, keep two
    const sorted = Object.keys(counts).sort((a, b) => counts[b] - counts[a]);
    const topTags = sorted.slice(0, 2);

    await db.collection("users").doc(uid).collection("insights").doc("latest")
      .set({ entryCount: snap.size, topTags: topTags }, { merge: true });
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

const FIXED_BASELINE_PROMPT = "What stood out about today?";
const BLOCKED_TERMS = [
  "diagnos",
  "depress",
  "anxiety disorder",
  "bipolar",
  "clinical",
  "disorder",
  "medication",
  "therapy",
  "prescri",
  "illness",
  "symptom",
  "because of",
  "caused your mood",
];

function isSafeReflectionPrompt(candidate) {
  if (typeof candidate !== "string") return false;
  const trimmed = candidate.trim();
  if (!trimmed || trimmed.length > 200) return false;
  const lower = trimmed.toLowerCase();
  return !BLOCKED_TERMS.some((term) => lower.includes(term));
}

/**
 * Generates a short, non-clinical reflection prompt using Gemini.
 * Privacy boundary: receives ONLY coarse mood pattern + coverage bucket.
 * Never receives journal text, tags, exact dates, raw ratings, or PII.
 */
exports.generateReflectionPrompt = onCall(async (request) => {
  if (!request.auth?.uid) {
    throw new HttpsError("unauthenticated", "Sign in to get a reflection prompt.");
  }

  const pattern = String(request.data?.pattern || "balanced").slice(0, 32);
  const coverageBucket = String(request.data?.coverageBucket || "3-4_days").slice(0, 16);
  const apiKey = process.env.GEMINI_API_KEY;

  if (!apiKey) {
    return {
      prompt: FIXED_BASELINE_PROMPT,
      category: "fixed_baseline",
      isGenerated: false,
      fallbackReason: "GEMINI_API_KEY not set in functions/.env.local.",
    };
  }

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 5000);

  try {
    const res = await fetch(
      `https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent?key=${encodeURIComponent(apiKey)}`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        signal: controller.signal,
        body: JSON.stringify({
          generationConfig: {
            maxOutputTokens: 80,
            temperature: 0.5,
          },
          contents: [
            {
              parts: [
                {
                  text: `You are a gentle, non-clinical journaling assistant. Given only a coarse 7-day mood pattern ("${pattern}", coverage "${coverageBucket}"), write ONE open-ended reflection question under 160 characters. Do NOT mention diagnoses, medical terms, causes, or say mood improved. Return only the question.`,
                },
              ],
            },
          ],
        }),
      },
    );

    if (!res.ok) {
      throw new Error(`Gemini HTTP ${res.status}`);
    }
    const json = await res.json();
    const candidate =
      json?.candidates?.[0]?.content?.parts?.[0]?.text?.trim() || "";

    if (!isSafeReflectionPrompt(candidate)) {
      return {
        prompt: FIXED_BASELINE_PROMPT,
        category: "fixed_baseline",
        isGenerated: false,
        fallbackReason: "Blocked unsafe or oversized model output.",
      };
    }

    return {
      prompt: candidate,
      category: pattern,
      isGenerated: true,
    };
  } catch (err) {
    logger.warn("generateReflectionPrompt fallback", { message: err?.message });
    return {
      prompt: FIXED_BASELINE_PROMPT,
      category: "fixed_baseline",
      isGenerated: false,
      fallbackReason: "Model unavailable or timed out. Fell back to fixed prompt.",
    };
  } finally {
    clearTimeout(timer);
  }
});
