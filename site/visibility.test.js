/* node site/visibility.test.js */
var assert = require('assert'), S = require('./visibility.js');
function io(href, store) {
  var dropped = false;
  return { io: { href: href, get: function (k) { return k in store ? store[k] : null; }, set: function (k, v) { store[k] = v; },
    del: function (k) { delete store[k]; }, drop: function () { dropped = true; } }, dropped: function () { return dropped; } };
}
var games = [{ state: 'prod' }, { state: 'dev' }, { state: 'backlog' }, {}];
function seen(list) { return games.filter(function (g) { return S.visible(g, list); }).length; }
assert.strictEqual(S.PLAYER_DEFAULT, 'prod');
// a player: no flag, nothing saved: prod only, no chips
var store = {}, c = io('https://x/', store), l = S.init(c.io);
assert.deepStrictEqual(l, []); assert.strictEqual(seen(l), 1); assert.strictEqual(S.chip(games[1], l), ''); assert.ok(!c.dropped());
// flags
assert.deepStrictEqual(S.init(io('https://x/?show=prod', {}).io), ['prod']);
assert.deepStrictEqual(S.init(io('https://x/?show=backlog', {}).io), ['backlog']);
store = {}; c = io('https://x/?show=dev', store); l = S.init(c.io);
assert.deepStrictEqual(l, ['dev']); assert.strictEqual(store['amc.show'], 'dev'); assert.ok(c.dropped());
assert.strictEqual(seen(l), 1); assert.strictEqual(S.visible(games[1], l), true);
assert.strictEqual(S.chip(games[1], l), 'Dev'); assert.strictEqual(S.chip(games[2], ['backlog']), 'Backlog'); assert.strictEqual(S.chip(games[0], l), '');
// remembered
l = S.init(io('https://x/', store).io); assert.deepStrictEqual(l, ['dev']);
store = {}; l = S.init(io('https://x/?show=all', store).io);
assert.deepStrictEqual(l, ['prod', 'dev', 'backlog']); assert.strictEqual(store['amc.show'], 'all'); assert.strictEqual(seen(l), 4);
assert.deepStrictEqual(S.init(io('https://x/', store).io), l);
// anything else (lists, old names, unknown) is not an option: what was saved stays; reset clears
['zzz', 'prod,dev', 'qualified', 'testing', 'notyet'].forEach(function (v) {
  store = { 'amc.show': 'dev' };
  assert.deepStrictEqual(S.init(io('https://x/?show=' + v, store).io), ['dev'], v);
});
l = S.init(io('https://x/?show=reset', store).io); assert.deepStrictEqual(l, []); assert.ok(!('amc.show' in store)); assert.strictEqual(seen(l), 1);
// a choice saved under the old names moves to the new ones; an old partial list is dropped
[['qualified', 'prod'], ['testing', 'dev'], ['notyet', 'backlog'], ['qualified,testing,notyet', 'all'], ['qualified,testing', undefined]].forEach(function (p) {
  store = { 'amc.show': p[0] }; S.init(io('https://x/', store).io); assert.strictEqual(store['amc.show'], p[1], p[0]);
});
// blocked storage: still works for this view
var bad = { href: 'https://x/?show=all', get: function () { throw new Error('no'); }, set: function () { throw new Error('no'); }, del: function () {}, drop: function () { throw new Error('no'); } };
assert.strictEqual(S.init(bad).length, 3);
console.log('visibility ok');
