// end to end check of the cloud functions on the local emulators
// signs up a fake user, logs moods and journal entries, waits for the triggers,
// then deletes the account and makes sure nothing is left
// run with: npm run check-functions

const { initializeApp } = require("firebase/app");
const {
  getAuth, connectAuthEmulator, createUserWithEmailAndPassword, signInWithEmailAndPassword,
} = require("firebase/auth");
const {
  getFirestore, connectFirestoreEmulator, doc, setDoc, getDoc,
} = require("firebase/firestore");
const { getFunctions, connectFunctionsEmulator, httpsCallable } = require("firebase/functions");

const app = initializeApp({ projectId: "mentalzen-48dbc", apiKey: "fake-key-for-emulator" });
const auth = getAuth(app);
const db = getFirestore(app);
const functions = getFunctions(app);
connectAuthEmulator(auth, "http://127.0.0.1:9099", { disableWarnings: true });
connectFirestoreEmulator(db, "127.0.0.1", 8080);
connectFunctionsEmulator(functions, "127.0.0.1", 5001);

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let failed = 0;
function check(label, ok) {
  console.log((ok ? "PASS " : "FAIL ") + label);
  if (!ok) failed++;
}

async function main() {
  // make a user
  const cred = await createUserWithEmailAndPassword(auth, "synthetic@example.com", "password123");
  const uid = cred.user.uid;
  const now = new Date().toISOString();
  await setDoc(doc(db, "users", uid), {
    name: "Synthetic", timezone: "America/New_York", aiConsent: true,
    remindersEnabled: true, quietHoursStart: 22, quietHoursEnd: 7,
    dailyReminderCap: 2, hasCompletedSetup: true, avatarUrl: null,
  });

  // five moods in a row, ending today
  for (let i = 4; i >= 0; i--) {
    const d = new Date(Date.now() - i * 86400000).toISOString().slice(0, 10);
    await setDoc(doc(db, "users", uid, "moods", d), {
      localDate: d, rating: 4, timezone: "America/New_York", updatedAt: now,
    });
  }

  // two journal entries with tags
  for (const [id, tags] of [["j1", ["sleep", "study"]], ["j2", ["sleep"]]]) {
    await setDoc(doc(db, "users", uid, "journal", id), {
      title: "t", body: "synthetic", tags, revision: 1, updatedAt: now, deletedAt: null,
    });
  }

  // give the triggers a moment
  let insight = null;
  for (let tries = 0; tries < 20; tries++) {
    await sleep(1000);
    const snap = await getDoc(doc(db, "users", uid, "insights", "latest"));
    insight = snap.data();
    if (insight && insight.status && insight.topTags) break;
  }
  check("updateWeeklyInsight wrote a trend from 5 days", insight && insight.status === "ok" && insight.loggedDays === 5);
  check("insight average is 4", insight && insight.average === 4);
  check("countJournalTags found sleep as the top tag", insight && insight.topTags && insight.topTags[0] === "sleep");
  check("entry count is 2", insight && insight.entryCount === 2);

  // delete the account through the function
  const res = await httpsCallable(functions, "deleteUserAccount")();
  check("deleteUserAccount returned deleted", res.data && res.data.deleted === true);

  // post-deletion check, using the emulator's admin view (skips the rules)
  const base = "http://127.0.0.1:8080/v1/projects/mentalzen-48dbc/databases/(default)/documents/users/" + uid;
  const headers = { Authorization: "Bearer owner" };
  const profile = await fetch(base, { headers });
  check("profile document is gone", profile.status === 404);
  for (const sub of ["moods", "journal", "insights"]) {
    const list = await (await fetch(base + "/" + sub, { headers })).json();
    check(sub + " subcollection is empty", !list.documents || list.documents.length === 0);
  }

  // the auth account should be gone too
  try {
    await signInWithEmailAndPassword(auth, "synthetic@example.com", "password123");
    check("auth account is gone", false);
  } catch (e) {
    check("auth account is gone", true);
  }
}

main()
  .then(() => {
    console.log(failed === 0 ? "all checks passed" : failed + " check(s) failed");
    process.exit(failed === 0 ? 0 : 1);
  })
  .catch((e) => {
    console.error(e);
    process.exit(1);
  });
