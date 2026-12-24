'use strict';
// Run with: node site/progress.test.js
const assert = require('assert');
const P = require('./progress.js');

const T = [
  { key: 'maths/3/a', subject: 'maths', topic: 'a' },
  { key: 'maths/3/b', subject: 'maths', topic: 'b' },
  { key: 'english/3/c', subject: 'english', topic: 'c' },
];

// parse tolerance
assert.deepStrictEqual(P.parse(null), P.empty());
assert.deepStrictEqual(P.parse(''), P.empty());
assert.deepStrictEqual(P.parse('{nope'), P.empty());
assert.deepStrictEqual(P.parse('[1]'), P.empty());
assert.deepStrictEqual(P.parse('{"v":2,"year":3}'), P.empty());
assert.strictEqual(P.parse('{"v":1,"year":13}').year, null);
assert.strictEqual(P.parse('{"v":1,"year":-1}').year, null);
assert.strictEqual(P.parse('{"v":1,"year":3.5}').year, null);
assert.strictEqual(P.parse('{"v":1,"year":"3"}').year, null);
assert.strictEqual(P.parse('{"v":1,"year":0}').year, 0);
assert.strictEqual(P.parse('{"v":1,"year":12}').year, 12);
let odd = P.parse('{"v":1,"topics":{"a":"known","b":"practising","c":"fresh","d":5},"byGame":{"g":"a","h":3},"last":{"game":7,"topic":"a"}}');
assert.deepStrictEqual(odd.topics, { a: 'known', b: 'practising' });
assert.deepStrictEqual(odd.byGame, { g: 'a' });
assert.deepStrictEqual(odd.last, { topic: 'a' });
assert.deepStrictEqual(P.parse('{"v":1,"topics":[1],"byGame":"x","last":3}'), P.empty());

// lessons are kept (the landing page must not lose what the lesson screen saved)
let withLessons = P.parse('{"v":1,"lessons":{"maths/7/fractions_ratios":{"v":1,"l":3},"maths/7/x":{"s":true},"bad":5}}');
assert.deepStrictEqual(withLessons.lessons, { 'maths/7/fractions_ratios': { v: 1, s: false, l: 3 }, 'maths/7/x': { v: 0, s: true, l: 0 } });
assert.deepStrictEqual(P.parse(P.encode(withLessons)).lessons, withLessons.lessons);
assert.strictEqual(JSON.parse(P.encode(P.empty())).lessons, undefined);

// round trip, fresh not stored
let s = P.empty();
P.setYear(s, 5);
P.setYear(s, 99); // ignored
s.topics['maths/3/a'] = 'known';
s.topics['maths/3/b'] = 'fresh';
s.byGame.memory_match = 'maths/3/a';
s.last = { game: 'memory_match', topic: 'maths/3/a' };
const enc = P.encode(s);
assert.ok(enc.indexOf('fresh') < 0);
const back = P.parse(enc);
assert.strictEqual(back.year, 5);
assert.deepStrictEqual(back.topics, { 'maths/3/a': 'known' });
assert.deepStrictEqual(back.byGame, { memory_match: 'maths/3/a' });
assert.deepStrictEqual(back.last, { game: 'memory_match', topic: 'maths/3/a' });
assert.strictEqual(P.encode(back), enc);
assert.strictEqual(JSON.parse(P.encode(P.empty())).v, 1);
assert.strictEqual('year' in JSON.parse(P.encode(P.empty())), false);

// another year's progress is kept when the year changes
P.setYear(back, 2);
assert.strictEqual(P.statusOf(back, 'maths/3/a'), 'known');
assert.strictEqual(back.year, 2);

// load and save with a fake storage, and with a broken one
const mem = {};
global.localStorage = { getItem: (k) => (k in mem ? mem[k] : null), setItem: (k, v) => { mem[k] = v; } };
assert.deepStrictEqual(P.load(), P.empty());
assert.strictEqual(P.save(back), true);
assert.strictEqual(P.load().year, 2);
mem['amc.state'] = 'garbage';
assert.deepStrictEqual(P.load(), P.empty());
global.localStorage = { getItem() { throw new Error('blocked'); }, setItem() { throw new Error('blocked'); } };
assert.deepStrictEqual(P.load(), P.empty());
assert.strictEqual(P.save(back), false);
delete global.localStorage;

// statusOf
assert.strictEqual(P.statusOf(s, 'maths/3/a'), 'known');
assert.strictEqual(P.statusOf(s, 'zzz'), 'fresh');

// defaultTopic
let st = P.empty();
assert.strictEqual(P.defaultTopic(T, st, 'g').key, 'maths/3/a');
st.topics['maths/3/a'] = 'known';
assert.strictEqual(P.defaultTopic(T, st, 'g').key, 'maths/3/b');
st.byGame.g = 'english/3/c';
assert.strictEqual(P.defaultTopic(T, st, 'g').key, 'english/3/c');
assert.strictEqual(P.defaultTopic(T, st, 'other').key, 'maths/3/b');
st.topics['english/3/c'] = 'known'; // last topic now known: fall back to the first not known
assert.strictEqual(P.defaultTopic(T, st, 'g').key, 'maths/3/b');
st.byGame.g = 'maths/9/zzz'; // not in this year
assert.strictEqual(P.defaultTopic(T, st, 'g').key, 'maths/3/b');
st.byGame['scout/g'] = 'english/3/c';
st.topics['english/3/c'] = 'practising';
assert.strictEqual(P.defaultTopic(T, st, ['g', 'scout/g']).key, 'english/3/c');
st.topics['maths/3/b'] = 'known'; st.topics['english/3/c'] = 'known';
assert.strictEqual(P.defaultTopic(T, st, 'g'), null);
assert.strictEqual(P.defaultTopic([], st, 'g'), null);

// allKnown
assert.strictEqual(P.allKnown(T, st), true);
st.topics['english/3/c'] = 'practising';
assert.strictEqual(P.allKnown(T, st), false);
assert.strictEqual(P.allKnown([], st), false);

// position
assert.strictEqual(P.position(T, 'maths/3/a'), 'Topic 1 of 3');
assert.strictEqual(P.position(T, 'english/3/c'), 'Topic 3 of 3');
assert.strictEqual(P.position(T, 'nope'), '');
assert.strictEqual(P.position([], 'x'), '');

// W8: the saved year is mirrored into the cookie amc_year (the server reads it to pick the build)
(function () {
  var mem = {};
  global.localStorage = { getItem: function (k) { return k in mem ? mem[k] : null; }, setItem: function (k, v) { mem[k] = String(v); } };
  global.document = { cookie: '' };
  var cs = P.empty(); P.setYear(cs, 9);
  assert.strictEqual(P.save(cs), true);
  assert.ok(/amc_year=9; Path=\/; Max-Age=31536000; SameSite=Lax/.test(document.cookie), 'save mirrors the year');
  document.cookie = '';
  assert.strictEqual(P.load().year, 9);
  assert.ok(/amc_year=9/.test(document.cookie), 'load mirrors the year');
  delete global.localStorage; delete global.document;
})();

// topics passed at each difficulty (My stars panel), from what the games save in amc.auto
const auto = P.parseAuto(JSON.stringify({ v: 1, a: {
  'maths/3/a': { e: { r: '1111111100', c: true, n: 10 }, m: { r: '1111111111', c: true, n: 10 }, h: { r: '1', n: 1 } },
  'maths/3/b': { e: { r: '1111111111', c: true, n: 10 }, m: 'odd' },
  'english/3/c': { h: { r: '1111111111', c: true, n: 10 } }, // hard only: easy and medium are not counted
  'maths/4/z': { e: { c: true, n: 10 } }, // another year
} }));
const tally = (list, a) => P.difficultyCounts(list, a).map((d) => [d.label, d.done, d.total]);
assert.deepStrictEqual(tally(T, auto), [['Easy', 2, 3], ['Medium', 1, 3], ['Hard', 1, 3]]);
assert.deepStrictEqual(tally(T, {}), [['Easy', 0, 3], ['Medium', 0, 3], ['Hard', 0, 3]]);
assert.deepStrictEqual(tally(null, null), [['Easy', 0, 0], ['Medium', 0, 0], ['Hard', 0, 0]]);
for (const bad of [null, '', '{nope', '[1]', '{"v":2,"a":{}}', '{"v":1,"a":[1]}']) assert.deepStrictEqual(P.parseAuto(bad), {});

console.log('progress.test.js: all passed');

// Skipped ("I know this", owner 21 Dec 2026): kept on load, not lit, and passed over like a known topic.
(function () {
  var s = P.parse(JSON.stringify({ v: 1, topics: { 'maths/7/a': 'skipped', 'maths/7/b': 'known' } }));
  assert.strictEqual(P.statusOf(s, 'maths/7/a'), 'skipped');
  assert.ok(P.isDone(s, 'maths/7/a') && P.isDone(s, 'maths/7/b') && !P.isDone(s, 'maths/7/c'));
  assert.strictEqual(P.defaultTopic(['maths/7/a', 'maths/7/b', 'maths/7/c'], s), 'maths/7/c');
  assert.ok(P.allKnown(['maths/7/a', 'maths/7/b'], s));
})();
