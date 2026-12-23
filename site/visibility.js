/* Which games a visitor sees (owner, 2026-12-19: players see finished games only; states renamed 2026-12-23).
   Players (no flag) see ONLY games whose catalog state is `prod`. A developer picks another view with the hidden address
   flag `?show=prod`, `?show=dev`, `?show=backlog` or `?show=all` (one value, no lists); `?show=reset` clears it. The choice
   is remembered in localStorage `amc.show`. PLAYER_DEFAULT is the one place to change the player rule. Plain script:
   window.AMCShow, and module.exports for the node test (site/visibility.test.js). Used by index.html and trail.html. */
(function (root) {
  'use strict';
  var PLAYER_DEFAULT = 'prod';   /* a state, or 'everything' for every game. The game pages mirror it:
                                    playerShowDefault in overlay/common/lib/web_product/web_catalog.dart (change both) */
  var SHOW_KEY = 'amc.show';
  var SHOW_STATES = ['prod', 'dev', 'backlog'];
  var CHIPS = { dev: 'Dev', backlog: 'Backlog' };
  /* Choices saved before the rename (2026-12-23). Other old lists are dropped: back to the player default. */
  var OLD_SAVED = { qualified: 'prod', testing: 'dev', notyet: 'backlog', 'qualified,testing,notyet': 'all' };
  function parseShow(v) {
    var t = String(v || '').toLowerCase().trim();
    return t === 'all' ? SHOW_STATES.slice() : SHOW_STATES.indexOf(t) >= 0 ? [t] : [];
  }
  function savedShow(v) { return Object.prototype.hasOwnProperty.call(OLD_SAVED, v) ? OLD_SAVED[v] : v; }
  /* io: { href, get(key), set(key, v), del(key), drop() }  Reads the address flag once, updates the saved choice,
     asks drop() to take `show` out of the address. Returns the active flag list or []. */
  function init(io) {
    var raw = null, hadParam = false;
    try { var u = new URL(io.href); if (u.searchParams.has('show')) { hadParam = true; raw = u.searchParams.get('show'); } } catch (e) { /* old browser */ }
    var saved = null, list = [];
    try { saved = io.get(SHOW_KEY); list = parseShow(savedShow(saved)); } catch (e) { /* storage blocked */ }
    if (hadParam) {
      var parsed = parseShow(raw);
      if (String(raw || '').toLowerCase().trim() === 'reset') list = [];
      else if (parsed.length) list = parsed;
      try { io.drop(); } catch (e) { /* keep the address */ }
    }
    var token = list.length > 1 ? 'all' : list[0] || null;
    try { if (token !== saved) { if (token) io.set(SHOW_KEY, token); else io.del(SHOW_KEY); } } catch (e) { /* lasts for this view only */ }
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
  function stateKey(g) { return g && (g.state === 'prod' || g.state === 'dev') ? g.state : 'backlog'; }
  function wanted(list) { return list.length ? list : (PLAYER_DEFAULT === 'everything' ? null : parseShow(PLAYER_DEFAULT)); }
  function visible(g, list) { var w = wanted(list); return !w || w.indexOf(stateKey(g)) >= 0; }
  function chip(g, list) { var k = stateKey(g); return list.length && CHIPS[k] ? CHIPS[k] : ''; }
  var api = { parseShow: parseShow, init: init, browserIo: browserIo, stateKey: stateKey, visible: visible, chip: chip,
              PLAYER_DEFAULT: PLAYER_DEFAULT, SHOW_KEY: SHOW_KEY };
  root.AMCShow = api;
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
})(typeof window !== 'undefined' ? window : (typeof globalThis !== 'undefined' ? globalThis : this));
