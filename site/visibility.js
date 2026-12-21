/* Which games a visitor sees (owner, 2026-12-19: "hide non qualified games for players").
   Players (no flag) see ONLY games whose catalog state is `qualified`. A developer picks more with the hidden address flag
   `?show=<list>` (comma list of `qualified`, `testing`, `notyet`, or `all`; `?show=reset` clears it), remembered in
   localStorage `amc.show`. PLAYER_DEFAULT is the one place to change the player rule. Plain script: window.AMCShow, and
   module.exports for the node test (site/visibility.test.js). Used by index.html and trail.html. */
(function (root) {
  'use strict';
  var PLAYER_DEFAULT = 'qualified';   /* a list such as 'qualified', or 'everything' for every game. The game pages mirror it:
                                          playerShowDefault in overlay/common/lib/web_product/web_catalog.dart (change both) */
  var SHOW_KEY = 'amc.show';
  var SHOW_STATES = ['qualified', 'testing', 'notyet'];
  var CHIPS = { testing: 'Under testing', notyet: 'Not yet qualified' };
  function parseShow(v) {
    var out = [];
    String(v || '').toLowerCase().split(',').forEach(function (t) {
      t = t.trim();
      if (t === 'all') { out = SHOW_STATES.slice(); return; }
      if (SHOW_STATES.indexOf(t) >= 0 && out.indexOf(t) < 0) out.push(t);
    });
    return out;
  }
  /* io: { href, get(key), set(key, v), del(key), drop() }  Reads the address flag once, updates the saved choice,
     asks drop() to take `show` out of the address. Returns the active flag list or []. */
  function init(io) {
    var raw = null, hadParam = false;
    try { var u = new URL(io.href); if (u.searchParams.has('show')) { hadParam = true; raw = u.searchParams.get('show'); } } catch (e) { /* old browser */ }
    var list = [];
    try { list = parseShow(io.get(SHOW_KEY)); } catch (e) { /* storage blocked */ }
    if (hadParam) {
      var token = String(raw || '').toLowerCase().trim();
      var parsed = parseShow(raw);
      if (token === 'reset') list = [];
      else if (parsed.length) list = parsed;
      try { if (!list.length) io.del(SHOW_KEY); else io.set(SHOW_KEY, list.join(',')); } catch (e) { /* lasts for this view only */ }
      try { io.drop(); } catch (e) { /* keep the address */ }
    }
    return list;
  }
  function browserIo() {
    return {
      href: root.location.href,
      get: function (k) { return root.localStorage.getItem(k); },
      set: function (k, v) { root.localStorage.setItem(k, v); },
      del: function (k) { root.localStorage.removeItem(k); },
      drop: function () {
        var u = new URL(root.location.href); u.searchParams.delete('show');
        root.history.replaceState(null, '', u.pathname + (u.search || '') + u.hash);
      }
    };
  }
  function stateKey(g) { return g && g.state === 'qualified' ? 'qualified' : g && g.state === 'testing' ? 'testing' : 'notyet'; }
  function wanted(list) { return list.length ? list : (PLAYER_DEFAULT === 'everything' ? null : parseShow(PLAYER_DEFAULT)); }
  function visible(g, list) { var w = wanted(list); return !w || w.indexOf(stateKey(g)) >= 0; }
  function chip(g, list) { var k = stateKey(g); return list.length && CHIPS[k] ? CHIPS[k] : ''; }
  var api = { parseShow: parseShow, init: init, browserIo: browserIo, stateKey: stateKey, visible: visible, chip: chip,
              PLAYER_DEFAULT: PLAYER_DEFAULT, SHOW_KEY: SHOW_KEY };
  root.AMCShow = api;
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
})(typeof window !== 'undefined' ? window : (typeof globalThis !== 'undefined' ? globalThis : this));
