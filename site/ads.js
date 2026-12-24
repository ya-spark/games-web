/* Google AdSense for the site and the games: the ONE place that decides whether an ad may show (owner, 24 Dec 2026).
   The audience is children, so every ad is tagged child-directed (data-tag-for-age-treatment="1") and non-personalised, there
   are display ads only, each in a place we chose, and none during a round. Google's script is loaded only when an ad is about
   to show, so with ads off no page contacts Google.
   OFF SWITCH: enabled = false (no game needs a rebuild of its own code). A place without its ad unit id shows nothing.
   In AdSense, Auto ads must stay OFF: it would let Google choose places by itself, also during play.
   Places: list (games list, below the games), side (right column of a game, after a round), results (phones, after a round). */
(function (root) {
  'use strict';
  var CONFIG = {
    enabled: true,
    client: 'ca-pub-3895998935210348',
    test: false, // true: Google's test ads (data-adtest="on")
    slots: { list: '4498211146', side: '7807075770', results: '6493994106' }
  };

  /* No ads for visitors in Europe until a consent message is set up. There is no server to ask, so the device's time zone
     decides; an unknown time zone also gets none. */
  function regionOk(zone) { return !!zone && !/^(Europe|Atlantic|Arctic)\//.test(zone) && !/^(Asia\/(Nicosia|Famagusta)|Africa\/Ceuta|GB|Eire|Portugal|Poland)$/.test(zone); }
  function zone() { try { return Intl.DateTimeFormat().resolvedOptions().timeZone || ''; } catch (e) { return ''; } }

  function allowed(place, cfg, tz) {
    return !!(cfg.enabled && /^ca-pub-\d{16}$/.test(cfg.client) && /^\d{6,}$/.test(cfg.slots[place] || '') && regionOk(tz));
  }

  /* The attributes of one ad unit. The child tag is not optional. */
  function attributes(place, cfg) {
    var a = { 'data-ad-client': cfg.client, 'data-ad-slot': cfg.slots[place], 'data-tag-for-age-treatment': '1' };
    if (cfg.test) a['data-adtest'] = 'on';
    return a;
  }

  function loadScript(doc) {
    if (doc.getElementById('amc-adsense')) return;
    root.adsbygoogle = root.adsbygoogle || [];
    root.adsbygoogle.requestNonPersonalizedAds = 1;
    var s = doc.createElement('script');
    s.id = 'amc-adsense'; s.async = true; s.crossOrigin = 'anonymous';
    s.src = 'https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js?client=' + CONFIG.client;
    doc.head.appendChild(s);
  }

  function ready(place) { return allowed(place, CONFIG, zone()); }

  /* Puts one ad of width x height into el. Returns false when no ad may show there. Google's script only sees elements that are
     in the document, so an element that is not attached yet is filled a moment later. */
  function mount(el, place, width, height) {
    if (!el || !ready(place)) return false;
    var doc = el.ownerDocument, tries = 0;
    (function fill() {
      if (!el.isConnected) { if (tries++ < 40) root.setTimeout(fill, 50); return; }
      var ins = doc.createElement('ins'), a = attributes(place, CONFIG);
      ins.className = 'adsbygoogle';
      ins.style.cssText = 'display:inline-block;width:' + width + 'px;height:' + height + 'px';
      Object.keys(a).forEach(function (k) { ins.setAttribute(k, a[k]); });
      el.appendChild(ins);
      loadScript(doc);
      try { (root.adsbygoogle = root.adsbygoogle || []).push({}); } catch (err) { /* blocked: the box stays empty */ }
    })();
    return true;
  }

  /* The place on the games list: <div data-ad="list" hidden>. The box gets its size before the ad loads. */
  function mountPage(doc) {
    Array.prototype.forEach.call(doc.querySelectorAll('[data-ad]'), function (box) {
      if (!ready(box.getAttribute('data-ad'))) return;
      box.hidden = false;
      var wide = box.clientWidth >= 760;
      var narrow = box.clientWidth < 300; /* small phones */
      mount(box, box.getAttribute('data-ad'), wide ? 728 : narrow ? 250 : 300, wide ? 90 : 250);
    });
  }

  var api = { ready: ready, mount: mount };
  if (typeof module !== 'undefined' && module.exports) { module.exports = { CONFIG: CONFIG, regionOk: regionOk, allowed: allowed, attributes: attributes }; return; }
  root.AMCAds = api;
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', function () { mountPage(document); });
  else mountPage(document);
})(typeof window !== 'undefined' ? window : this);
