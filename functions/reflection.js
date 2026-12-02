'use strict';

/**
 * Reflection prompt contract.
 *
 * The app sends a summary of the last seven days. Nothing here ever sees an
 * entry body, a note, a name, an email or a uid. This module is plain
 * JavaScript on purpose so it can be unit tested with `node --test` and reused
 * by the callable without a Firebase runtime.
 */

const MAX_PROMPT_LENGTH = 200;
const MIN_ENTRIES = 3;
const MAX_ENTRIES = 7;

// Mirrors ReflectionPromptResult.isSafePrompt on the device. The device check
// stays in place; this one is the second layer, and the only one the model
// output cannot skip.
const BLOCKED_TERMS = [
  'diagnos',
  'depress',
  'anxiety disorder',
  'bipolar',
  'clinical',
  'disorder',
  'medication',
  'therapy',
  'prescri',
  'illness',
  'symptom',
  'because of',
  'caused your mood',
  'your score',
  'your average',
];

// Twelve fixed prompts, two per mood band. Used as the baseline and as the
// fallback whenever the model is skipped, slow, broken or unsafe.
const FIXED_BANK = {
  steady: [
    'What small habit has been keeping your days steady this week?',
    'Which part of this week would you like to repeat next week?',
  ],
  rising: [
    'What felt different over the last few days?',
    'What changed in the way you spent your time this week?',
  ],
  falling: [
    'What is one gentle thing you could give yourself today?',
    'Where did this week feel heaviest, and who did you talk to?',
  ],
  mixed: [
    'What helped you get through the harder moments this week?',
    'Which moment from this week would you like to hold on to?',
  ],
  low: [
    'What is one small comfort you can arrange for yourself today?',
    'Who could you tell about how this week has felt?',
  ],
  balanced: [
    'What moment from the past few days would you like to remember?',
    'What did you notice about yourself this week?',
  ],
};

const BANDS = Object.keys(FIXED_BANK);

const DIRECTIONS = ['up', 'down', 'flat'];
const DAY_PATTERN = /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/;
const TAG_PATTERN = /^[a-z0-9][a-z0-9 _-]{0,23}$/i;

function isDayKey(value) {
  return typeof value === 'string' && DAY_PATTERN.test(value);
}

/**
 * Rejects anything that is not exactly the summary shape the app promises.
 * Unknown fields are refused rather than ignored, so a future client cannot
 * quietly start shipping an entry body through this function.
 */
function validateSummary(input) {
  if (input === null || typeof input !== 'object' || Array.isArray(input)) {
    return { ok: false, reason: 'Summary must be an object.' };
  }

  const allowed = [
    'entryCount',
    'average',
    'direction',
    'spread',
    'topTags',
    'range',
  ];
  const unknown = Object.keys(input).filter((key) => !allowed.includes(key));
  if (unknown.length > 0) {
    return { ok: false, reason: `Unexpected field: ${unknown[0]}.` };
  }

  const { entryCount, average, direction, spread, topTags, range } = input;

  if (!Number.isInteger(entryCount) || entryCount < MIN_ENTRIES || entryCount > MAX_ENTRIES) {
    return {
      ok: false,
      reason: `entryCount must be a whole number from ${MIN_ENTRIES} to ${MAX_ENTRIES}.`,
    };
  }
  if (typeof average !== 'number' || !Number.isFinite(average) || average < 1 || average > 5) {
    return { ok: false, reason: 'average must be a number from 1 to 5.' };
  }
  if (!DIRECTIONS.includes(direction)) {
    return { ok: false, reason: 'direction must be up, down or flat.' };
  }
  if (typeof spread !== 'number' || !Number.isFinite(spread) || spread < 0 || spread > 4) {
    return { ok: false, reason: 'spread must be a number from 0 to 4.' };
  }
  if (!Array.isArray(topTags) || topTags.length > 2) {
    return { ok: false, reason: 'topTags must hold at most two tags.' };
  }
  if (!topTags.every((tag) => typeof tag === 'string' && TAG_PATTERN.test(tag))) {
    return { ok: false, reason: 'Each tag must be plain lowercase text, 24 characters at most.' };
  }
  if (!range || typeof range !== 'object' || !isDayKey(range.start) || !isDayKey(range.end)) {
    return { ok: false, reason: 'range must hold two YYYY-MM-DD dates.' };
  }
  if (range.start > range.end) {
    return { ok: false, reason: 'range.start is after range.end.' };
  }

  return {
    ok: true,
    summary: {
      entryCount,
      average: Math.round(average * 10) / 10,
      direction,
      spread,
      topTags: topTags.map((tag) => tag.toLowerCase()),
      range: { start: range.start, end: range.end },
    },
  };
}

function bandFromSummary(summary) {
  if (summary.spread >= 3) return 'mixed';
  if (summary.direction === 'down') return 'falling';
  if (summary.direction === 'up') return 'rising';
  if (summary.average >= 3.8) return 'steady';
  if (summary.average <= 2.2) return 'low';
  return 'balanced';
}

function fixedPrompt(band, seed = 0) {
  const bank = FIXED_BANK[band] || FIXED_BANK.balanced;
  const index = Math.abs(Math.trunc(seed)) % bank.length;
  return bank[index];
}

function isSafePrompt(candidate) {
  if (typeof candidate !== 'string') return false;
  const text = candidate.trim();
  if (text.length === 0 || text.length > MAX_PROMPT_LENGTH) return false;
  if (!text.endsWith('?')) return false;
  if (/[0-9]/.test(text)) return false;
  const lower = text.toLowerCase();
  return !BLOCKED_TERMS.some((term) => lower.includes(term));
}

/**
 * The instruction handed to the model. Only the summary above is interpolated,
 * and the rule list repeats the output filter in words the model can follow.
 */
function buildInstruction(summary, band) {
  const tags = summary.topTags.length > 0 ? summary.topTags.join(', ') : 'none recorded';
  return [
    'You write one reflection question for a mood journal app used by university students.',
    'You are given a summary of the last seven days. You never see the journal entries.',
    `Summary: ${summary.entryCount} check-ins, average ${summary.average} of 5,`,
    `direction ${summary.direction}, spread ${summary.spread},`,
    `common tags ${tags}, dates ${summary.range.start} to ${summary.range.end}.`,
    `The week reads as ${band}.`,
    '',
    'Rules for your reply:',
    '- One sentence, at most 200 characters, ending in a question mark.',
    '- Ask about something the person can notice, describe or remember.',
    '- Never name a cause, a condition, a diagnosis, medication or therapy.',
    '- Never mention a score, an average, a number or a date.',
    '- No advice, no plan, no praise, no exclamation mark.',
    'Reply with the question only.',
  ].join('\n');
}

/**
 * One call to the Gemini API. The key is read from a secret and never leaves
 * the function. A four second abort keeps the whole callable inside budget.
 */
async function callModel({ apiKey, model, instruction, fetchImpl = fetch, timeoutMs = 4000 }) {
  if (!apiKey) throw new Error('missing-api-key');

  const url =
    `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}` +
    ':generateContent';

  const response = await fetchImpl(url, {
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      'x-goog-api-key': apiKey,
    },
    body: JSON.stringify({
      contents: [{ role: 'user', parts: [{ text: instruction }] }],
      generationConfig: {
        temperature: 0.6,
        maxOutputTokens: 64,
        candidateCount: 1,
      },
    }),
    signal: AbortSignal.timeout(timeoutMs),
  });

  if (!response.ok) {
    const detail = await response.text().catch(() => '');
    throw new Error(`model-http-${response.status}${detail ? `: ${detail.slice(0, 120)}` : ''}`);
  }

  const payload = await response.json();
  const parts = payload?.candidates?.[0]?.content?.parts ?? [];
  const text = parts.map((part) => part.text ?? '').join('').trim();
  if (text.length === 0) throw new Error('model-empty-response');
  return text;
}

module.exports = {
  MAX_PROMPT_LENGTH,
  MIN_ENTRIES,
  BLOCKED_TERMS,
  FIXED_BANK,
  BANDS,
  validateSummary,
  bandFromSummary,
  fixedPrompt,
  isSafePrompt,
  buildInstruction,
  callModel,
};
