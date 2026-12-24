/* Progress saved on this device (W6). ONE JSON blob in localStorage key 'amc.state', the same schema the Flutter
   side reads and writes (overlay/common/lib/web_product/web_state_model.dart). Keep the two in step:
   {"v":1,"year":3,"topics":{"maths/3/money":"known"|"practising"|"skipped"},"last":{"game":"..","topic":".."},"byGame":{"<game id>":"<topic key>"},
   "lessons":{"<topic key>":{"v":<version read to the end>,"s":true when skipped,"l":<last section>}}}
   Plain script: exposes window.AMCProgress, and module.exports when `module` exists (node tests). No dependencies. */
(function (root) {
  'use strict';
  var KEY = 'amc.state', AUTO_KEY = 'amc.auto', VERSION = 1;

  function empty() { return { v: VERSION, year: null, topics: {}, last: null, byGame: {}, lessons: {} }; }
  function isObj(x) { return x !== null && typeof x === 'object' && !Array.isArray(x); }
  function validYear(y) { return typeof y === 'number' && isFinite(y) && Math.floor(y) === y && y >= 0 && y <= 12; }

  /* Tolerant parse: bad JSON, a wrong version or odd values give an empty state (or drop the odd value), never throw. */
  function parse(raw) {
    var s = empty();
    if (typeof raw !== 'string' || raw === '') return s;
    var j;
    try { j = JSON.parse(raw); } catch (e) { return empty(); }
    if (!isObj(j) || j.v !== VERSION) return empty();
    if (validYear(j.year)) s.year = j.year;
    if (isObj(j.topics)) {
      Object.keys(j.topics).forEach(function (k) {
        var v = j.topics[k];
        if (v === 'known' || v === 'practising' || v === 'skipped') s.topics[k] = v;
      });
    }
    if (isObj(j.byGame)) {
      Object.keys(j.byGame).forEach(function (k) { if (typeof j.byGame[k] === 'string') s.byGame[k] = j.byGame[k]; });
    }
    if (isObj(j.lessons)) {
      Object.keys(j.lessons).forEach(function (k) {
        var m = j.lessons[k];
        if (!isObj(m)) return;
        var seen = (typeof m.v === 'number' && m.v >= 0 && Math.floor(m.v) === m.v) ? m.v : 0;
        var last = (typeof m.l === 'number' && m.l >= 0 && Math.floor(m.l) === m.l) ? m.l : 0;
        s.lessons[k] = { v: seen, s: m.s === true, l: last };
      });
    }
    if (isObj(j.last)) {
      var l = {};
      if (typeof j.last.game === 'string') l.game = j.last.game;
      if (typeof j.last.topic === 'string') l.topic = j.last.topic;
      if (l.game !== undefined || l.topic !== undefined) s.last = l;
    }
    return s;
  }

  /* 'fresh' topics are not stored; year and last are left out when unset. */
  function encode(state) {
    var s = state || empty(), out = { v: VERSION };
    if (validYear(s.year)) out.year = s.year;
    out.topics = {};
    Object.keys(s.topics || {}).forEach(function (k) {
      var v = s.topics[k];
      if (v === 'known' || v === 'practising' || v === 'skipped') out.topics[k] = v;
    });
    if (isObj(s.last) && (typeof s.last.game === 'string' || typeof s.last.topic === 'string')) {
      out.last = {};
      if (typeof s.last.game === 'string') out.last.game = s.last.game;
      if (typeof s.last.topic === 'string') out.last.topic = s.last.topic;
    }
    out.byGame = {};
    Object.keys(s.byGame || {}).forEach(function (k) { if (typeof s.byGame[k] === 'string') out.byGame[k] = s.byGame[k]; });
    var ls = {};
    Object.keys(s.lessons || {}).forEach(function (k) {
      var m = s.lessons[k];
      if (!isObj(m)) return;
      ls[k] = { v: m.v | 0, l: m.l | 0 };
      if (m.s === true) ls[k].s = true;
    });
    if (Object.keys(ls).length) out.lessons = ls;
    return JSON.stringify(out);
  }

  function store() { try { return root.localStorage || null; } catch (e) { return null; } }

  /* W8: the server picks the build of a learning game by the year, and it can only read a cookie (not localStorage), so the
     saved year is mirrored into the cookie amc_year (0 to 12, no personal data) on every load and save. */
  function mirrorYear(state) {
    try {
      if (typeof document === 'undefined' || !state || !validYear(state.year)) return;
      var m = /(?:^|;\s*)amc_year=(\d+)/.exec(document.cookie || '');
      if (!m || +m[1] !== state.year) document.cookie = 'amc_year=' + state.year + '; Path=/; Max-Age=31536000; SameSite=Lax';
    } catch (e) { /* cookies blocked: the server falls back to the first band and the game page corrects it */ }
  }
  function load() {
    try { var st = store(), s = parse(st ? st.getItem(KEY) : null); mirrorYear(s); return s; } catch (e) { return empty(); }
  }
  function save(state) {
    try { var st = store(); if (!st) return false; st.setItem(KEY, encode(state)); mirrorYear(state); return true; } catch (e) { return false; }
  }
  /* Sets the active year (any year, higher or lower); progress of other years is kept. Returns the state. */
  function setYear(state, year) {
    if (validYear(year)) state.year = year;
    return state;
  }
  function statusOf(state, key) {
    var v = state && state.topics ? state.topics[key] : null;
    return v === 'known' || v === 'practising' || v === 'skipped' ? v : 'fresh';
  }
  /* Nothing left to do: known (mastered, the star is lit) or skipped ("I know this"; owner, 21 Dec 2026). */
  function isDone(state, key) { var s = statusOf(state, key); return s === 'known' || s === 'skipped'; }
  function keyOf(t) { return typeof t === 'string' ? t : (t && t.key) || ''; }

  /* gameIds may be one id or a list of ids to try in order (for example the plain id, then slug/id). */
  function defaultTopic(topicsOfYear, state, gameIds) {
    var list = Array.isArray(topicsOfYear) ? topicsOfYear : [];
    var ids = Array.isArray(gameIds) ? gameIds : (gameIds ? [gameIds] : []);
    for (var i = 0; i < ids.length; i++) {
      var mine = state && state.byGame ? state.byGame[ids[i]] : null;
      if (typeof mine !== 'string') continue;
      for (var j = 0; j < list.length; j++) {
        if (keyOf(list[j]) === mine) { if (!isDone(state, mine)) return list[j]; break; }
      }
    }
    for (var k = 0; k < list.length; k++) if (!isDone(state, keyOf(list[k]))) return list[k];
    return null;
  }
  function allKnown(topicsOfYear, state) {
    var list = Array.isArray(topicsOfYear) ? topicsOfYear : [];
    if (!list.length) return false;
    return list.every(function (t) { return isDone(state, keyOf(t)); });
  }
  /* 'Topic 3 of 12', or '' when the key is not in the list. */
  function position(topicsOfYear, key) {
    var list = Array.isArray(topicsOfYear) ? topicsOfYear : [];
    for (var i = 0; i < list.length; i++) if (keyOf(list[i]) === key) return 'Topic ' + (i + 1) + ' of ' + list.length;
    return '';
  }

  /* Difficulty progress, written by the games (game_core AutoProgress, key 'amc.auto'):
     {"v":1,"a":{"<topic key>":{"e":{"c":true,...},"m":{...},"h":{...}}}}; "c" is true once that difficulty is passed.
     Read only here. Anything odd counts as nothing passed, never throws. */
  function parseAuto(raw) {
    if (typeof raw !== 'string' || raw === '') return {};
    try { var j = JSON.parse(raw); return isObj(j) && j.v === 1 && isObj(j.a) ? j.a : {}; } catch (e) { return {}; }
  }
  function loadAuto() {
    try { var st = store(); return parseAuto(st ? st.getItem(AUTO_KEY) : null); } catch (e) { return {}; }
  }
  /* How many of these topics are passed at each difficulty (only real passes, like the medals on the game pages). */
  function difficultyCounts(topicsOfYear, auto) {
    var list = Array.isArray(topicsOfYear) ? topicsOfYear : [], a = isObj(auto) ? auto : {};
    return [['easy', 'Easy', 'e'], ['medium', 'Medium', 'm'], ['hard', 'Hard', 'h']].map(function (d) {
      var done = list.filter(function (t) {
        var k = keyOf(t), p = Object.prototype.hasOwnProperty.call(a, k) ? a[k] : null;
        return isObj(p) && isObj(p[d[2]]) && p[d[2]].c === true;
      }).length;
      return { id: d[0], label: d[1], done: done, total: list.length };
    });
  }

  var api = {
    KEY: KEY, empty: empty, parse: parse, encode: encode, load: load, save: save, setYear: setYear,
    statusOf: statusOf, isDone: isDone, defaultTopic: defaultTopic, allKnown: allKnown, position: position, validYear: validYear,
    parseAuto: parseAuto, loadAuto: loadAuto, difficultyCounts: difficultyCounts
  };
  root.AMCProgress = api;
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
})(typeof window !== 'undefined' ? window : (typeof globalThis !== 'undefined' ? globalThis : this));
