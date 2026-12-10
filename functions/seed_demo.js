const { initializeApp } = require("firebase-admin/app");
const { getAuth } = require("firebase-admin/auth");
const { getFirestore } = require("firebase-admin/firestore");

process.env.FIREBASE_AUTH_EMULATOR_HOST = "localhost:9099";
process.env.FIRESTORE_EMULATOR_HOST = "localhost:8080";

initializeApp({ projectId: "mentalzen-48dbc" });

function localDateKey(daysAgo) {
  const d = new Date();
  d.setDate(d.getDate() - daysAgo);
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, "0");
  const day = String(d.getDate()).padStart(2, "0");
  return `${y}-${m}-${day}`;
}

// the app saves dates as local ISO strings, so match that
function isoLocal(d) {
  const local = new Date(d.getTime() - d.getTimezoneOffset() * 60000);
  return local.toISOString().slice(0, -1);
}

async function main() {
  const auth = getAuth();
  const db = getFirestore();
  let list = await auth.listUsers(10);

  if (list.users.length === 0) {
    const created = await auth.createUser({
      email: "adi@student.gsu.edu",
      password: "mentalzen123",
      displayName: "Adi",
    });
    console.log(`Created demo user adi@student.gsu.edu (${created.uid})`);
    list = await auth.listUsers(10);
  }

  for (const user of list.users) {
    const uid = user.uid;
    console.log(`Seeding full demo data for ${user.email} (${uid})...`);

    await db.collection("users").doc(uid).set({
      name: "Adi",
      timezone: "America/New_York",
      aiConsent: true,
      remindersEnabled: true,
      quietHoursStart: 22,
      quietHoursEnd: 7,
      dailyReminderCap: 2,
      weeklyGoal: 5,
      hasCompletedSetup: true,
      avatarUrl: null,
    }, { merge: true });

    // 11 moods across 14 days (intentional gaps on days -3, -7, -10)
    const moodSamples = [
      { daysAgo: 13, rating: 3, note: "Started the week steady." },
      { daysAgo: 12, rating: 4, note: "Good morning routine." },
      { daysAgo: 11, rating: 5, note: "Finished project milestone early." },
      { daysAgo: 9, rating: 4, note: "Coffee with classmates." },
      { daysAgo: 8, rating: 3, note: "A bit tired after lab." },
      { daysAgo: 6, rating: 3, note: "Busy Monday, took a short walk." },
      { daysAgo: 5, rating: 4, note: "Good study session at the library." },
      { daysAgo: 4, rating: 4, note: "Caught up with a friend." },
      { daysAgo: 2, rating: 2, note: "Midterm prep felt heavy." },
      { daysAgo: 1, rating: 4, note: "Slept better and felt calmer." },
      { daysAgo: 0, rating: 5, note: "Ready for the demo!" },
    ];

    for (const m of moodSamples) {
      const dateStr = localDateKey(m.daysAgo);
      const dt = new Date();
      dt.setDate(dt.getDate() - m.daysAgo);
      await db.collection("users").doc(uid).collection("moods").doc(dateStr).set({
        localDate: dateStr,
        rating: m.rating,
        timezone: "America/New_York",
        updatedAt: isoLocal(dt),
        note: m.note,
      });
    }

    const journalSamples = [
      {
        id: "demo-j1",
        title: "Morning reset",
        body: "Took ten minutes before checking my phone and made tea. Felt much steadier heading into class.",
        tags: ["morning", "calm"],
        daysAgo: 1,
      },
      {
        id: "demo-j2",
        title: "After lab",
        body: "Lab ran late, but walking back through the quad helped clear my head.",
        tags: ["campus", "walk"],
        daysAgo: 2,
      },
      {
        id: "demo-j3",
        title: "Midterm prep",
        body: "Broke the study guide into three small chunks and used box breathing when I felt stuck.",
        tags: ["study", "breathing"],
        daysAgo: 4,
      },
      {
        id: "demo-j4",
        title: "Sunday plan",
        body: "Cleaned my desk and set reminders for the week.",
        tags: ["reset"],
        daysAgo: 6,
      },
      {
        id: "demo-j5",
        title: "Rainy afternoon",
        body: "Listened to rain from the library window and finished my reading without rushing.",
        tags: ["calm", "study"],
        daysAgo: 9,
      },
    ];

    for (const j of journalSamples) {
      const dt = new Date();
      dt.setDate(dt.getDate() - j.daysAgo);
      await db.collection("users").doc(uid).collection("journal").doc(j.id).set({
        title: j.title,
        body: j.body,
        tags: j.tags,
        revision: 1,
        updatedAt: isoLocal(dt),
        deletedAt: null,
      });
    }

    const todayKey = localDateKey(0);
    await db.collection("users").doc(uid).collection("reminders").doc("demo-r1").set({
      title: "Mood check-in",
      localDate: todayKey,
      hour: 19,
      minute: 0,
      enabled: true,
      type: "mood",
      repeatDaily: true,
    });
    await db.collection("users").doc(uid).collection("reminders").doc("demo-r2").set({
      title: "Journal reminder",
      localDate: todayKey,
      hour: 20,
      minute: 0,
      enabled: true,
      type: "journal",
      repeatDaily: true,
    });
    await db.collection("users").doc(uid).collection("reminders").doc("demo-r3").set({
      title: "Late wind-down",
      localDate: todayKey,
      hour: 22,
      minute: 30,
      enabled: true,
      type: "journal",
      repeatDaily: true,
    });
  }
  console.log("Done!");
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
