#!/usr/bin/env python3
"""Tests for fast_start.py: the page's script is run in Node against a pretend browser.

    python3 scripts/test_fast_start.py
"""
import hashlib, json, subprocess, sys, tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
RUN = r"""
const fs=require('fs'),vm=require('vm');const [,,html,hash,state,vendor]=process.argv;
const src=/<script>(\(function[\s\S]*?)<\/script>/.exec(fs.readFileSync(html,'utf8'))[1];const web=require('path').dirname(html);
const calls=[],links=[];const g={URL,Response,Promise,JSON,Intl:{v8BreakIterator:1,Segmenter:1},ImageDecoder:1,console,decodeURIComponent,
document:{baseURI:'http://x/_b/y7/',createElement:()=>({}),head:{appendChild:l=>links.push(l.href)}},navigator:{vendor,userAgent:''},
location:{hash},localStorage:{getItem:()=>state||null}};
g.window=g;g.fetch=async u=>{const p=u.replace('http://x/_b/y7/','');calls.push(p);const f=web+'/'+p.split('?')[0];
return fs.existsSync(f)?new Response(fs.readFileSync(f)):new Response('',{status:404})};
vm.runInNewContext(src,g);
(async()=>{await new Promise(r=>setTimeout(r,60));const first=calls.slice();
const text=await (await g.fetch('assets/assets/content/index.json')).text();
const again=await (await g.fetch('assets/assets/content/index.json')).text();
await g.fetch('assets/assets/content/packs/b.json');const miss=(await g.fetch('nope.json')).status;
console.log(JSON.stringify({first,links,then:calls.slice(first.length),same:text===again&&text.includes('packs'),miss}))})();
"""


def make(d, craft=True):
    w = Path(d) / "web"
    def put(f, t):
        p = w / f
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(t)
    put("index.html", '<html><head><base href="/_b/y7/"></head><body><script src="flutter_bootstrap.js" async></script></body></html>')
    put("flutter_bootstrap.js", '_flutter.buildConfig={"builds":[{"mainJsPath":"main.dart.js"}]};\n_flutter.loader.load();')
    put("main.dart.js", "main")
    for f in ("canvaskit.js", "canvaskit.wasm", "chromium/canvaskit.js", "chromium/canvaskit.wasm"):
        put("canvaskit/" + f, f)
    put("assets/FontManifest.json", '[{"family":"N","fonts":[{"asset":"fonts/n.ttf"}]}]')
    put("assets/fonts/n.ttf", "font")
    put("assets/app.config.yaml", "theme:\n  design: craft_x\n")
    put("assets/products.yaml", "p")
    put("assets/assets/design/tokens.json", "{}")
    put("assets/assets/design/craft_x/tokens.json", "{}")
    if craft:
        c = "assets/assets/content/"
        packs = []
        for t in "abc":
            ref = {}
            for kind, path in (("file", "packs/%s.json" % t), ("lesson", "packs/%s.lesson.json" % t)):
                put(c + path, kind + t)
                ref[kind] = {"path": path, "sha256": hashlib.sha256((kind + t).encode()).hexdigest()}
            packs.append(dict(ref, subject="maths", year=7, topic=t))
        put(c + "index.json", json.dumps({"packs": packs}))
        put(c + "topics.yaml", "t")
        put(c + "offers_7.json", "{}")
        put(c + "offers_8.json", "{}")
    return w


def build(w):
    return subprocess.run([sys.executable, str(HERE / "fast_start.py"), str(w)], capture_output=True, text=True)


def page(w, hash_="", state="", vendor="Google Inc."):
    js = w.parent / "run.cjs"
    js.write_text(RUN)
    r = subprocess.run(["node", str(js), str(w / "index.html"), hash_, state, vendor], capture_output=True, text=True)
    assert r.returncode == 0, r.stderr
    return json.loads(r.stdout)


with tempfile.TemporaryDirectory() as d:
    w = make(d)
    r = build(w)
    assert r.returncode == 0, r.stderr
    warm = json.loads((w / "start.json").read_text())
    engine = warm["engine"].replace("/_b/y7/", "")
    assert (w / engine / "chromium/canvaskit.wasm").is_file() and not (w / "canvaskit").exists()
    boot = (w / "flutter_bootstrap.js").read_text()
    assert 'canvasKitBaseUrl:"%s"' % engine in boot and '"mainJsPath":"main.dart.js?v=' in boot
    assert not any("offers_" in f or "/packs/" in f for f in warm["files"]), warm
    for f in warm["files"]:
        assert (w / f.replace("/_b/y7/", "").split("?")[0]).is_file(), f

    got = page(w, "#/play/door_runner/maths/7/b")
    asked = [f.split("?")[0].split("content/")[-1] for f in got["first"]]
    assert "packs/b.json" in asked and "offers_7.json" in asked, asked
    assert not {"packs/a.json", "packs/c.json", "packs/b.lesson.json", "offers_8.json"} & set(asked), asked
    assert len(set(got["first"])) == len(got["first"]), "nothing is fetched twice"
    assert all("?v=" in f for f in got["first"] if not f.endswith(".wasm")), got["first"]
    assert got["links"] == [engine + "chromium/canvaskit.js"] and engine + "chromium/canvaskit.wasm" in got["first"]
    # the app's first read takes the download on its way over; a second read asks again; the pack was taken over too
    assert got["same"] and [f.split("?")[0] for f in got["then"]] == ["assets/assets/content/index.json", "nope.json"], got["then"]
    assert got["miss"] == 404

    learn = [f.split("?")[0].split("/")[-1] for f in page(w, "#/learn/maths/7/b")["first"]]
    assert "b.json" in learn and "b.lesson.json" in learn
    saved = [f.split("?")[0].split("/")[-1] for f in page(w, "#/play/x/auto", '{"year":8}')["first"]]
    assert "offers_8.json" in saved and not any(f in saved for f in ("a.json", "b.json", "c.json"))
    assert engine + "canvaskit.wasm" in page(w, "", "", "Apple Computer, Inc.")["first"]

with tempfile.TemporaryDirectory() as d:  # a puzzle build has no content
    w = make(d, craft=False)
    assert build(w).returncode == 0
    assert not any("content" in f for f in json.loads((w / "start.json").read_text())["files"])

with tempfile.TemporaryDirectory() as d:  # an unexpected loader: nothing is changed
    w = make(d)
    (w / "flutter_bootstrap.js").write_text("something else")
    before = (w / "index.html").read_text()
    assert build(w).returncode != 0
    assert (w / "index.html").read_text() == before and (w / "canvaskit").is_dir() and not (w / "start.json").exists()

print("test_fast_start.py: all passed")
