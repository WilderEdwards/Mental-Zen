// ============================================================================
// Weekly insight math (pure functions, unit-tested in insights.test.js)
// ============================================================================
// Trends are only computed from sufficient data: fewer than MIN_DAYS logged
// days in the week returns an "insufficient" insight instead of an average.
// Output is descriptive, never diagnostic.
// ============================================================================

const MIN_DAYS = 3;

/** The seven YYYY-MM-DD dates (Mon..Sun) of the week containing localDate. */
function weekDates(localDate) {
  const [y, m, d] = localDate.split("-").map(Number);
  const date = new Date(Date.UTC(y, m - 1, d));
  const day = (date.getUTCDay() + 6) % 7; // Mon=0..Sun=6
  date.setUTCDate(date.getUTCDate() - day);
  const out = [];
  for (let i = 0; i < 7; i++) {
    out.push(date.toISOString().slice(0, 10));
    date.setUTCDate(date.getUTCDate() + 1);
  }
  return out;
}

/** Insight doc id: the Monday of the week, e.g. "week-2026-11-30". */
function weekKey(localDate) {
  return `week-${weekDates(localDate)[0]}`;
}

function mean(values) {
  return values.reduce((a, b) => a + b, 0) / values.length;
}

/**
 * Builds the insight document from the week's ratings in date order
 * (1..5, missing days as null).
 * @param {Array<number|null>} ratings
 */
function buildInsight(ratings) {
  const logged = ratings.filter((r) => Number.isInteger(r) && r >= 1 && r <= 5);
  const base = {
    loggedDays: logged.length,
    minDays: MIN_DAYS,
    disclaimer:
      "A summary of your own check-ins, not a diagnosis or medical advice.",
  };
  if (logged.length < MIN_DAYS) {
    return {
      ...base,
      status: "insufficient",
      summary: `Log at least ${MIN_DAYS} days this week to see a trend.`,
    };
  }
  const half = Math.floor(logged.length / 2);
  const delta = mean(logged.slice(half)) - mean(logged.slice(0, half));
  const direction =
    delta >= 0.75 ? "rising" : delta <= -0.75 ? "falling" : "steady";
  // Fewer days -> more uncertainty; shown to the user as a plain label.
  const confidence = logged.length >= 5 ? "moderate" : "low";
  return {
    ...base,
    status: "ok",
    average: Math.round(mean(logged) * 10) / 10,
    direction,
    confidence,
    summary: `Across ${logged.length} logged days your check-ins were ${direction}.`,
  };
}

module.exports = { MIN_DAYS, weekDates, weekKey, buildInsight };
