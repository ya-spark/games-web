// node site/warm.test.js
const assert = require('assert');
const W = require('./warm.js');
assert.strictEqual(W.allowed({}), true);
assert.strictEqual(W.allowed({ connection: { effectiveType: '4g' } }), true);
assert.strictEqual(W.allowed({ connection: { saveData: true } }), false);
assert.strictEqual(W.allowed({ connection: { effectiveType: 'slow-2g' } }), false);
const chrome = { navigator: { vendor: 'Google Inc.' }, ImageDecoder: function () {}, Intl: { v8BreakIterator: 1, Segmenter: 1 } };
const safari = { navigator: { vendor: 'Apple Computer, Inc.' }, Intl: { Segmenter: 1 } };
assert.strictEqual(W.engineDir(chrome), 'chromium/');
assert.strictEqual(W.engineDir(safari), '');
assert.deepStrictEqual(W.urls({ engine: '/_b/y7/canvaskit-1/', files: ['/a?v=1'] }, chrome),
  ['/_b/y7/canvaskit-1/chromium/canvaskit.js', '/_b/y7/canvaskit-1/chromium/canvaskit.wasm', '/a?v=1']);
assert.deepStrictEqual(W.urls(null, chrome), []);
console.log('warm.test.js: all passed');
