'use strict';
// Run with: node site/report.test.js
const assert = require('assert');
const R = require('./report.js');

// tolerant reads
assert.deepStrictEqual(R.parseList('{nope'), []);
assert.deepStrictEqual(R.parseList('{"a":1}'), []);
assert.deepStrictEqual(R.parseList('[1,{"t":2},null]'), [{ t: 2 }]);
assert.deepStrictEqual(R.parseMap('[1]'), {});
const store = { 'amc.log': '[{"t":1}]', 'amc.active': '{"2026-12-21T09":60}' };
const L = R.load(function (k) { return k in store ? store[k] : null; });
assert.strictEqual(L.log.length, 1); assert.strictEqual(L.done.length, 0); assert.deepStrictEqual(L.activeAct, {});

// keys and buckets (local time)
const now = new Date(2026, 11, 21, 9, 30); // Monday 21 Dec 2026, 9:30 am
assert.strictEqual(R.hourKey(now), '2026-12-21T09');
assert.strictEqual(R.parseHour('2026-12-21T09').getTime(), new Date(2026, 11, 21, 9).getTime());
assert.strictEqual(R.parseHour('bad'), null);
assert.strictEqual(R.startOfWeek(new Date(2026, 11, 27, 18)).getTime(), new Date(2026, 11, 21).getTime()); // Sunday -> Monday before
const hours = R.buckets('hour', now);
assert.strictEqual(hours.length, 24); assert.strictEqual(hours[23].label, '9am'); assert.strictEqual(hours[0].label, '10am');
assert.strictEqual(R.buckets('day', now).length, 14); assert.strictEqual(R.buckets('day', now)[13].label, 'Mon 21');
const weeks = R.buckets('week', now);
assert.strictEqual(weeks.length, 12); assert.strictEqual(weeks[11].label, '21 Dec'); assert.strictEqual(weeks[10].label, '14 Dec');
const months = R.buckets('month', now);
assert.strictEqual(months.length, 12); assert.strictEqual(months[11].label, 'Dec'); assert.strictEqual(months[0].label, 'Jan');

// series and totals
const active = {
  '2026-12-21T09': 300, '2026-12-21T08': 120, // today
  '2026-12-20T22': 600,                       // yesterday (Sunday: last week)
  '2026-11-02T10': 60,                        // last month
  '2025-01-01T10': 999,                       // over a year ago: only in all time
  'junk': 50, '2026-12-21T07': -5,
};
const hs = R.series(active, 'hour', now);
assert.strictEqual(hs[23].seconds, 300); assert.strictEqual(hs[22].seconds, 120); assert.strictEqual(hs[12].seconds, 600);
const ds = R.series(active, 'day', now);
assert.strictEqual(ds[13].seconds, 420); assert.strictEqual(ds[12].seconds, 600);
const ws = R.series(active, 'week', now);
assert.strictEqual(ws[11].seconds, 420); assert.strictEqual(ws[10].seconds, 600);
const ms = R.series(active, 'month', now);
assert.strictEqual(ms[11].seconds, 1020); assert.strictEqual(ms[10].seconds, 60);
assert.strictEqual(ms.reduce(function (a, b) { return a + b.seconds; }, 0), 1080); // 2025-01 is outside the 12 months
assert.deepStrictEqual(R.totals(active, now), { today: 420, week: 420, all: 2079 });
assert.deepStrictEqual(R.activityTime({ '2026-12-20': { a: 10, b: 5 }, '2026-12-21': { a: 20 }, x: 3 }), { a: 30, b: 5 });

// names
const names = R.namesFrom({ years: { 7: [{ key: 'maths/7/ratios', title: 'Ratios and rates' }] }, games: [{ gameId: 'door_runner', title: 'Door runner' }] });
assert.strictEqual(R.topicName(names, 'maths/7/ratios'), 'Ratios and rates');
assert.strictEqual(R.topicName(names, 'maths/7/area_of_shapes'), 'Area of shapes');
assert.strictEqual(R.topicName(names, null), 'Mixed topics');
assert.strictEqual(R.gameName(names, 'door_runner'), 'Door runner');
assert.strictEqual(R.gameName(names, 'quick_quiz'), 'Learn');
assert.strictEqual(R.gameName(names, 'judge_bot'), 'Judge bot');
assert.strictEqual(R.groupName('maths', 7), 'Maths, Year 7'); assert.strictEqual(R.groupName('english', 0), 'English, Foundation');
assert.deepStrictEqual(R.namesFrom(null), { topics: {}, games: {} });

// drill-down: subject and year, then activity, newest first, with right and wrong counts
const log = [
  { t: 1, k: 'maths/7/a', r: 1, i: 'q1' },
  { t: 2, k: 'maths/7/b', r: 0, i: 'q2' },
  { t: 3, k: 'maths/7/a', r: 0, i: 'q3' },
  { t: 4, k: 'english/7/c', r: 1, i: 'q4' },
  { k: 'maths/7/a', r: 1 }, // no time: skipped
];
const g = R.groupAnswers(log);
assert.deepStrictEqual(g.map(function (x) { return [x.key, x.right, x.wrong]; }), [['english/7', 1, 0], ['maths/7', 1, 2]]);
assert.deepStrictEqual(g[1].activities.map(function (a) { return [a.key, a.right, a.wrong]; }), [['maths/7/a', 1, 1], ['maths/7/b', 0, 1]]);
assert.deepStrictEqual(g[1].activities[0].answers.map(function (a) { return a.i; }), ['q3', 'q1']);

// completions
assert.strictEqual(R.doneText({ e: 'difficulty', d: 2, k: 'maths/7/ratios' }, names), 'Passed medium in Ratios and rates');
assert.strictEqual(R.doneText({ e: 'known', k: 'maths/7/ratios' }, names), 'Ratios and rates completed (all difficulties passed)');
assert.strictEqual(R.doneText({ e: 'check', ok: 0, k: 'maths/7/ratios' }, names), '"I know this" check on Ratios and rates: not yet');
assert.strictEqual(R.doneText({ e: 'round', d: 1, k: null }, names), 'Round finished: Mixed topics (easy)');
assert.strictEqual(R.doneScore({ n: 8, of: 10, s: 120, st: 2 }), '8 of 10 right, score 120, 2 stars');
assert.strictEqual(R.doneScore({ n: 1, of: 1, st: 0 }), '1 of 1 right');
assert.deepStrictEqual(R.doneList([{ t: 1 }, { t: 3 }, { x: 1 }, { t: 2 }]).map(function (r) { return r.t; }), [3, 2, 1]);

// formats
assert.strictEqual(R.fmtDuration(0), '0 min'); assert.strictEqual(R.fmtDuration(42), '42 s');
assert.strictEqual(R.fmtDuration(600), '10 min'); assert.strictEqual(R.fmtDuration(3725), '1 h 2 min'); assert.strictEqual(R.fmtDuration(7200), '2 h');
assert.strictEqual(R.fmtAnswerTime(4230), '4.2 s'); assert.strictEqual(R.fmtAnswerTime(65000), '1 min 5 s'); assert.strictEqual(R.fmtAnswerTime(null), '');
assert.strictEqual(R.fmtDateTime(new Date(2026, 11, 21, 9, 5).getTime()), 'Mon 21 Dec 2026, 9:05 am');
assert.strictEqual(R.fmtDateTime(new Date(2026, 11, 21, 0, 0).getTime()), 'Mon 21 Dec 2026, 12:00 am');
assert.strictEqual(R.fmtDateTime(new Date(2026, 11, 21, 13, 40).getTime()), 'Mon 21 Dec 2026, 1:40 pm');

// clear removes the report keys only
const removed = [];
R.clear(function (k) { removed.push(k); });
assert.deepStrictEqual(removed, ['amc.log', 'amc.active', 'amc.activeAct', 'amc.done']);

console.log('report ok');
