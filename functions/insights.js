// ============================================================================
// Trend insight math (pure functions, unit-tested in insights.test.js)
// ============================================================================
// Matches the Trends screen: a fourteen-day window, and no trend at all under
// MIN_ENTRIES logged days. Output is descriptive, never diagnostic.
// ============================================================================

const WINDOW_DAYS = 14;
const MIN_ENTRIES = 5;

/** The WINDOW_DAYS YYYY-MM-DD dates ending on localDate (oldest first). */
function windowDates(localDate) {
  const [y, m, d] = localDate.split("-").map(Number);
  const date = new Date(Date.UTC(y, m - 1, d));
  date.setUTCDate(date.getUTCDate() - (WINDOW_DAYS - 1));
  const out = [];
  for (let i = 0; i < WINDOW_DAYS; i++) {
    out.push(date.toISOString().slice(0, 10));
    date.setUTCDate(date.getUTCDate() + 1);
  }
  return out;
}

function mean(values) {
  return values.reduce((a, b) => a + b, 0) / values.length;
}

/**
 * Builds the insight document from ratings in date order
 * (1..5, missing days as null).
 * @param {Array<number|null>} ratings
 */
function buildInsight(ratings) {
  const logged = ratings.filter((r) => Number.isInteger(r) && r >= 1 && r <= 5);
  const base = {
    loggedDays: logged.length,
    minEntries: MIN_ENTRIES,
    disclaimer:
      "A summary of your own check-ins, not a diagnosis or medical advice.",
  };
  if (logged.length < MIN_ENTRIES) {
    return {
      ...base,
      status: "insufficient",
      average: null,
      direction: null,
      confidence: null,
      summary: `Log ${MIN_ENTRIES - logged.length} more day(s) to see a trend.`,
    };
  }
  const half = Math.floor(logged.length / 2);
  const delta = mean(logged.slice(half)) - mean(logged.slice(0, half));
  const direction =
    delta >= 0.75 ? "rising" : delta <= -0.75 ? "falling" : "steady";
  // Fewer days -> more uncertainty; shown to the user as a plain label.
  const confidence = logged.length >= 10 ? "moderate" : "low";
  return {
    ...base,
    status: "ok",
    average: Math.round(mean(logged) * 10) / 10,
    direction,
    confidence,
    summary: `Across ${logged.length} logged days your check-ins were ${direction}.`,
  };
}

module.exports = { WINDOW_DAYS, MIN_ENTRIES, windowDates, buildInsight };
