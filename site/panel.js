/* The side panel of the list pages (W7): the same "All games" block as the game pages (web_shell_layout.dart): stars lit,
   topics started, coins (only when `amc.coins` exists), the six derived achievements and links to My stars and the Report. No year and no
   topic names. Reads what is already saved (amc.state, amc.coins, amc.proved); writes nothing. Plain script: window.AMCPanel,
   and module.exports for the node test. Keep the numbers in step with overlay/common/lib/web_product/web_progress_view.dart. */
(function (root) {
  'use strict';
  function isObj(x) { return x !== null && typeof x === 'object' && !Array.isArray(x); }
  function parseCoins(raw) {
    if (typeof raw !== 'string' || raw === '') return null;
    var n = parseInt(raw, 10);
    if (/^\s*\d+\s*$/.test(raw)) return n;
    try { var j = JSON.parse(raw); if (isObj(j) && typeof j.balance === 'number' && j.balance >= 0 && Math.floor(j.balance) === j.balance) return j.balance; } catch (e) { /* not ours */ }
    return null;
  }
  /* get(key) returns the stored string or null. */
  function view(get, yearTopicKeys) {
    var s = { topics: {}, lessons: {} };
    try { var j = JSON.parse(get('amc.state') || 'null'); if (isObj(j) && j.v === 1) { if (isObj(j.topics)) s.topics = j.topics; if (isObj(j.lessons)) s.lessons = j.lessons; } } catch (e) { /* empty */ }
    var known = [], started = 0;
    Object.keys(s.topics).forEach(function (k) {
      var v = s.topics[k];
      if (v === 'known') { known.push(k); started++; } else if (v === 'practising') started++;
    });
    var full = known.some(function (k) { var m = s.lessons[k]; return isObj(m) && typeof m.v === 'number' && m.v > 0; });
    var keys = yearTopicKeys || [];
    var yearDone = keys.length > 0 && keys.every(function (k) { return known.indexOf(k) >= 0; });
    var stars = known.length;
    var ach = [
      ['First star', stars >= 1], ['Five stars', stars >= 5], ['Ten stars', stars >= 10],
      ['A full topic', full], ['A year done', yearDone], ['Proved it', get('amc.proved') === '1']
    ].map(function (a) { return { label: a[0], earned: a[1] }; });
    return { stars: stars, started: started, coins: parseCoins(get('amc.coins')), achievements: ach,
             earned: ach.filter(function (a) { return a.earned; }).length };
  }
  function el(tag, cls, text) { var e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; }
  function mount(host) {
    if (!host) return;
    var get = function (k) { try { return root.localStorage.getItem(k); } catch (e) { return null; } };
    var v = view(get, []);
    while (host.firstChild) host.removeChild(host.firstChild);
    // A night-sky card first: the number of stars lit and ten stars that fill (same look as the game page panel).
    var card = el('div', 'pcard');
    var big = el('div', 'pbigrow');
    big.appendChild(el('span', 'pbig', String(v.stars)));
    big.appendChild(el('span', 'pbiglabel', 'stars lit'));
    card.appendChild(big);
    card.appendChild(el('div', 'pstarted', v.started + ' started'));
    var stars = el('div', 'pstarrow');
    stars.setAttribute('aria-hidden', 'true');
    for (var i = 0; i < 10; i++) stars.appendChild(el('span', i < Math.min(v.stars, 10) ? 'lit' : 'dim', i < Math.min(v.stars, 10) ? '\u2605' : '\u2606'));
    card.appendChild(stars);
    if (v.coins !== null) card.appendChild(el('div', 'pstarted', v.coins + ' coins'));
    host.appendChild(card);
    var box = el('div', 'pbox');
    box.appendChild(el('h2', 'ptitle', 'Achievements  ' + v.earned + ' of 6'));
    var ul = el('ul', 'pach');
    v.achievements.forEach(function (a) {
      var li = el('li', a.earned ? 'on' : 'off', a.label);
      li.setAttribute('aria-label', a.label + (a.earned ? ', earned' : ', not yet'));
      ul.appendChild(li);
    });
    box.appendChild(ul);
    var a = el('a', 'plink', 'My stars'); a.href = '/trail.html'; box.appendChild(a);
    box.appendChild(document.createTextNode(' \u00b7 '));
    var rp = el('a', 'plink', 'Report'); rp.href = '/report.html'; box.appendChild(rp);
    host.appendChild(box);
  }
  var api = { view: view, parseCoins: parseCoins, mount: mount };
  root.AMCPanel = api;
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
})(typeof window !== 'undefined' ? window : (typeof globalThis !== 'undefined' ? globalThis : this));
