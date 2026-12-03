'use strict';

const fs = require('node:fs');
const path = require('node:path');
const { describe, it, before, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require('@firebase/rules-unit-testing');
const {
  doc,
  getDoc,
  setDoc,
  updateDoc,
  deleteDoc,
  serverTimestamp,
} = require('firebase/firestore');

/**
 * Runs the real `firestore.rules` file against the Firestore emulator:
 *
 *   npm --prefix rules-test test
 *   # or
 *   firebase emulators:exec --only firestore "node --test rules-test/rules.test.js"
 *
 * The four cases the proposal promises are here (allowed read, cross-user read,
 * unauthenticated read, a score of six), plus the field checks that would
 * otherwise only fail in review.
 */

let env;

const RULES = fs.readFileSync(path.join(__dirname, '..', 'firestore.rules'), 'utf8');

function alice() {
  return env.authenticatedContext('alice').firestore();
}

function bob() {
  return env.authenticatedContext('bob').firestore();
}

const validProfile = {
  name: 'Wilder',
  timezone: 'America/New_York',
  aiConsent: true,
  remindersEnabled: true,
  quietHoursStart: 22,
  quietHoursEnd: 7,
  dailyReminderCap: 2,
  hasCompletedSetup: true,
};

function mood(overrides = {}) {
  return {
    localDate: '2026-11-30',
    rating: 4,
    timezone: 'America/New_York',
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

function entry(overrides = {}) {
  return {
    title: 'Morning',
    body: 'A short private note.',
    tags: ['sleep'],
    revision: 1,
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'mentalzen-48dbc',
    firestore: {
      host: '127.0.0.1',
      port: 8080,
      rules: RULES,
    },
  });
});

after(async () => {
  await env.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
});

describe('mood documents', () => {
  it('lets the owner write and read a check-in', async () => {
    const db = alice();
    await assertSucceeds(
      setDoc(doc(db, 'users/alice/moods/2026-11-30'), mood()),
    );
    const snapshot = await assertSucceeds(
      getDoc(doc(db, 'users/alice/moods/2026-11-30')),
    );
    assert.equal(snapshot.data().rating, 4);
  });

  it('refuses a read from another signed-in user', async () => {
    await assertSucceeds(
      setDoc(doc(alice(), 'users/alice/moods/2026-11-30'), mood()),
    );
    await assertFails(getDoc(doc(bob(), 'users/alice/moods/2026-11-30')));
  });

  it('refuses a read with no session', async () => {
    await assertSucceeds(
      setDoc(doc(alice(), 'users/alice/moods/2026-11-30'), mood()),
    );
    const anonymous = env.unauthenticatedContext().firestore();
    await assertFails(getDoc(doc(anonymous, 'users/alice/moods/2026-11-30')));
  });

  it('refuses a write from another signed-in user', async () => {
    await assertFails(
      setDoc(doc(bob(), 'users/alice/moods/2026-11-30'), mood()),
    );
  });

  it('refuses a score of six', async () => {
    await assertFails(
      setDoc(doc(alice(), 'users/alice/moods/2026-11-30'), mood({ rating: 6 })),
    );
  });

  it('refuses a score of zero', async () => {
    await assertFails(
      setDoc(doc(alice(), 'users/alice/moods/2026-11-30'), mood({ rating: 0 })),
    );
  });

  it('refuses a client timestamp instead of server time', async () => {
    await assertFails(
      setDoc(
        doc(alice(), 'users/alice/moods/2026-11-30'),
        mood({ updatedAt: new Date('2020-01-01T00:00:00Z') }),
      ),
    );
  });

  it('refuses a document id that is not the local date', async () => {
    await assertFails(
      setDoc(
        doc(alice(), 'users/alice/moods/2026-12-01'),
        mood({ localDate: '2026-11-30' }),
      ),
    );
  });

  it('refuses a hidden field on the document', async () => {
    await assertFails(
      setDoc(
        doc(alice(), 'users/alice/moods/2026-11-30'),
        mood({ entryText: 'not allowed here' }),
      ),
    );
  });
});

describe('journal entries', () => {
  it('accepts a new entry with revision one', async () => {
    await assertSucceeds(
      setDoc(doc(alice(), 'users/alice/journal/e1'), entry()),
    );
  });

  it('refuses a new entry at revision two', async () => {
    await assertFails(
      setDoc(doc(alice(), 'users/alice/journal/e1'), entry({ revision: 2 })),
    );
  });

  it('refuses more than five tags', async () => {
    await assertFails(
      setDoc(
        doc(alice(), 'users/alice/journal/e1'),
        entry({ tags: ['a', 'b', 'c', 'd', 'e', 'f'] }),
      ),
    );
  });

  it('refuses a body over five thousand characters', async () => {
    await assertFails(
      setDoc(
        doc(alice(), 'users/alice/journal/e1'),
        entry({ body: 'x'.repeat(5001) }),
      ),
    );
  });

  it('accepts a normal revision bump', async () => {
    const db = alice();
    await assertSucceeds(setDoc(doc(db, 'users/alice/journal/e1'), entry()));
    await assertSucceeds(
      updateDoc(doc(db, 'users/alice/journal/e1'), {
        title: 'Later',
        revision: 2,
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('refuses a revision jump of more than one', async () => {
    const db = alice();
    await assertSucceeds(setDoc(doc(db, 'users/alice/journal/e1'), entry()));
    await assertFails(
      updateDoc(doc(db, 'users/alice/journal/e1'), {
        revision: 4,
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('accepts a soft delete and an undo', async () => {
    const db = alice();
    await assertSucceeds(setDoc(doc(db, 'users/alice/journal/e1'), entry()));
    await assertSucceeds(
      updateDoc(doc(db, 'users/alice/journal/e1'), {
        deletedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(db, 'users/alice/journal/e1'), {
        deletedAt: null,
        updatedAt: serverTimestamp(),
      }),
    );
  });
});

describe('profile, reminders, saved resources', () => {
  it('accepts the field set the app writes', async () => {
    await assertSucceeds(
      setDoc(doc(alice(), 'users/alice'), validProfile),
    );
  });

  it('refuses an email field on the profile', async () => {
    await assertFails(
      setDoc(doc(alice(), 'users/alice'), {
        ...validProfile,
        email: 'alice@example.com',
      }),
    );
  });

  it('refuses a quiet hours value outside the clock', async () => {
    await assertFails(
      setDoc(doc(alice(), 'users/alice'), {
        ...validProfile,
        quietHoursStart: 24,
      }),
    );
  });

  it('refuses a profile delete from a client', async () => {
    await assertSucceeds(setDoc(doc(alice(), 'users/alice'), validProfile));
    await assertFails(deleteDoc(doc(alice(), 'users/alice')));
  });

  it('accepts a reminder and refuses an impossible hour', async () => {
    const db = alice();
    const reminder = {
      title: 'Mood check-in',
      localDate: '2026-11-30',
      hour: 19,
      minute: 0,
      enabled: true,
      type: 'mood',
      repeatDaily: true,
      updatedAt: serverTimestamp(),
    };
    await assertSucceeds(
      setDoc(doc(db, 'users/alice/reminders/rem-1'), reminder),
    );
    await assertFails(
      setDoc(doc(db, 'users/alice/reminders/rem-2'), {
        ...reminder,
        hour: 24,
      }),
    );
  });

  it('accepts a saved resource and refuses one with the wrong id', async () => {
    const db = alice();
    await assertSucceeds(
      setDoc(doc(db, 'users/alice/savedResources/res-grounding'), {
        resourceId: 'res-grounding',
        savedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db, 'users/alice/savedResources/res-breathing'), {
        resourceId: 'res-grounding',
        savedAt: serverTimestamp(),
      }),
    );
  });
});

describe('function owned documents', () => {
  it('lets the owner read an insight but never write one', async () => {
    await env.withSecurityRulesDisabled(async (context) => {
      await setDoc(doc(context.firestore(), 'users/alice/insights/2026-W49'), {
        period: '2026-W49',
        average: 3.2,
      });
    });

    const db = alice();
    await assertSucceeds(getDoc(doc(db, 'users/alice/insights/2026-W49')));
    await assertFails(
      setDoc(doc(db, 'users/alice/insights/2026-W49'), { average: 5 }),
    );
  });

  it('keeps the meta bookkeeping closed to clients', async () => {
    await assertFails(
      setDoc(doc(alice(), 'users/alice/meta/ai'), { day: '2026-11-30', count: 0 }),
    );
  });

  it('leaves the shared resource library read only', async () => {
    await env.withSecurityRulesDisabled(async (context) => {
      await setDoc(doc(context.firestore(), 'resources/res-grounding'), {
        title: 'Grounding exercise',
      });
    });

    const anonymous = env.unauthenticatedContext().firestore();
    await assertSucceeds(getDoc(doc(anonymous, 'resources/res-grounding')));
    await assertFails(
      setDoc(doc(alice(), 'resources/res-grounding'), { title: 'changed' }),
    );
  });
});
