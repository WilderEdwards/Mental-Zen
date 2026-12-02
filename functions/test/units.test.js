'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const {
  FIXED_BANK,
  BANDS,
  validateSummary,
  bandFromSummary,
  fixedPrompt,
  isSafePrompt,
  buildInstruction,
  callModel,
} = require('../reflection');
const { zonedNow, isInQuietHours, dueReminders } = require('../reminders');
const { buildInsight, weekKey, addDays } = require('../insight');

const summary = {
  entryCount: 6,
  average: 4,
  direction: 'flat',
  spread: 0,
  topTags: ['sleep', 'study'],
  range: { start: '2026-11-24', end: '2026-11-30' },
};

test('a well formed summary passes', () => {
  const result = validateSummary(summary);
  assert.equal(result.ok, true);
  assert.equal(result.summary.entryCount, 6);
});

test('two entries are refused, because the app must abstain below three', () => {
  const result = validateSummary({ ...summary, entryCount: 2 });
  assert.equal(result.ok, false);
  assert.match(result.reason, /entryCount/);
});

test('a journal body smuggled into the payload is refused', () => {
  const result = validateSummary({ ...summary, body: 'I could not sleep again.' });
  assert.equal(result.ok, false);
  assert.match(result.reason, /Unexpected field: body/);
});

test('a malformed tag is refused', () => {
  const result = validateSummary({ ...summary, topTags: ['sleep', 'x'.repeat(40)] });
  assert.equal(result.ok, false);
});

test('an average outside the scale is refused', () => {
  assert.equal(validateSummary({ ...summary, average: 7 }).ok, false);
  assert.equal(validateSummary({ ...summary, average: 0.2 }).ok, false);
});

test('the band follows spread, direction, then average', () => {
  assert.equal(bandFromSummary({ spread: 4, direction: 'flat', average: 3 }), 'mixed');
  assert.equal(bandFromSummary({ spread: 1, direction: 'down', average: 3 }), 'falling');
  assert.equal(bandFromSummary({ spread: 1, direction: 'up', average: 3 }), 'rising');
  assert.equal(bandFromSummary({ spread: 0, direction: 'flat', average: 4.4 }), 'steady');
  assert.equal(bandFromSummary({ spread: 0, direction: 'flat', average: 2 }), 'low');
  assert.equal(bandFromSummary({ spread: 1, direction: 'flat', average: 3 }), 'balanced');
});

test('the fixed bank holds twelve prompts, two per band', () => {
  assert.equal(BANDS.length, 6);
  const all = BANDS.flatMap((band) => FIXED_BANK[band]);
  assert.equal(all.length, 12);
  for (const prompt of all) {
    assert.equal(isSafePrompt(prompt), true, prompt);
  }
});

test('a seed picks a stable prompt from the band', () => {
  assert.equal(fixedPrompt('steady', 0), FIXED_BANK.steady[0]);
  assert.equal(fixedPrompt('steady', 1), FIXED_BANK.steady[1]);
  assert.equal(fixedPrompt('steady', 2), FIXED_BANK.steady[0]);
  assert.equal(fixedPrompt('unknown-band', 0), FIXED_BANK.balanced[0]);
});

test('the output filter blocks diagnoses, causes, numbers and statements', () => {
  assert.equal(isSafePrompt('What small habit kept the week steady?'), true);
  assert.equal(isSafePrompt('Your falling mood may mean clinical depression.'), false);
  assert.equal(isSafePrompt('What is one thing you needed today?'), true);
  assert.equal(isSafePrompt('You logged 3 good days. What helped?'), false);
  assert.equal(isSafePrompt('What helped this week?'), true);
  assert.equal(isSafePrompt('What helped this week'), false);
  assert.equal(isSafePrompt('   '), false);
  assert.equal(isSafePrompt('x'.repeat(201)), false);
});

test('the instruction carries the summary and no entry text', () => {
  const text = buildInstruction(summary, 'steady');
  assert.match(text, /6 check-ins/);
  assert.match(text, /sleep, study/);
  assert.match(text, /2026-11-24 to 2026-11-30/);
  assert.doesNotMatch(text, /journal entry body/i);
});

test('the model call sends the key in a header, not the URL', async () => {
  let seen = null;
  const fakeFetch = async (url, init) => {
    seen = { url, init };
    return {
      ok: true,
      json: async () => ({
        candidates: [{ content: { parts: [{ text: 'What felt lighter this week?' }] } }],
      }),
    };
  };

  const text = await callModel({
    apiKey: 'test-key',
    model: 'gemini-2.5-flash',
    instruction: 'write a question',
    fetchImpl: fakeFetch,
  });

  assert.equal(text, 'What felt lighter this week?');
  assert.equal(seen.url.includes('test-key'), false);
  assert.equal(seen.init.headers['x-goog-api-key'], 'test-key');
});

test('an HTTP error and an empty answer both throw', async () => {
  const failing = async () => ({ ok: false, status: 429, text: async () => 'quota' });
  await assert.rejects(
    callModel({ apiKey: 'k', model: 'm', instruction: 'i', fetchImpl: failing }),
    /model-http-429/,
  );

  const empty = async () => ({ ok: true, json: async () => ({ candidates: [] }) });
  await assert.rejects(
    callModel({ apiKey: 'k', model: 'm', instruction: 'i', fetchImpl: empty }),
    /model-empty-response/,
  );
});

test('quiet hours wrap across midnight', () => {
  assert.equal(isInQuietHours(23, 22, 7), true);
  assert.equal(isInQuietHours(6, 22, 7), true);
  assert.equal(isInQuietHours(7, 22, 7), false);
  assert.equal(isInQuietHours(19, 22, 7), false);
  assert.equal(isInQuietHours(10, 9, 9), false);
});

test('a reminder is due inside the fifteen minute window only', () => {
  const reminder = { hour: 19, minute: 0, enabled: true, type: 'mood' };
  assert.equal(dueReminders({
    reminders: [reminder],
    profile: { remindersEnabled: true, quietHoursStart: 22, quietHoursEnd: 7, dailyReminderCap: 2 },
    localNow: { dateKey: '2026-11-30', minutes: 19 * 60 + 5 },
  }).length, 1);
  assert.equal(dueReminders({
    reminders: [reminder],
    profile: { remindersEnabled: true, quietHoursStart: 22, quietHoursEnd: 7, dailyReminderCap: 2 },
    localNow: { dateKey: '2026-11-30', minutes: 19 * 60 + 20 },
  }).length, 0);
});

test('quiet hours, the cap and the opt out all suppress a due reminder', () => {
  const reminders = [{ hour: 23, minute: 0, enabled: true, type: 'journal' }];
  const base = { remindersEnabled: true, quietHoursStart: 22, quietHoursEnd: 7, dailyReminderCap: 2 };
  const localNow = { dateKey: '2026-11-30', minutes: 23 * 60 };

  assert.equal(dueReminders({ reminders, profile: base, localNow }).length, 0);
  assert.equal(
    dueReminders({
      reminders: [{ ...reminders[0], hour: 19 }],
      profile: base,
      localNow: { ...localNow, minutes: 19 * 60 },
      sentToday: 2,
    }).length,
    0,
  );
  assert.equal(
    dueReminders({
      reminders: [{ ...reminders[0], hour: 19 }],
      profile: { ...base, remindersEnabled: false },
      localNow: { ...localNow, minutes: 19 * 60 },
    }).length,
    0,
  );
});

test('the local clock follows the user timezone', () => {
  const now = new Date('2026-11-30T23:30:00Z');
  assert.deepEqual(zonedNow(now, 'UTC'), { dateKey: '2026-11-30', minutes: 23 * 60 + 30 });
  assert.equal(zonedNow(now, 'America/New_York').dateKey, '2026-11-30');
  assert.equal(zonedNow(now, 'Asia/Tokyo').dateKey, '2026-12-01');
});

test('a week with a gap still averages what was logged', () => {
  const result = buildInsight({
    moods: [
      { localDate: '2026-11-24', rating: 4 },
      { localDate: '2026-11-25', rating: 3 },
      { localDate: '2026-11-26', rating: 2 },
      { localDate: '2026-11-27', rating: 2 },
    ],
    todayKey: '2026-11-30',
  });

  assert.equal(result.ok, true);
  assert.equal(result.insight.entryCount, 4);
  assert.equal(result.insight.average, 2.8);
  assert.equal(result.insight.direction, 'down');
  assert.equal(result.insight.spread, 2);
  assert.equal(result.insight.bestDay, '2026-11-24');
  assert.equal(result.insight.worstDay, '2026-11-26');
  assert.equal(result.insight.streak, 0);
  assert.equal(result.insight.period, weekKey('2026-11-30'));
});

test('moods outside the window are ignored', () => {
  const result = buildInsight({
    moods: [{ localDate: '2026-11-01', rating: 5 }],
    todayKey: '2026-11-30',
  });
  assert.equal(result.ok, false);
});

test('the streak counts consecutive days ending today', () => {
  const result = buildInsight({
    moods: [
      { localDate: '2026-11-28', rating: 3 },
      { localDate: '2026-11-29', rating: 3 },
      { localDate: '2026-11-30', rating: 3 },
      { localDate: '2026-11-26', rating: 3 },
    ],
    todayKey: '2026-11-30',
  });
  assert.equal(result.insight.streak, 3);
  assert.equal(result.insight.average, 3);
  assert.equal(result.insight.direction, 'flat');
});

test('week labels cross a year boundary correctly', () => {
  assert.equal(weekKey('2026-12-31'), '2026-W53');
  assert.equal(weekKey('2026-01-01'), '2026-W01');
  assert.equal(addDays('2026-03-08', -1), '2026-03-07');
  assert.equal(addDays('2026-12-31', 1), '2027-01-01');
});
