/* The student report (owner, 21 Dec 2026): active time, completions and every answer, read from what the games saved
   ON THIS DEVICE (localStorage). Nothing is sent anywhere. The games write the keys (games-web overlay
   common/lib/web_product/web_report.dart, keep the shapes in step):
     amc.log       [{t, g, k, d, i, q, a, c, r, ms, h, o, p}]   one answer each (t = ms since 1970, k = "maths/7/topic")
     amc.active    {"YYYY-MM-DDTHH": seconds}                   active play per local hour
     amc.activeAct {"YYYY-MM-DD": {"<topic key>": seconds}}     active play per day and activity
     amc.done      [{t, e, g, k, d, n, of, s, st, ok}]          completions (difficulty, known, round, check)
   Answers and rounds of a Revise or Timed test round carry f: 'revise' | 'timed' (absent = Practice); they are shown
   in their own sections and left out of the Practice numbers.
   Plain script: window.AMCReport, and module.exports for the node test (node site/report.test.js). The page code is
   in report.html; everything here is pure (no DOM). */
(function (root) {
  'use strict';
  var KEYS = ['amc.log', 'amc.active', 'amc.activeAct', 'amc.done'];
  var DIFF = { 1: 'easy', 2: 'medium', 3: 'hard' };
  var MON = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  var DAY = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  var GAMES = { quick_quiz: 'Learn' }; // ids the catalog does not list

  function isObj(x) { return x !== null && typeof x === 'object' && !Array.isArray(x); }
  function parseList(raw) {
    try { var j = JSON.parse(raw || '[]'); return Array.isArray(j) ? j.filter(isObj) : []; } catch (e) { return []; }
  }
  function parseMap(raw) {
    try { var j = JSON.parse(raw || '{}'); return isObj(j) ? j : {}; } catch (e) { return {}; }
  }
  /* get(key) returns the stored string or null. */
  function load(get) {
    return { log: parseList(get('amc.log')), active: parseMap(get('amc.active')),
             activeAct: parseMap(get('amc.activeAct')), done: parseList(get('amc.done')) };
  }

  function two(n) { return (n < 10 ? '0' : '') + n; }
  function dayKey(d) { return d.getFullYear() + '-' + two(d.getMonth() + 1) + '-' + two(d.getDate()); }
  function hourKey(d) { return dayKey(d) + 'T' + two(d.getHours()); }
  /* "YYYY-MM-DDTHH" (local) to a Date, or null. */
  function parseHour(k) {
    var m = /^(\d{4})-(\d{2})-(\d{2})T(\d{2})$/.exec(k);
    return m ? new Date(+m[1], +m[2] - 1, +m[3], +m[4]) : null;
  }
  function startOfDay(d) { return new Date(d.getFullYear(), d.getMonth(), d.getDate()); }
  /* Monday 00:00 of the week of d (local). */
  function startOfWeek(d) { var s = startOfDay(d); s.setDate(s.getDate() - ((s.getDay() + 6) % 7)); return s; }

  function startOfMonth(d) { return new Date(d.getFullYear(), d.getMonth(), 1); }
  function addDays(d, n) { var x = new Date(d.getFullYear(), d.getMonth(), d.getDate()); x.setDate(x.getDate() + n); return x; }
  function hourLabel(hr) { return (hr % 12 === 0 ? 12 : hr % 12) + (hr < 12 ? 'am' : 'pm'); }
  function dayLong(s) { return DAY[s.getDay()] + ' ' + s.getDate() + ' ' + MON[s.getMonth()] + ' ' + s.getFullYear(); }
  /* "YYYY-MM-DD" or "YYYY-MM" (from a date or month input) to local midnight, or null. */
  function parseDate(v) {
    var m = /^(\d{4})-(\d{2})(?:-(\d{2}))?$/.exec(String(v || ''));
    if (!m) return null;
    var d = new Date(+m[1], +m[2] - 1, m[3] ? +m[3] : 1);
    return d.getMonth() === +m[2] - 1 ? d : null;
  }
  function monthKey(d) { return d.getFullYear() + '-' + two(d.getMonth() + 1); }

  /* The buckets of the chart, oldest first: [{label, long, start, end, sel}] (Dates, end exclusive).
     With no anchor (the latest): hour = the last 24 hours, day = 14 days, week = 12 weeks (Monday first),
     month = 12 months, each ending now. With an anchor date (owner, 21 Dec 2026, "select date / week"):
     hour = each hour of that day (23 or 25 on a clock-change day), day = the 14 days ending on it, week = the
     12 weeks ending with its week, month = the 12 months ending with its month. sel marks the chosen day, week
     or month (the last bar). */
  function buckets(mode, now, anchor) {
    var out = [], i, s, e, ref = anchor || now;
    if (mode === 'hour' && anchor) {
      var d0 = startOfDay(anchor), d1 = addDays(d0, 1).getTime();
      // Step in real hours, not clock hours, so a clock-change day has its true 23 or 25 hours.
      for (s = d0; s.getTime() < d1; s = e) {
        e = new Date(s.getTime() + 3600000);
        if (e.getTime() > d1) e = new Date(d1);
        out.push({ label: hourLabel(s.getHours()), long: dayLong(s) + ', ' + hourLabel(s.getHours()), start: s, end: e, sel: false });
      }
    } else if (mode === 'hour') {
      var h0 = new Date(now.getFullYear(), now.getMonth(), now.getDate(), now.getHours());
      for (i = 23; i >= 0; i--) {
        s = new Date(h0); s.setHours(s.getHours() - i); e = new Date(s); e.setHours(e.getHours() + 1);
        out.push({ label: hourLabel(s.getHours()), long: DAY[s.getDay()] + ' ' + s.getDate() + ' ' + MON[s.getMonth()] + ', ' + hourLabel(s.getHours()), start: s, end: e, sel: false });
      }
    } else if (mode === 'week') {
      var w0 = startOfWeek(ref);
      for (i = 11; i >= 0; i--) {
        s = new Date(w0); s.setDate(s.getDate() - 7 * i); e = new Date(s); e.setDate(e.getDate() + 7);
        out.push({ label: s.getDate() + ' ' + MON[s.getMonth()], long: 'Week of ' + s.getDate() + ' ' + MON[s.getMonth()] + ' ' + s.getFullYear(), start: s, end: e, sel: i === 0 });
      }
    } else if (mode === 'month') {
      for (i = 11; i >= 0; i--) {
        s = new Date(ref.getFullYear(), ref.getMonth() - i, 1); e = new Date(s.getFullYear(), s.getMonth() + 1, 1);
        out.push({ label: MON[s.getMonth()], long: MON[s.getMonth()] + ' ' + s.getFullYear(), start: s, end: e, sel: i === 0 });
      }
    } else { // day
      var dd = startOfDay(ref);
      for (i = 13; i >= 0; i--) {
        s = new Date(dd); s.setDate(s.getDate() - i); e = new Date(s); e.setDate(e.getDate() + 1);
        out.push({ label: DAY[s.getDay()] + ' ' + s.getDate(), long: dayLong(s), start: s, end: e, sel: i === 0 });
      }
    }
    return out;
  }

  /* The chosen period of a view: {start, end, long} (hour: the day, or the last 24 hours with no anchor;
     day: the day; week: its week; month: its month). */
  function period(mode, now, anchor) {
    var ref = anchor || now, s, e;
    if (mode === 'hour' && !anchor) {
      var bs = buckets('hour', now);
      return { start: bs[0].start, end: bs[bs.length - 1].end, long: 'Last 24 hours' };
    }
    if (mode === 'week') { s = startOfWeek(ref); e = addDays(s, 7); return { start: s, end: e, long: 'Week of ' + s.getDate() + ' ' + MON[s.getMonth()] + ' ' + s.getFullYear() }; }
    if (mode === 'month') { s = startOfMonth(ref); e = new Date(s.getFullYear(), s.getMonth() + 1, 1); return { start: s, end: e, long: MON[s.getMonth()] + ' ' + s.getFullYear() }; }
    s = startOfDay(ref); e = addDays(s, 1);
    return { start: s, end: e, long: dayLong(s) };
  }

  /* Seconds of active play from start (inclusive) to end (exclusive). */
  function sumRange(active, start, end) {
    var a = start.getTime(), b = end.getTime(), sum = 0;
    Object.keys(active || {}).forEach(function (k) {
      var d = parseHour(k), sec = secondsOf(active[k]);
      if (d && sec && d.getTime() >= a && d.getTime() < b) sum += sec;
    });
    return sum;
  }

  /* The anchor one step back (dir -1) or on (dir 1): hour view a day, day view 7 days, week view a week,
     month view a month (the day kept, or the month's last day). Never past today; no anchor counts as today. */
  function step(mode, anchor, dir, now) {
    var a = startOfDay(anchor || now), today = startOfDay(now), out;
    if (mode === 'month') {
      var first = new Date(a.getFullYear(), a.getMonth() + dir, 1);
      var last = new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate();
      out = new Date(first.getFullYear(), first.getMonth(), Math.min(a.getDate(), last));
    } else {
      out = addDays(a, dir * (mode === 'hour' ? 1 : 7));
    }
    return out.getTime() > today.getTime() ? today : out;
  }
  /* True when Next can move: the chosen day, week or month is before the current one. */
  function canNext(mode, anchor, now) {
    if (!anchor) return false;
    var a = startOfDay(anchor), t = startOfDay(now);
    if (mode === 'week') return startOfWeek(a).getTime() < startOfWeek(t).getTime();
    if (mode === 'month') return startOfMonth(a).getTime() < startOfMonth(t).getTime();
    return a.getTime() < t.getTime();
  }

  function secondsOf(v) { return typeof v === 'number' && isFinite(v) && v > 0 ? v : 0; }

  /* Seconds of active play in each bucket: [{label, long, seconds, sel}]. */
  function series(active, mode, now, anchor) {
    var bs = buckets(mode, now, anchor), first = bs[0].start.getTime(), last = bs[bs.length - 1].end.getTime();
    var sums = bs.map(function () { return 0; });
    Object.keys(active || {}).forEach(function (k) {
      var d = parseHour(k), sec = secondsOf(active[k]);
      if (!d || !sec) return;
      var t = d.getTime();
      if (t < first || t >= last) return;
      for (var i = 0; i < bs.length; i++) {
        if (t >= bs[i].start.getTime() && t < bs[i].end.getTime()) { sums[i] += sec; break; }
      }
    });
    return bs.map(function (b, i) { return { label: b.label, long: b.long, seconds: sums[i], sel: b.sel }; });
  }

  /* Seconds today, this week (from Monday) and in all. */
  function totals(active, now) {
    var today = startOfDay(now).getTime(), week = startOfWeek(now).getTime(), out = { today: 0, week: 0, all: 0 };
    Object.keys(active || {}).forEach(function (k) {
      var d = parseHour(k), sec = secondsOf(active[k]);
      if (!d || !sec) return;
      out.all += sec;
      if (d.getTime() >= week) out.week += sec;
      if (d.getTime() >= today) out.today += sec;
    });
    return out;
  }

  /* Seconds per activity over all days: {"<topic key>": seconds}. */
  function activityTime(activeAct) {
    var out = {};
    Object.keys(activeAct || {}).forEach(function (day) {
      var m = activeAct[day];
      if (!isObj(m)) return;
      Object.keys(m).forEach(function (k) { out[k] = (out[k] || 0) + secondsOf(m[k]); });
    });
    return out;
  }

  /* The Practice records of amc.log or amc.done: those with no flow. */
  function practiceOnly(list) { return (list || []).filter(function (r) { return isObj(r) && !r.f; }); }

  /* The rounds of one flow ('revise' or 'timed'), newest first, with their totals. A round left early has no stars. */
  function flowRounds(done, flow) {
    var out = { rounds: [], right: 0, asked: 0, stars: 0 };
    out.rounds = doneList(done).filter(function (r) { return r.f === flow && r.e === 'round'; });
    out.rounds.forEach(function (r) {
      out.right += secondsOf(r.n); out.asked += secondsOf(r.of); out.stars += secondsOf(r.st);
    });
    return out;
  }

  /* "maths/7/ratios" -> {subject, year, topic}; anything else keeps the whole key as the topic. */
  function splitKey(k) {
    var m = /^([^/]+)\/(\d+)\/(.+)$/.exec(String(k || ''));
    return m ? { subject: m[1], year: +m[2], topic: m[3] } : { subject: '', year: null, topic: String(k || '') };
  }
  function cap(s) { s = String(s || ''); return s.charAt(0).toUpperCase() + s.slice(1); }
  function yearName(y) { return y === 0 ? 'Foundation' : 'Year ' + y; }
  function groupName(subject, year) {
    return (subject ? cap(subject) : 'Other') + (typeof year === 'number' ? ', ' + yearName(year) : '');
  }

  /* Names from the catalog the site already fetches: {topics: {"<key>": title}, games: {"<id>": title}}. */
  function namesFrom(cat) {
    var n = { topics: {}, games: {} };
    if (!isObj(cat)) return n;
    if (isObj(cat.years)) {
      Object.keys(cat.years).forEach(function (y) {
        (Array.isArray(cat.years[y]) ? cat.years[y] : []).forEach(function (t) {
          if (isObj(t) && typeof t.key === 'string' && typeof t.title === 'string') n.topics[t.key] = t.title;
        });
      });
    }
    (Array.isArray(cat.games) ? cat.games : []).forEach(function (g) {
      if (isObj(g) && typeof g.gameId === 'string' && typeof g.title === 'string') n.games[g.gameId] = g.title;
    });
    return n;
  }
  function topicName(names, k) {
    if (k == null || k === '') return 'Mixed topics';
    var t = names && names.topics && names.topics[k];
    return t || cap(splitKey(k).topic.replace(/_/g, ' '));
  }
  function gameName(names, id) {
    var g = names && names.games && names.games[id];
    return g || GAMES[id] || cap(String(id || '').replace(/_/g, ' '));
  }
  function diffName(d) { return DIFF[d] || ''; }

  /* The answers by subject and year, then by activity, newest first inside:
     [{key, name, right, wrong, activities: [{key, right, wrong, last, answers: [...]}]}]; groups and activities are
     ordered by their most recent answer. */
  function groupAnswers(log) {
    var groups = {}, order = [];
    (log || []).forEach(function (r) {
      if (!isObj(r) || typeof r.t !== 'number') return;
      var sk = splitKey(r.k), gk = sk.subject + '/' + (sk.year === null ? '' : sk.year);
      var g = groups[gk];
      if (!g) { g = groups[gk] = { key: gk, subject: sk.subject, year: sk.year, right: 0, wrong: 0, last: 0, acts: {}, activities: [] }; order.push(g); }
      var ak = r.k == null ? '' : String(r.k), a = g.acts[ak];
      if (!a) { a = g.acts[ak] = { key: ak, right: 0, wrong: 0, last: 0, answers: [] }; g.activities.push(a); }
      var ok = r.r === 1 || r.r === true;
      if (ok) { g.right++; a.right++; } else { g.wrong++; a.wrong++; }
      a.answers.push(r);
      if (r.t > a.last) a.last = r.t;
      if (r.t > g.last) g.last = r.t;
    });
    order.forEach(function (g) {
      delete g.acts;
      g.activities.forEach(function (a) { a.answers.sort(function (x, y) { return y.t - x.t; }); });
      g.activities.sort(function (x, y) { return y.last - x.last; });
    });
    return order.sort(function (x, y) { return y.last - x.last; });
  }

  /* One line of what a completion was. */
  function doneText(rec, names) {
    var d = diffName(rec.d), topic = topicName(names, rec.k);
    switch (rec.e) {
      case 'difficulty': return 'Passed ' + (d || 'a difficulty') + ' in ' + topic;
      case 'known': return topic + ' completed (all difficulties passed)';
      case 'check': return '"I know this" check on ' + topic + ': ' + (rec.ok === 1 ? 'passed' : 'not yet');
      case 'round': return 'Round finished: ' + topic + (d ? ' (' + d + ')' : '');
      default: return topic;
    }
  }
  /* The score part of a completion: "8 of 10 right, score 120, 2 stars" (only what is known). */
  function doneScore(rec) {
    var p = [];
    if (typeof rec.n === 'number' && typeof rec.of === 'number') p.push(rec.n + ' of ' + rec.of + ' right');
    if (typeof rec.s === 'number') p.push('score ' + rec.s);
    if (typeof rec.st === 'number' && rec.st > 0) p.push(rec.st + (rec.st === 1 ? ' star' : ' stars'));
    return p.join(', ');
  }
  function doneList(done) {
    return (done || []).filter(function (r) { return isObj(r) && typeof r.t === 'number'; })
      .slice().sort(function (a, b) { return b.t - a.t; });
  }

  /* 3725 -> "1 h 2 min"; 42 -> "42 s"; 0 -> "0 min". */
  function fmtDuration(sec) {
    sec = Math.max(0, Math.round(sec || 0));
    if (sec === 0) return '0 min';
    if (sec < 60) return sec + ' s';
    var m = Math.round(sec / 60), h = Math.floor(m / 60);
    return h ? h + ' h' + (m % 60 ? ' ' + (m % 60) + ' min' : '') : m + ' min';
  }
  /* Milliseconds to answer -> "4.2 s" or "1 min 5 s"; null -> "". */
  function fmtAnswerTime(ms) {
    if (typeof ms !== 'number' || !isFinite(ms) || ms < 0) return '';
    if (ms < 60000) return (Math.round(ms / 100) / 10) + ' s';
    var s = Math.round(ms / 1000);
    return Math.floor(s / 60) + ' min' + (s % 60 ? ' ' + (s % 60) + ' s' : '');
  }
  /* ms since 1970 -> "Mon 21 Dec 2026, 9:05 am" (local time). */
  function fmtDateTime(t) {
    var d = new Date(t), h = d.getHours();
    return DAY[d.getDay()] + ' ' + d.getDate() + ' ' + MON[d.getMonth()] + ' ' + d.getFullYear() + ', ' +
      (h % 12 === 0 ? 12 : h % 12) + ':' + two(d.getMinutes()) + ' ' + (h < 12 ? 'am' : 'pm');
  }

  var api = { KEYS: KEYS, parseList: parseList, parseMap: parseMap, load: load, hourKey: hourKey, dayKey: dayKey,
              parseHour: parseHour, parseDate: parseDate, monthKey: monthKey, startOfWeek: startOfWeek, buckets: buckets,
              series: series, period: period, sumRange: sumRange, step: step, canNext: canNext, totals: totals,
              activityTime: activityTime, splitKey: splitKey, groupName: groupName, namesFrom: namesFrom,
              topicName: topicName, gameName: gameName, diffName: diffName, groupAnswers: groupAnswers,
              doneText: doneText, doneScore: doneScore, doneList: doneList,
              practiceOnly: practiceOnly, flowRounds: flowRounds, fmtDuration: fmtDuration,
              fmtAnswerTime: fmtAnswerTime, fmtDateTime: fmtDateTime };
  root.AMCReport = api;
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
})(typeof window !== 'undefined' ? window : (typeof globalThis !== 'undefined' ? globalThis : this));
