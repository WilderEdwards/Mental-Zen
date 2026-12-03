// ============================================================================
// Firestore security rules tests (MEN-U1 evidence)
// ============================================================================
// Runs against the local emulator with synthetic users "alice" and "bob":
//   cd rules-test && npm install && npm test
// Covers: owner access, cross-account denial, signed-out denial, field
// validation boundaries, and server-only collections.
// ============================================================================

const { readFileSync } = require("node:fs");
const path = require("node:path");
const { before, after, beforeEach, describe, test } = require("node:test");
const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require("@firebase/rules-unit-testing");
const { doc, getDoc, setDoc, updateDoc, deleteDoc } = require("firebase/firestore");

let env;
const NOW = "2026-12-03T19:00:00.000Z";

const profile = {
  name: "Alice",
  timezone: "America/New_York",
  aiConsent: true,
  remindersEnabled: true,
  quietHoursStart: 22,
  quietHoursEnd: 7,
  dailyReminderCap: 2,
  hasCompletedSetup: true,
  avatarUrl: null,
};
const mood = (localDate, rating) => ({
  localDate,
  rating,
  timezone: "America/New_York",
  updatedAt: NOW,
});
const entry = (revision = 1) => ({
  title: "Synthetic entry",
  body: "Walked outside after class.",
  tags: ["walk"],
  revision,
  updatedAt: NOW,
  deletedAt: null,
});

const alice = () => env.authenticatedContext("alice").firestore();
const bob = () => env.authenticatedContext("bob").firestore();
const anon = () => env.unauthenticatedContext().firestore();

before(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-mental-zen",
    firestore: {
      rules: readFileSync(path.join(__dirname, "..", "firestore.rules"), "utf8"),
    },
  });
});

after(async () => env.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  // Seed Alice's private data with rules disabled.
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "users/alice"), profile);
    await setDoc(doc(db, "users/alice/moods/2026-12-02"), mood("2026-12-02", 4));
    await setDoc(doc(db, "users/alice/journal/j1"), entry());
  });
});

describe("privacy: only the owner can read their data", () => {
  test("owner can read profile, moods and journal", async () => {
    await assertSucceeds(getDoc(doc(alice(), "users/alice")));
    await assertSucceeds(getDoc(doc(alice(), "users/alice/moods/2026-12-02")));
    await assertSucceeds(getDoc(doc(alice(), "users/alice/journal/j1")));
  });

  test("another signed-in account cannot read or write them", async () => {
    await assertFails(getDoc(doc(bob(), "users/alice")));
    await assertFails(getDoc(doc(bob(), "users/alice/moods/2026-12-02")));
    await assertFails(getDoc(doc(bob(), "users/alice/journal/j1")));
    await assertFails(setDoc(doc(bob(), "users/alice/journal/j2"), entry()));
    await assertFails(deleteDoc(doc(bob(), "users/alice/journal/j1")));
  });

  test("signed-out users are denied", async () => {
    await assertFails(getDoc(doc(anon(), "users/alice/journal/j1")));
    await assertFails(setDoc(doc(anon(), "users/alice/moods/2026-12-03"), mood("2026-12-03", 3)));
  });

  test("unknown collections are denied by default", async () => {
    await assertFails(setDoc(doc(alice(), "debug/anything"), { x: 1 }));
  });
});

describe("mood validation", () => {
  test("ratings 1 and 5 are accepted (boundaries)", async () => {
    await assertSucceeds(setDoc(doc(alice(), "users/alice/moods/2026-12-03"), mood("2026-12-03", 1)));
    await assertSucceeds(setDoc(doc(alice(), "users/alice/moods/2026-12-03"), mood("2026-12-03", 5)));
  });

  test("ratings 0, 6 and 3.5 are rejected", async () => {
    for (const rating of [0, 6, 3.5]) {
      await assertFails(setDoc(doc(alice(), "users/alice/moods/2026-12-03"), mood("2026-12-03", rating)));
    }
  });

  test("doc id must equal localDate (one entry per day)", async () => {
    await assertFails(setDoc(doc(alice(), "users/alice/moods/2026-12-03"), mood("2026-12-04", 3)));
  });

  test("unexpected fields are rejected", async () => {
    await assertFails(
      setDoc(doc(alice(), "users/alice/moods/2026-12-03"), { ...mood("2026-12-03", 3), diagnosis: "x" }),
    );
  });
});

describe("journal validation and conflicts", () => {
  test("body of 5000 chars is accepted, 5001 rejected", async () => {
    await assertSucceeds(setDoc(doc(alice(), "users/alice/journal/j2"), { ...entry(), body: "a".repeat(5000) }));
    await assertFails(setDoc(doc(alice(), "users/alice/journal/j3"), { ...entry(), body: "a".repeat(5001) }));
  });

  test("more than 5 tags is rejected", async () => {
    await assertFails(
      setDoc(doc(alice(), "users/alice/journal/j2"), { ...entry(), tags: ["1", "2", "3", "4", "5", "6"] }),
    );
  });

  test("new entries must start at revision 1", async () => {
    await assertFails(setDoc(doc(alice(), "users/alice/journal/j2"), entry(7)));
  });

  test("revision cannot move backwards", async () => {
    await assertSucceeds(updateDoc(doc(alice(), "users/alice/journal/j1"), { revision: 2 }));
    await assertFails(updateDoc(doc(alice(), "users/alice/journal/j1"), { revision: 1 }));
  });

  test("soft delete and undo are allowed for the owner", async () => {
    await assertSucceeds(updateDoc(doc(alice(), "users/alice/journal/j1"), { deletedAt: NOW }));
    await assertSucceeds(updateDoc(doc(alice(), "users/alice/journal/j1"), { deletedAt: null }));
  });
});

describe("profile and server-only data", () => {
  test("daily reminder cap above 10 is rejected", async () => {
    await assertFails(updateDoc(doc(alice(), "users/alice"), { dailyReminderCap: 11 }));
    await assertSucceeds(updateDoc(doc(alice(), "users/alice"), { dailyReminderCap: 10 }));
  });

  test("clients cannot delete their profile directly (Cloud Function only)", async () => {
    await assertFails(deleteDoc(doc(alice(), "users/alice")));
  });

  test("insights are readable by the owner but never client-writable", async () => {
    await assertFails(setDoc(doc(alice(), "users/alice/insights/week-2026-11-30"), { status: "ok" }));
    await assertSucceeds(getDoc(doc(alice(), "users/alice/insights/week-2026-11-30")));
    await assertFails(getDoc(doc(bob(), "users/alice/insights/week-2026-11-30")));
  });

  test("resources are read-only for signed-in users", async () => {
    await assertSucceeds(getDoc(doc(alice(), "resources/res-grounding")));
    await assertFails(setDoc(doc(alice(), "resources/res-grounding"), { title: "x" }));
    await assertFails(getDoc(doc(anon(), "resources/res-grounding")));
  });
});
