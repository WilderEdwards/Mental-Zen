const test = require("node:test");
const assert = require("node:assert/strict");
const { windowDates, buildInsight } = require("./insights");

const days = (...ratings) => [...ratings, ...Array(14 - ratings.length).fill(null)];

test("windowDates covers the 14 days ending on the given date", () => {
  const dates = windowDates("2026-12-03");
  assert.equal(dates.length, 14);
  assert.equal(dates[0], "2026-11-20");
  assert.equal(dates[13], "2026-12-03");
});

test("windowDates crosses a year boundary", () => {
  assert.equal(windowDates("2027-01-05")[0], "2026-12-23");
});

test("boundary: 4 logged days is not enough for a trend", () => {
  const out = buildInsight(days(4, 4, 4, 4));
  assert.equal(out.status, "insufficient");
  assert.equal(out.loggedDays, 4);
  assert.equal(out.average, undefined);
  assert.match(out.summary, /1 more day/);
});

test("boundary: 5 logged days produces a low-confidence trend", () => {
  const out = buildInsight(days(3, 3, 3, 3, 3));
  assert.equal(out.status, "ok");
  assert.equal(out.direction, "steady");
  assert.equal(out.confidence, "low");
});

test("boundary: 6 logged days, average matches a hand-computed value", () => {
  // (5 + 5 + 4 + 2 + 2 + 1) / 6 = 3.17 -> 3.2
  const out = buildInsight(days(5, 5, 4, 2, 2, 1));
  assert.equal(out.average, 3.2);
  assert.equal(out.direction, "falling");
});

test("gaps for missing days are skipped, not counted as zero", () => {
  const out = buildInsight([4, null, 4, null, 4, null, 4, null, 4]);
  assert.equal(out.loggedDays, 5);
  assert.equal(out.average, 4);
});

test("invalid ratings are ignored, not averaged", () => {
  const out = buildInsight(days(0, 9, 2.5, "4"));
  assert.equal(out.status, "insufficient");
  assert.equal(out.loggedDays, 0);
});

test("every insight carries the non-diagnostic disclaimer", () => {
  assert.match(buildInsight([]).disclaimer, /not a diagnosis/);
  assert.match(buildInsight(days(4, 4, 4, 4, 4)).disclaimer, /not a diagnosis/);
});
