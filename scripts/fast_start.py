#!/usr/bin/env python3
"""Make a built game start fast. Runs last on the web bundle (build_game.sh); the app checkout is not changed.

    python3 scripts/fast_start.py <build/web>

A game page used to load in steps: the page, then the loader, then the engine and the code, then the settings one after
the other, and every click on a game asked the server again for each file. This step

  1. gives the files a start needs an address that changes with their content (`?v=<hash>`; the engine sits in a folder
     named after its content), so the server lets the browser keep them (serve-static.cjs: a year, immutable) and the
     next game starts from the browser's own copy;
  2. adds a script to the page's head that starts those downloads at once and together: the engine, the code, the fonts,
     the settings, and for a Craft game the content index, the year's table of counts (year_offers.dart) and the pack of
     the ONE activity in the address (with its lesson when Learn opens it). The app's own reads take over the
     downloads already on their way. The other packs of the year are read by the app in the background;
  3. writes start.json, the list the games page (site/warm.js) fetches while the visitor is choosing a game.

Every edit is prepared first and written at the end: when something is not as expected it stops with nothing changed.
"""
import hashlib
import json
import re
import sys
from pathlib import Path

CONTENT = "assets/assets/content/"

JS = r"""(function(){try{
var S=__START__,K='__ENGINE__',C='__CONTENT__',V={},P={},nf=window.fetch;
function abs(u){return new URL(u,document.baseURI).href}
function ver(u){return V[u]?u+'?v='+V[u]:u}
function pre(f){var u=abs(f);if(!P[u]){P[u]=nf.call(window,ver(u));P[u].catch(function(){})}return P[u]}
for(var f in S)V[abs(f)]=S[f];
window.fetch=function(i,o){try{var s=typeof i==='string',u=s?i:(i&&i.url);u=u&&abs(u);
if(u&&String((o&&o.method)||(!s&&i&&i.method)||'GET').toUpperCase()==='GET'){
var p=P[u],again=function(){return nf.call(window,s?ver(u):i,o)};
if(p){delete P[u];return p.then(function(r){return r.ok?r:again()},again)}
if(s&&V[u])return again()}}catch(e){}
return nf.apply(window,arguments)};
var blink=navigator.vendor==='Google Inc.'||navigator.userAgent.indexOf('Edg/')>=0;
var E=K+(blink&&typeof ImageDecoder!=='undefined'&&typeof Intl.v8BreakIterator!=='undefined'&&typeof Intl.Segmenter!=='undefined'?'chromium/':'');
var l=document.createElement('link');l.rel='modulepreload';l.href=E+'canvaskit.js';document.head.appendChild(l);
pre(E+'canvaskit.wasm');
for(var g in S)if(g.indexOf(C+'offers_')!==0)pre(g);
if(!S[C+'index.json'])return;
var m=/^#\/(play\/[^\/]+|learn|lesson|topic)\/([^\/]+)\/(\d{1,2})(?:\/([^\/?]+))?/.exec(location.hash),y=m?+m[3]:null;
if(y===null)try{var a=JSON.parse(localStorage.getItem('amc.state'));if(a&&typeof a.year==='number')y=a.year}catch(e){}
if(y!==null&&S[C+'offers_'+y+'.json'])pre(C+'offers_'+y+'.json');
pre(C+'index.json').then(function(r){return r.clone().json()}).then(function(x){
var t=m&&m[4]?decodeURIComponent(m[4]):null,read=m&&m[1].indexOf('play/')!==0;
(x.packs||[]).forEach(function(p){[p.file,p.lesson].forEach(function(r){if(r&&r.path&&r.sha256)V[abs(C+r.path)]=r.sha256.slice(0,16)});
if(t&&p.year===y&&p.topic===t&&p.subject===m[2]){if(p.file)pre(C+p.file.path);if(read&&p.lesson)pre(C+p.lesson.path)}})}).catch(function(){});
}catch(e){}})();"""


def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()[:16]


def once(text, old, new, where):
    assert text.count(old) == 1, "%s: expected once: %s" % (where, old)
    return text.replace(old, new)


def start_files(web):
    """The files every start reads before the first screen, in the app's own order."""
    out = ["assets/FontManifest.json"]
    for family in json.loads((web / out[0]).read_text()):
        for font in family["fonts"]:
            out.append("assets/" + font["asset"])
    out += ["assets/app.config.yaml", "assets/products.yaml"]
    m = re.search(r"^\s+design:\s*(\w+)", (web / "assets/app.config.yaml").read_text(), re.M)
    if m:
        out += ["assets/assets/design/tokens.json", "assets/assets/design/%s/tokens.json" % m.group(1)]
    if (web / CONTENT / "index.json").is_file():
        out += [CONTENT + "index.json", CONTENT + "topics.yaml"]
        out += sorted(CONTENT + p.name for p in (web / CONTENT).glob("offers_*.json"))
    return [f for f in out if (web / f).is_file()]


def main():
    web = Path(sys.argv[1])
    index, boot = web / "index.html", web / "flutter_bootstrap.js"
    html, js = index.read_text(), boot.read_text()
    base = re.search(r'<base\s+href="([^"]+)"', html).group(1)

    ck = web / "canvaskit"
    parts = [ck / d / f for d in ("", "chromium") for f in ("canvaskit.js", "canvaskit.wasm")]
    engine = "canvaskit-%s/" % hashlib.sha256("".join(digest(p) for p in parts).encode()).hexdigest()[:12]

    main_js = "main.dart.js?v=" + digest(web / "main.dart.js")
    js = once(js, '"mainJsPath":"main.dart.js"', '"mainJsPath":"%s"' % main_js, boot.name)
    js = once(js, "_flutter.loader.load();", '_flutter.loader.load({config:{canvasKitBaseUrl:"%s"}});' % engine, boot.name)
    boot_src = "flutter_bootstrap.js?v=" + hashlib.sha256(js.encode()).hexdigest()[:16]

    start = {f: digest(web / f) for f in start_files(web)}
    head = '<link rel="preload" as="script" href="%s"><script>%s</script>' % (
        main_js,
        JS.replace("__START__", json.dumps(start, separators=(",", ":"))).replace("__ENGINE__", engine).replace("__CONTENT__", CONTENT),
    )
    html = once(html, 'src="flutter_bootstrap.js"', 'src="%s"' % boot_src, index.name)
    html = once(html, "</head>", head + "</head>", index.name)

    warm = {
        "files": [base + main_js, base + boot_src] + [base + f + "?v=" + h for f, h in start.items() if "/offers_" not in f],
        "engine": base + engine,
    }
    ck.rename(web / engine.rstrip("/"))
    boot.write_text(js)
    index.write_text(html)
    (web / "start.json").write_text(json.dumps(warm))
    print("fast start: %d files kept by the browser, engine in %s" % (len(start) + 2, engine))


if __name__ == "__main__":
    main()
