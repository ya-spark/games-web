/* node site/ads.test.js */
var assert = require('assert'), A = require('./ads.js');
var on = { enabled: true, client: 'ca-pub-1234567890123456', test: false, slots: { list: '1234567890', side: '', results: '1234567890' } };
var syd = 'Australia/Sydney';
assert.strictEqual(A.allowed('list', on, syd), true);
assert.strictEqual(A.allowed('side', on, syd), false, 'no ad unit id: nothing');
assert.strictEqual(A.allowed('other', on, syd), false, 'an unknown place: nothing');
assert.strictEqual(A.allowed('list', Object.assign({}, on, { enabled: false }), syd), false, 'the off switch');
['Europe/London', 'Europe/Paris', 'Atlantic/Canary', 'Asia/Nicosia', ''].forEach(function (z) { assert.strictEqual(A.allowed('list', on, z), false, z); });
/* The child tag is on every ad, always. */
['list', 'side', 'results'].forEach(function (p) { assert.strictEqual(A.attributes(p, on)['data-tag-for-age-treatment'], '1'); });
assert.strictEqual(A.attributes('list', on)['data-adtest'], undefined);
/* What is committed: the owner's three ad units (24 Dec 2026), and no personalised or responsive settings. */
assert.strictEqual(A.CONFIG.client, 'ca-pub-3895998935210348');
assert.deepStrictEqual(A.CONFIG.slots, { list: '4498211146', side: '7807075770', results: '6493994106' });
assert.strictEqual(A.allowed('side', A.CONFIG, syd), true);
assert.strictEqual(A.attributes('side', A.CONFIG)['data-full-width-responsive'], undefined);
if (A.CONFIG.enabled) assert.ok(Object.keys(A.CONFIG.slots).some(function (k) { return /^\d{6,}$/.test(A.CONFIG.slots[k]); }));
assert.strictEqual(A.CONFIG.test, false, 'test ads are never committed');
console.log('ads ok');
