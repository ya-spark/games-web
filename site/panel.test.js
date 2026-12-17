/* node site/panel.test.js */
var assert = require('assert'), P = require('./panel.js');
var store = {};
var get = function (k) { return k in store ? store[k] : null; };
var v = P.view(get, []);
assert.strictEqual(v.stars, 0); assert.strictEqual(v.coins, null); assert.strictEqual(v.earned, 0);
store['amc.state'] = JSON.stringify({ v: 1, topics: { 'maths/3/a': 'known', 'maths/3/b': 'practising' }, lessons: { 'maths/3/a': { v: 1 } } });
store['amc.coins'] = '{"v":1,"balance":25}'; store['amc.proved'] = '1';
v = P.view(get, ['maths/3/a']);
assert.strictEqual(v.stars, 1); assert.strictEqual(v.started, 2); assert.strictEqual(v.coins, 25);
assert.deepStrictEqual(v.achievements.map(function (a) { return a.earned; }), [true, false, false, true, true, true]);
assert.strictEqual(P.parseCoins('7'), 7); assert.strictEqual(P.parseCoins('x'), null); assert.strictEqual(P.parseCoins('{"balance":-1}'), null);
console.log('panel ok');
