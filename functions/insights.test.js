const test = require("node:test");
const assert = require("node:assert/strict");
const { weekDates, weekKey, buildInsight } = require("./insights");

test("weekDates returns Monday..Sunday for a mid-week date", () => {
  assert.deepEqual(weekDates("2026-12-03"), [
    "2026-11-30", "2026-12-01", "2026-12-02", "2026-12-03",
    "2026-12-04", "2026-12-05", "2026-12-06",
  ]);
});

test("weekKey is stable across the whole week, including Sunday", () => {
  assert.equal(weekKey("2026-11-30"), "week-2026-11-30");
  assert.equal(weekKey("2026-12-06"), "week-2026-11-30");
  assert.equal(weekKey("2026-12-07"), "week-2026-12-07");
});

test("weekKey crosses a year boundary", () => {
  assert.equal(weekKey("2027-01-01"), "week-2026-12-28");
});

test("fewer than 3 logged days is insufficient (boundary: 2)", () => {
  const out = buildInsight([4, null, 5, null, null, null, null]);
  assert.equal(out.status, "insufficient");
  assert.equal(out.loggedDays, 2);
  assert.equal(out.average, undefined);
});

test("exactly 3 logged days produces a low-confidence trend", () => {
  const out = buildInsight([3, null, 3, null, 3, null, null]);
  assert.equal(out.status, "ok");
  assert.equal(out.direction, "steady");
  assert.equal(out.confidence, "low");
});

test("falling pattern is labelled falling", () => {
  const out = buildInsight([5, 5, 4, 2, 2, 1, null]);
  assert.equal(out.direction, "falling");
  assert.equal(out.confidence, "moderate");
});

test("invalid ratings are ignored, not averaged", () => {
  const out = buildInsight([0, 9, 2.5, "4", null, null, null]);
  assert.equal(out.status, "insufficient");
  assert.equal(out.loggedDays, 0);
});

test("every insight carries the non-diagnostic disclaimer", () => {
  assert.match(buildInsight([]).disclaimer, /not a diagnosis/);
  assert.match(buildInsight([4, 4, 4]).disclaimer, /not a diagnosis/);
});
