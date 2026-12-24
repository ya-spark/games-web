/* node site/theme.test.js : the games list and the games offer the same themes (ids, names, swatches, order). */
var assert = require('assert'), fs = require('fs'), path = require('path');
var html = fs.readFileSync(path.join(__dirname, 'index.html'), 'utf8');
var dart = fs.readFileSync(path.join(__dirname, '../overlay/common/lib/web_product/web_theme.dart'), 'utf8');
var page = eval(/var THEMES = (\[\[.*\]\]);/.exec(html)[1]);
var game = Array.from(dart.matchAll(/\('(\w+)', '(\w+)', Color\(0xFF(\w{6})\)\)/g), function (m) { return [m[1], m[2], '#' + m[3]]; });
assert.strictEqual(game.length, 5); assert.deepStrictEqual(page, game);
page.forEach(function (t) { if (t[0] !== 'classic' && t[0] !== 'dark') assert.ok(html.indexOf(':root[data-color="' + t[0] + '"]') > 0, t[0] + ' has colours'); });

/* the saved choice is applied before the first paint, by the rule of readWebTheme() */
var src = /window\.AMCApplyTheme = [\s\S]*?\n};/.exec(html)[0];
function applied(store) {
  var at = {}, window = {};
  new Function('window', 'document', 'localStorage', src)(window,
    { documentElement: { setAttribute: function (k, v) { at[k] = v; }, removeAttribute: function (k) { delete at[k]; } } },
    { getItem: function (k) { return k in store ? store[k] : null; } });
  window.AMCApplyTheme(); return at;
}
assert.deepStrictEqual(applied({}), {});
assert.deepStrictEqual(applied({ 'amc.theme': 'light' }), { 'data-theme': 'light' });
assert.deepStrictEqual(applied({ 'amc.theme': 'dark', 'amc.color': 'ocean' }), { 'data-theme': 'dark' });
assert.deepStrictEqual(applied({ 'amc.theme': 'light', 'amc.color': 'ocean' }), { 'data-theme': 'light', 'data-color': 'ocean' });
assert.deepStrictEqual(applied({ 'amc.theme': 'light', 'amc.color': 'classic' }), { 'data-theme': 'light' });
console.log('theme ok');
