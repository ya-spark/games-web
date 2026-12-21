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
assert.deepStrictEqual(R.namesFrom(null), { topics: {}, games: {}, outcomes: {} });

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

// outcomes (owner, 21 Dec 2026): the drill-down and the completions are split by outcome
const on = R.namesFrom({ years: { 7: [
  { key: 'maths/7/a', title: 'A', outcome: 'Integers', outcomeOrder: 4 },
  { key: 'maths/7/b', title: 'B', outcome: 'Whole-number computation', outcomeOrder: 1 },
  { key: 'maths/7/c', title: 'C', outcome: 'Integers', outcomeOrder: 4 },
  { key: 'maths/7/d', title: 'D', outcome: '' }] } });
assert.deepStrictEqual(R.outcomeOf(on, 'maths/7/a'), { name: 'Integers', order: 4 });
assert.strictEqual(R.outcomeOf(on, 'maths/7/d'), null); assert.strictEqual(R.outcomeOf(on, null), null); assert.strictEqual(R.outcomeOf(names, 'maths/7/ratios'), null);
const bo = R.byOutcome([{ key: 'maths/7/d', right: 1, wrong: 0 }, { key: 'maths/7/c', right: 2, wrong: 1 }, { key: 'maths/7/b', right: 0, wrong: 3 },
  { key: 'maths/7/a', right: 1, wrong: 1 }], on);
assert.deepStrictEqual(bo.map(function (b) { return [b.name, b.right, b.wrong, b.activities.map(function (a) { return a.key; })]; }),
  [['Whole-number computation', 0, 3, ['maths/7/b']], ['Integers', 3, 2, ['maths/7/c', 'maths/7/a']], [null, 1, 0, ['maths/7/d']]]);
assert.deepStrictEqual(R.byOutcome([{ key: 'x', right: 1, wrong: 0 }], names).map(function (b) { return b.name; }), [null]); // no catalog outcomes
const gd = R.groupDone([{ t: 5, k: 'maths/7/a' }, { t: 4, k: 'maths/7/b' }, { t: 3, k: 'maths/7/c' }, { t: 2, k: null }, { t: 1, k: 'maths/7/d' }], on);
assert.deepStrictEqual(gd.map(function (g) { return [g.title, g.items.map(function (r) { return r.t; })]; }),
  [['Maths, Year 7 \u00b7 Integers', [5, 3]], ['Maths, Year 7 \u00b7 Whole-number computation', [4]], ['Mixed topics', [2]],
   ['Maths, Year 7 \u00b7 Other topics', [1]]]);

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

// chosen date / week / month (owner, 21 Dec 2026): anchored buckets, period totals, Prev / Next / Today
function day(y, m, d) { return new Date(y, m - 1, d); }
function t(d) { return d.getTime(); }
assert.strictEqual(t(R.parseDate('2026-12-03')), t(day(2026, 12, 3)));
assert.strictEqual(t(R.parseDate('2026-11')), t(day(2026, 11, 1)));
assert.strictEqual(R.parseDate('2026-02-31'), null); assert.strictEqual(R.parseDate(''), null); assert.strictEqual(R.parseDate('x'), null);
assert.strictEqual(R.monthKey(now), '2026-12');
// hour view on a chosen day: midnight to midnight
const hd = R.buckets('hour', now, day(2026, 12, 20));
assert.strictEqual(hd.length, 24); assert.strictEqual(hd[0].label, '12am'); assert.strictEqual(hd[23].label, '11pm');
assert.strictEqual(t(hd[0].start), t(day(2026, 12, 20))); assert.strictEqual(t(hd[23].end), t(day(2026, 12, 21)));
const hsA = R.series(active, 'hour', now, day(2026, 12, 20));
assert.strictEqual(hsA[22].seconds, 600); assert.strictEqual(hsA.reduce(function (a, b) { return a + b.seconds; }, 0), 600);
// day view: the 14 days ending on the chosen date, chosen day marked
const dd = R.series(active, 'day', now, day(2026, 12, 20));
assert.strictEqual(dd.length, 14); assert.strictEqual(dd[13].label, 'Sun 20'); assert.strictEqual(dd[13].seconds, 600); assert.strictEqual(dd[13].sel, true);
assert.strictEqual(dd[0].label, 'Mon 7'); assert.strictEqual(dd[12].sel, false);
// week view: 12 weeks ending with the chosen date's week (Monday start), that week marked
const wd = R.series(active, 'week', now, day(2026, 12, 16)); // a Wednesday
assert.strictEqual(wd.length, 12); assert.strictEqual(wd[11].label, '14 Dec'); assert.strictEqual(wd[11].sel, true); assert.strictEqual(wd[11].seconds, 600);
assert.strictEqual(wd[0].label, '28 Sep');
assert.strictEqual(R.buckets('week', now, day(2026, 12, 20))[11].label, '14 Dec'); // Sunday stays in its week
// month view: 12 months ending with the chosen month
const md = R.series(active, 'month', now, day(2026, 11, 15));
assert.strictEqual(md[11].label, 'Nov'); assert.strictEqual(md[11].seconds, 60); assert.strictEqual(md[0].label, 'Dec'); assert.strictEqual(md[11].sel, true);
// the latest view (no anchor) marks the current day, week and month, not hours
assert.strictEqual(R.series(active, 'week', now)[11].sel, true); assert.strictEqual(R.series(active, 'hour', now)[23].sel, false);
// period label and total
let p = R.period('week', now, day(2026, 12, 16));
assert.strictEqual(p.long, 'Week of 14 Dec 2026'); assert.strictEqual(R.sumRange(active, p.start, p.end), 600);
p = R.period('hour', now, null); assert.strictEqual(p.long, 'Last 24 hours'); assert.strictEqual(R.sumRange(active, p.start, p.end), 1020);
p = R.period('hour', now, day(2026, 12, 21)); assert.strictEqual(p.long, 'Mon 21 Dec 2026'); assert.strictEqual(R.sumRange(active, p.start, p.end), 420);
p = R.period('day', now, null); assert.strictEqual(p.long, 'Mon 21 Dec 2026');
p = R.period('month', now, day(2026, 11, 30)); assert.strictEqual(p.long, 'Nov 2026'); assert.strictEqual(R.sumRange(active, p.start, p.end), 60);
// Prev / Next: hour a day, day 7 days, week a week, month a month; never past today
assert.strictEqual(t(R.step('hour', null, -1, now)), t(day(2026, 12, 20)));
assert.strictEqual(t(R.step('day', day(2026, 12, 20), -1, now)), t(day(2026, 12, 13)));
assert.strictEqual(t(R.step('day', day(2026, 12, 18), 1, now)), t(day(2026, 12, 21))); // would be 25 Dec: kept at today
assert.strictEqual(t(R.step('week', day(2026, 12, 16), 1, now)), t(day(2026, 12, 21)));
assert.strictEqual(t(R.step('week', day(2026, 12, 2), 1, now)), t(day(2026, 12, 9)));
assert.strictEqual(t(R.step('month', day(2026, 3, 31), -1, now)), t(day(2026, 2, 28))); // last day of a short month
assert.strictEqual(t(R.step('month', day(2026, 1, 15), -1, now)), t(day(2025, 12, 15))); // across a year
assert.strictEqual(t(R.step('month', day(2026, 11, 30), 1, now)), t(day(2026, 12, 21)));
assert.strictEqual(R.canNext('hour', null, now), false);
assert.strictEqual(R.canNext('hour', day(2026, 12, 21), now), false);
assert.strictEqual(R.canNext('hour', day(2026, 12, 20), now), true);
assert.strictEqual(R.canNext('week', day(2026, 12, 21), new Date(2026, 11, 27, 12)), false); // same week
assert.strictEqual(R.canNext('week', day(2026, 12, 20), now), true);
assert.strictEqual(R.canNext('month', day(2026, 12, 1), now), false);
assert.strictEqual(R.canNext('month', day(2026, 11, 30), now), true);

// clock changes: the chosen day keeps its real hours in every time zone (TZ=Australia/Sydney, America/New_York)
function dstDays(year) { // days of the year whose midnight-to-midnight is not 24 h here
  const out = [];
  for (let d = day(year, 1, 1); d.getFullYear() === year; d = new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1)) {
    const n = new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1);
    if (n - d !== 86400000) out.push([d, (n - d) / 3600000]);
  }
  return out;
}
dstDays(2026).forEach(function (x) {
  const b = R.buckets('hour', now, x[0]);
  assert.strictEqual(b.length, x[1]); // 23 or 25 bars
  assert.strictEqual(t(b[0].start), t(x[0])); assert.strictEqual(t(b[b.length - 1].end), t(x[0]) + x[1] * 3600000);
  for (let i = 1; i < b.length; i++) assert.strictEqual(t(b[i].start), t(b[i - 1].end));
  const p2 = R.period('hour', now, x[0]); assert.strictEqual(t(p2.end) - t(p2.start), x[1] * 3600000);
  // every hour key of that day lands in exactly one bar
  const act = {}; for (let h = 0; h < 24; h++) act[R.dayKey(x[0]) + 'T' + (h < 10 ? '0' : '') + h] = 1;
  const sum = R.series(act, 'hour', now, x[0]).reduce(function (a, c) { return a + c.seconds; }, 0);
  assert.strictEqual(sum, R.sumRange(act, p2.start, p2.end));
  assert.ok(sum >= 23 && sum <= 24);
  // stepping a day over the change lands on the next midnight
  assert.strictEqual(t(R.step('hour', x[0], 1, new Date(2027, 0, 1))), t(new Date(x[0].getFullYear(), x[0].getMonth(), x[0].getDate() + 1)));
  // the week holding the change still has 7 day bars, each from midnight
  const wk = R.buckets('day', now, R.step('hour', x[0], 1, new Date(2027, 0, 1)));
  wk.forEach(function (w) { assert.strictEqual(w.start.getHours(), 0); });
});
const tz = Intl.DateTimeFormat().resolvedOptions().timeZone;
if (tz === 'Australia/Sydney' || tz === 'America/New_York') assert.strictEqual(dstDays(2026).length, 2, 'two clock changes in ' + tz);

// the report keys
assert.deepStrictEqual(R.KEYS, ['amc.log', 'amc.active', 'amc.activeAct', 'amc.done']);

console.log('report ok');
