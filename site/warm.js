/* While the visitor is choosing a game, fetch what every game starts with (the engine, the app code, the fonts, the
   settings) at low priority, so the click only loads the question. The list is start.json of the build that will open
   (games-web/scripts/fast_start.py); the files carry their version in the address, so the game page finds them in the
   browser's cache. Nothing is fetched when the visitor asked to save data or is on a very slow connection. */
(function (root) {
  'use strict';
  function allowed(nav) {
    var c = nav && nav.connection;
    return !(c && (c.saveData || /(^|-)2g$/.test(c.effectiveType || '')));
  }
  /* The same choice the loader makes (flutter.js): Chrome and Edge use the smaller engine. */
  function engineDir(w) {
    var n = w.navigator || {};
    var blink = n.vendor === 'Google Inc.' || String(n.userAgent || '').indexOf('Edg/') >= 0;
    return blink && typeof w.ImageDecoder !== 'undefined' && typeof w.Intl.v8BreakIterator !== 'undefined' && typeof w.Intl.Segmenter !== 'undefined' ? 'chromium/' : '';
  }
  function urls(start, w) {
    if (!start || !Array.isArray(start.files) || typeof start.engine !== 'string') return [];
    var e = start.engine + engineDir(w);
    return [e + 'canvaskit.js', e + 'canvaskit.wasm'].concat(start.files);
  }
  var done = {};
  function warm(build) {
    if (!/^[a-z0-9]+$/.test(String(build || '')) || done[build] || !allowed(root.navigator)) return;
    done[build] = true;
    root.fetch('/_b/' + build + '/start.json').then(function (r) { return r.ok ? r.json() : null; }).then(function (s) {
      urls(s, root).forEach(function (u) {
        root.fetch(u, { priority: 'low' }).then(function (r) { return r.arrayBuffer(); }).catch(function () { /* the game page fetches it */ });
      });
    }).catch(function () { /* the game page fetches everything itself */ });
  }
  /* After the page itself has loaded and is idle. */
  function later(build) {
    var go = function () { (root.requestIdleCallback || function (f) { setTimeout(f, 300); })(function () { warm(build); }); };
    if (root.document.readyState === 'complete') go(); else root.addEventListener('load', go, { once: true });
  }
  var api = { allowed: allowed, engineDir: engineDir, urls: urls, later: later };
  if (typeof module !== 'undefined' && module.exports) module.exports = api; else root.AMCWarm = api;
})(typeof window !== 'undefined' ? window : globalThis);
