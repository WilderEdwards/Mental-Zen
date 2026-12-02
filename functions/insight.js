'use strict';

/**
 * Weekly insight. Computed from the mood documents alone, written by the
 * function, read by the trends screen. No model is involved, so the numbers
 * on the chart and the sentence above it come from one place.
 */

function addDays(dayKey, days) {
  const [year, month, day] = dayKey.split('-').map(Number);
  const date = new Date(Date.UTC(year, month - 1, day));
  date.setUTCDate(date.getUTCDate() + days);
  return date.toISOString().slice(0, 10);
}

/** ISO week label, e.g. 2026-W49, so a period sorts and names itself. */
function weekKey(dayKey) {
  const [year, month, day] = dayKey.split('-').map(Number);
  const date = new Date(Date.UTC(year, month - 1, day));
  const weekday = (date.getUTCDay() + 6) % 7;
  date.setUTCDate(date.getUTCDate() - weekday + 3);
  const isoYear = date.getUTCFullYear();

  const firstThursday = new Date(Date.UTC(isoYear, 0, 4));
  const firstWeekday = (firstThursday.getUTCDay() + 6) % 7;
  firstThursday.setUTCDate(firstThursday.getUTCDate() - firstWeekday + 3);

  const week = 1 + Math.round((date - firstThursday) / (7 * 24 * 60 * 60 * 1000));
  return `${isoYear}-W${String(week).padStart(2, '0')}`;
}

function buildInsight({ moods, todayKey }) {
  const windowKeys = [];
  for (let offset = 6; offset >= 0; offset -= 1) {
    windowKeys.push(addDays(todayKey, -offset));
  }

  const byDate = new Map();
  for (const mood of moods || []) {
    if (windowKeys.includes(mood.localDate) && Number.isInteger(mood.rating)) {
      byDate.set(mood.localDate, mood.rating);
    }
  }

  const days = windowKeys
    .filter((key) => byDate.has(key))
    .map((key) => ({ localDate: key, rating: byDate.get(key) }));

  if (days.length === 0) {
    return { ok: false, reason: 'no-moods' };
  }

  const ratings = days.map((day) => day.rating);
  const total = ratings.reduce((sum, rating) => sum + rating, 0);
  const average = Math.round((total / ratings.length) * 10) / 10;
  const spread = Math.max(...ratings) - Math.min(...ratings);

  const first = ratings[0];
  const last = ratings[ratings.length - 1];
  const delta = last - first;
  const direction = delta > 0.5 ? 'up' : delta < -0.5 ? 'down' : 'flat';

  let bestDay = days[0];
  let worstDay = days[0];
  for (const day of days) {
    if (day.rating > bestDay.rating) bestDay = day;
    if (day.rating < worstDay.rating) worstDay = day;
  }

  let streak = 0;
  for (let offset = 0; offset < 7; offset += 1) {
    if (!byDate.has(addDays(todayKey, -offset))) break;
    streak += 1;
  }

  return {
    ok: true,
    insight: {
      period: weekKey(todayKey),
      entryCount: days.length,
      average,
      direction,
      spread,
      bestDay: bestDay.localDate,
      bestRating: bestDay.rating,
      worstDay: worstDay.localDate,
      worstRating: worstDay.rating,
      streak,
      range: { start: windowKeys[0], end: todayKey },
    },
  };
}

module.exports = { addDays, weekKey, buildInsight };
