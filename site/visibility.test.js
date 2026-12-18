/* node site/visibility.test.js */
var assert = require('assert'), S = require('./visibility.js');
function io(href, store) {
  var dropped = false;
  return { io: { href: href, get: function (k) { return k in store ? store[k] : null; }, set: function (k, v) { store[k] = v; },
    del: function (k) { delete store[k]; }, drop: function () { dropped = true; } }, dropped: function () { return dropped; } };
}
var games = [{ state: 'qualified' }, { state: 'testing' }, { state: 'not_yet' }, {}];
function seen(list) { return games.filter(function (g) { return S.visible(g, list); }).length; }
assert.strictEqual(S.PLAYER_DEFAULT, 'qualified');
// a player: no flag, nothing saved: qualified only, no chips
var store = {}, c = io('https://x/', store), l = S.init(c.io);
assert.deepStrictEqual(l, []); assert.strictEqual(seen(l), 1); assert.strictEqual(S.chip(games[1], l), ''); assert.ok(!c.dropped());
// flags
assert.deepStrictEqual(S.init(io('https://x/?show=all', {}).io), ['qualified', 'testing', 'notyet']);
store = {}; c = io('https://x/?show=testing', store); l = S.init(c.io);
assert.deepStrictEqual(l, ['testing']); assert.strictEqual(store['amc.show'], 'testing'); assert.ok(c.dropped());
assert.strictEqual(seen(l), 1); assert.strictEqual(S.visible(games[1], l), true); assert.strictEqual(S.chip(games[1], l), 'Under testing');
assert.strictEqual(S.chip(games[0], ['qualified','testing']), '');
// remembered
l = S.init(io('https://x/', store).io); assert.deepStrictEqual(l, ['testing']);
// comma list, unknown tokens ignored
assert.deepStrictEqual(S.init(io('https://x/?show=qualified,notyet,zzz', {}).io), ['qualified', 'notyet']);
// bad flag keeps what was saved; reset clears
store = { 'amc.show': 'testing' };
assert.deepStrictEqual(S.init(io('https://x/?show=zzz', store).io), ['testing']);
l = S.init(io('https://x/?show=reset', store).io); assert.deepStrictEqual(l, []); assert.ok(!('amc.show' in store)); assert.strictEqual(seen(l), 1);
// blocked storage: still works for this view
var bad = { href: 'https://x/?show=all', get: function () { throw new Error('no'); }, set: function () { throw new Error('no'); }, del: function () {}, drop: function () { throw new Error('no'); } };
assert.strictEqual(S.init(bad).length, 3);
console.log('visibility ok');
