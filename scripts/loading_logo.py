#!/usr/bin/env python3
"""Put the Active Mind Craft logo on a built game's loading screen.

  loading_logo.py <built index.html> <brand logo svg>

The app's web/index.html shows a #loading block (app icon, <h1> with the family name, a sliding bar,
"Getting ready...") until Flutter's `flutter-first-frame` event removes it. This replaces the content of that
block with the centred logo (inline SVG, no extra request), the sliding bar and "Getting ready...". When the page
has no #loading block, the block, its style and the removal script are added (warning, build not failed). The
page <title> and the rest of the page are not changed.
"""
import re, sys

LOGO_CSS = """#loading svg { width: min(220px, 56vw); height: auto; display: block; }
    #loading .pbar { width: min(280px, 70vw); height: 8px; border-radius: 4px; background: #ffffff22; overflow: hidden; }
    #loading .pbar i { display: block; height: 100%; width: 4%; border-radius: 4px; background: #18B5A0; transition: width .35s ease-out; }
    #loading .tip { max-width: min(340px, 84vw); min-height: 2.8em; margin: 0; color: #b9c3dd; font-size: 14px; }
    #loading .err { max-width: min(340px, 84vw); }
    #loading .err b { display: block; font-size: 18px; margin-bottom: 6px; }
    #loading .err p { margin: 0 0 16px; }
    #loading .err a, #loading .err button { display: inline-flex; align-items: center; justify-content: center; min-height: 48px; padding: 0 22px; margin: 4px; border-radius: 999px; border: 2px solid #ffc24d; background: #ffc24d; color: #101820; font: 700 16px system-ui, sans-serif; text-decoration: none; cursor: pointer; }
    #loading .err a { background: none; color: #ffc24d; }
    #loading.failed .pbar, #loading.failed .tip, #loading.failed .msg { display: none; }
    #loading .err[hidden] { display: none; }
"""
LOADING_JS = """<script>
    (function () {
      var box = document.getElementById('loading');
      if (!box) return;
      var fill = box.querySelector('.pbar i'), bar = box.querySelector('.pbar'), tip = box.querySelector('.tip');
      var tips = ['Tip: press Enter or Space to start a round.', 'Tip: Esc takes you back out of a game.',
        'Tip: pick your year once and every game remembers it.', 'Tip: your stars are saved on this device only.',
        'Tip: stuck? Read the rules from the Rules button.', 'Tip: a short round every day beats one long one.'];
      var t0 = Date.now(), shown = 4, ti = Math.floor(Math.random() * tips.length), done = false, failed = false;
      function set(v) { v = Math.max(shown, Math.min(100, v)); shown = v; fill.style.width = v + '%'; bar.setAttribute('aria-valuenow', String(Math.round(v))); }
      /* A real bar from what the browser has fetched so far (the engine, the app code, the content); between steps it
         creeps forward so it never looks stuck. */
      function floorNow() {
        var f = 6, es = [];
        try { es = performance.getEntriesByType('resource'); } catch (e) { /* old browser */ }
        var assets = 0;
        es.forEach(function (e) {
          if (!e.responseEnd) return;
          var n = e.name;
          if (/flutter(_bootstrap)?\\.js/.test(n)) f = Math.max(f, 14);
          if (/canvaskit/.test(n) && /\\.wasm/.test(n)) f = Math.max(f, 44);
          if (/main\\.dart\\.(js|wasm|mjs)/.test(n)) f = Math.max(f, 78);
          if (/\\/assets\\//.test(n)) assets++;
        });
        if (f >= 78) f = Math.min(94, f + assets * 1.5);
        return f;
      }
      function tick() {
        if (done || failed) return;
        var floor = floorNow(), cap = floor < 14 ? 13 : floor < 44 ? 43 : floor < 78 ? 77 : 96;
        set(Math.max(floor, Math.min(cap, shown + (cap - shown) * 0.05)));
        if (Date.now() - t0 > 60000) fail();
      }
      function fail() {
        if (done || failed) return;
        failed = true; box.classList.add('failed');
        var e = box.querySelector('.err'); if (e) e.hidden = false;
        var b = box.querySelector('.err button'); if (b) { try { b.focus(); } catch (x) { /* ignore */ } }
      }
      var iv = setInterval(tick, 300);
      var tv = setInterval(function () { if (done || failed) return; ti = (ti + 1) % tips.length; tip.textContent = tips[ti]; }, 4500);
      tip.textContent = tips[ti]; set(4); tick();
      window.addEventListener('flutter-first-frame', function () { done = true; set(100); clearInterval(iv); clearInterval(tv); });
      /* A script that fails to load (offline, blocked): show the way out at once. */
      window.addEventListener('error', function (ev) {
        var t = ev.target;
        if (t && t.tagName === 'SCRIPT' && /flutter|main\\.dart|canvaskit/.test(t.src || '')) fail();
      }, true);
      window.addEventListener('unhandledrejection', function () { if (!done && Date.now() - t0 > 2000 && shown < 20) fail(); });
    })();
  </script>"""
ERR_HTML = """<div class="err" hidden role="alert"><b>This game did not load.</b><p>Check your connection and try once more.</p><button type="button" onclick="location.reload()">Try again</button><a href="/">All games</a></div>"""
FALLBACK_CSS = """
  <style>
    html, body { margin: 0; height: 100%; background: #101820; }
    #loading {
      position: fixed; inset: 0; display: flex; flex-direction: column; align-items: center;
      justify-content: center; gap: 16px; background: #101820; color: #fff;
      font-family: system-ui, sans-serif; text-align: center; transition: opacity .4s;
    }
    #loading p { margin: 0; opacity: .7; font-size: 14px; }
    #loading .bar { width: 120px; height: 4px; border-radius: 2px; background: #ffffff22; overflow: hidden; }
    #loading .bar::after { content: ""; display: block; width: 40%; height: 100%; background: #18B5A0;
      animation: slide 1.4s ease-in-out infinite; }
    @keyframes slide { from { margin-left: -40%; } to { margin-left: 100%; } }
  </style>
"""
REMOVE_JS = """  <script>
    window.addEventListener('flutter-first-frame', function () {
      var el = document.getElementById('loading');
      if (!el) return;
      el.style.opacity = '0';
      setTimeout(function () { el.remove(); }, 450);
    });
  </script>
"""


def find_block(s):
    """Return (start, inner_start, inner_end, end) of the <div id="loading"> element, matching nested divs."""
    m = re.search(r'<div\b[^>]*\bid="loading"[^>]*>', s)
    if not m:
        return None
    depth, pos = 1, m.end()
    for t in re.finditer(r'<(/?)div\b[^>]*>', s[pos:]):
        depth += -1 if t.group(1) else 1
        if depth == 0:
            return m.start(), m.end(), pos + t.start(), pos + t.end()
    raise AssertionError('unclosed #loading block')


def main(page, logo):
    s = open(page).read()
    svg = open(logo).read().strip()
    assert svg.startswith('<svg') and svg.endswith('</svg>'), 'logo is not a single svg'
    svg = re.sub(r'\s(width|height)="\d+"', '', svg, count=2)  # sized by CSS
    inner = ('\n    ' + svg + '\n    <div class="pbar" role="progressbar" aria-label="Loading the game" aria-valuemin="0" aria-valuemax="100" aria-valuenow="4"><i></i></div>'
             '\n    <p class="msg">Getting ready...</p>\n    <p class="tip" aria-live="off"></p>\n    ' + ERR_HTML + '\n    ' + LOADING_JS + '\n  ')
    blk = find_block(s)
    if blk:
        _, a, b, _ = blk
        s = s[:a] + inner + s[b:]
        if '#loading .pbar' not in s:
            assert '</style>' in s, 'no <style> to add the logo size to'
            s = s.replace('</style>', '  ' + LOGO_CSS + '  </style>', 1)
        assert 'flutter-first-frame' in s, 'removal script missing'
    else:
        print('WARNING: %s has no #loading block; adding one' % page)
        assert '</head>' in s and '<body' in s
        s = s.replace('</head>', FALLBACK_CSS + '  <style>\n    ' + LOGO_CSS + '  </style>\n</head>', 1)
        s = re.sub(r'(<body[^>]*>)', lambda m: m.group(1) + '\n  <div id="loading">' + inner + '</div>\n' + REMOVE_JS, s, count=1)
    assert 'id="loading"' in s and '<svg' in s and 'Getting ready...' in s and 'flutter-first-frame' in s
    assert '<h1>' not in s[s.index('id="loading"'):s.index('Getting ready...')], 'old heading left in #loading'
    open(page, 'w').write(s)
    print('loading screen: logo set in', page)


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
