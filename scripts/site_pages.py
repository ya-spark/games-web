#!/usr/bin/env python3
"""Write the readable pages of the site: lessons, how to play, about, contact and privacy (owner, 24 Dec 2026).

Usage: site_pages.py --content <game-content checkout> --out <web root> [--site https://activemindcraft.com]

- /lessons/ and /lessons/<subject>-year-<n>/<lesson>/: one plain HTML page per lesson file (packs/<pack>/<pack>.lesson.json),
  the same text the games show before the questions. Only the year and the activity name are shown, never a strand or outcome.
- /how-to-play/, /about/, /contact/, /privacy/: from the texts below.
- /: the landing page (owner, 24 Dec 2026): text, lessons and links, no games shown on it. It carries an "under development,
  developers only" banner (BANNER below; set it to "" to take it down). The banner is a notice, not a lock.
- /go/: the games list (site/index.html), still noindex.
Run it after make_catalog.py (it adds to that sitemap.xml and robots.txt). Nothing here needs a network.
"""
import argparse
import html
import json
import re
import shutil
import sys
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SITE = ROOT / "site"
BRAND = "Active Mind Craft"
EMAIL = "ggprouser@gmail.com"
UPDATED = "24 December 2026"
BANNER = "Under development. Access is for developers only for now."
ADSENSE_META = '<meta name="google-adsense-account" content="ca-pub-3895998935210348">'
SUBJECTS = {"maths": "Maths", "english": "English"}
e = html.escape

CSS = """
:root{--bg:#F4F6FC;--surface:#fff;--line:#C3CBE0;--ink:#151B2E;--muted:#4A5470;--accent:#1D5FD1;--soft:#DCE7FB}
@media (prefers-color-scheme:dark){:root{--bg:#0B1020;--surface:#151C33;--line:#35416A;--ink:#EEF2FF;--muted:#A9B4D0;--accent:#7AB2FF;--soft:#25346B}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:17px/1.6 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif}
a{color:var(--accent)}a:focus-visible{outline:3px solid var(--accent);outline-offset:2px}
.top{background:#101A44}.top div{max-width:860px;margin:0 auto;padding:10px 16px;display:flex;flex-wrap:wrap;gap:6px 20px;align-items:center}
.top a{color:#fff;text-decoration:none;padding:8px 0}.top a:hover{text-decoration:underline}.top img{display:block;height:36px;width:auto}
main,footer{max-width:860px;margin:0 auto;padding:16px}h1{line-height:1.25;margin:.4em 0}h2{line-height:1.3;margin:1.6em 0 .4em}
.lead{font-size:1.1rem;color:var(--muted);margin-top:0}.box{background:var(--surface);border:1px solid var(--line);border-radius:14px;padding:4px 18px;margin:18px 0}
.go{display:inline-block;background:#ffc24d;color:#101820;font-weight:700;text-decoration:none;border-radius:999px;padding:12px 26px;margin:8px 0}
figure{margin:16px 0;overflow-x:auto}figure svg{max-width:100%;height:auto;display:block}figcaption{color:var(--muted);font-size:.92rem}
svg text{fill:var(--ink);font:14px system-ui,sans-serif}table{border-collapse:collapse}td,th{border:1px solid var(--line);padding:6px 14px;text-align:center}
dt{font-weight:700}dd{margin:0 0 8px}.next{display:flex;justify-content:space-between;gap:16px;flex-wrap:wrap}
.banner{margin:0;background:#ffc24d;color:#101820;font-weight:700;text-align:center;padding:8px 16px}
.cards{display:grid;grid-template-columns:repeat(auto-fit,minmax(230px,1fr));gap:14px}.cards .box{margin:0;padding:4px 18px 14px}.hero{padding:12px 0}
footer{color:var(--muted);font-size:.92rem;border-top:1px solid var(--line);margin-top:40px}footer a{margin-right:14px}
"""

NAV = [("/learn/", "Learn"), ("/lessons/", "Lessons"), ("/how-to-play/", "How to play"), ("/about/", "About")]
FOOT = NAV + [("/contact/", "Contact"), ("/privacy/", "Privacy")]


def slugify(t):
    t = unicodedata.normalize("NFKD", t).encode("ascii", "ignore").decode().lower()
    return re.sub(r"[^a-z0-9]+", "-", t).strip("-")


def page(title, desc, path, body, *, site, full_title=None, banner=""):
    nav = "".join(f'<a href="{h}">{e(t)}</a>' for h, t in NAV)
    foot = "".join(f'<a href="{h}">{e(t)}</a>' for h, t in FOOT)
    return f"""<!doctype html>
<html lang="en-AU"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<link rel="icon" href="/favicon.ico" sizes="16x16 32x32 48x48"><link rel="icon" type="image/svg+xml" href="/_site/art/icon/icon.svg">
<title>{e(full_title or f"{title} | {BRAND}")}</title><meta name="description" content="{e(desc)}"><meta name="robots" content="index, follow">
{ADSENSE_META}
<link rel="canonical" href="{site}{path}"><style>{CSS}</style></head><body>
{f'<p class="banner" role="note">{e(banner)}</p>' if banner else ""}
<header class="top"><div><a href="/"><img src="/_site/art/brand/logo-horizontal-dark.svg" width="180" height="36" alt="{BRAND}"></a>{nav}</div></header>
<main>
{body}
</main>
<footer><p>{foot}</p><p>{BRAND}. Free maths and English learning games.</p></footer>
</body></html>
"""


# ---- diagrams: the simple kinds are drawn; any other kind, or data with a key not known here, is left out ----
def _svg(w, h, inner, alt):
    return f'<svg viewBox="0 0 {w} {h}" width="{w}" height="{h}" role="img" aria-label="{e(alt)}">{inner}</svg>'


def _num(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool)


def _fmt(v):
    return f"{v:g}".replace("-", "−") if abs(v) < 1e6 else f"{v:,.0f}"


def number_line(d, alt):
    lo, hi, step = d["min"], d["max"], d["step"]
    n = round((hi - lo) / step)
    if n < 1 or n > 60:
        return None
    x = lambda v: 30 + (v - lo) / (hi - lo) * 580
    base = 90 if d.get("jumps") else 40
    every = max(1, -(-n // 10))
    out = [f'<path d="M20 {base}H620" stroke="var(--ink)" stroke-width="2"/>']
    for i in range(n + 1):
        v = lo + i * step
        out.append(f'<path d="M{x(v):.1f} {base - 6}v12" stroke="var(--ink)"/>')
        if i % every == 0:
            out.append(f'<text x="{x(v):.1f}" y="{base + 24}" text-anchor="middle">{e(_fmt(round(v, 6)))}</text>')
    for j in d.get("jumps", []):
        a, b = x(j["from"]), x(j["to"])
        out.append(f'<path d="M{a:.1f} {base - 8}Q{(a + b) / 2:.1f} 14 {b:.1f} {base - 8}" fill="none" stroke="var(--accent)" stroke-width="2.5"/>')
        out.append(f'<text x="{(a + b) / 2:.1f}" y="22" text-anchor="middle">{e(str(j.get("label", "")))}</text>')
    for p in d.get("points", []):
        out.append(f'<circle cx="{x(p):.1f}" cy="{base}" r="6" fill="var(--accent)"/>')
    return _svg(640, base + 34, "".join(out), alt)


def grid_array(d, alt):
    r, c = d["rows"], d["cols"]
    if r * c > 400:
        return None
    s = min(28, 560 // c)
    out = [f'<rect x="{x * s + 1}" y="{y * s + 1}" width="{s}" height="{s}" fill="{"var(--soft)" if y * c + x < d.get("shaded", 0) else "none"}" stroke="var(--ink)"/>'
           for y in range(r) for x in range(c)]
    return _svg(c * s + 2, r * s + 2, "".join(out), alt)


def fraction_bar(d, alt):
    n = d["parts"]
    if not 1 <= n <= 40:
        return None
    w = 560 / n
    out = [f'<rect x="{i * w + 1:.1f}" y="1" width="{w:.1f}" height="48" fill="{"var(--accent)" if i < d["shaded"] else "none"}" stroke="var(--ink)"/>' for i in range(n)]
    return _svg(562, 74, "".join(out) + f'<text x="281" y="69" text-anchor="middle">{e(str(d.get("label", "")))}</text>', alt)


def bar_chart(d, alt):
    cats, vals = d["categories"], d["values"]
    if not cats or len(cats) != len(vals) or max(vals) <= 0:
        return None
    w = 600 / len(cats)
    out = ['<path d="M10 180H630" stroke="var(--ink)"/>']
    for i, (c, v) in enumerate(zip(cats, vals)):
        h = v / max(vals) * 140
        cx = 20 + w * (i + .5)
        out.append(f'<rect x="{cx - w * .3:.1f}" y="{180 - h:.1f}" width="{w * .6:.1f}" height="{h:.1f}" fill="var(--accent)"/>'
                   f'<text x="{cx:.1f}" y="{172 - h:.1f}" text-anchor="middle">{e(_fmt(v))}</text><text x="{cx:.1f}" y="200" text-anchor="middle">{e(str(c))}</text>')
    return _svg(640, 226, "".join(out) + f'<text x="320" y="221" text-anchor="middle">{e(str(d.get("axisLabel", "")))}</text>', alt)


def rate_table(d, alt):
    if len(d["rows"]) != len(d["rowLabels"]):
        return None
    return "<table>" + "".join(f'<tr><th scope="row">{e(str(l))}</th>' + "".join(f"<td>{e(_fmt(v) if _num(v) else str(v))}</td>" for v in r) + "</tr>"
                               for l, r in zip(d["rowLabels"], d["rows"])) + "</table>"


DIAGRAMS = {
    "number_line": (number_line, {"min", "max", "step", "points", "jumps"}),
    "grid_array": (grid_array, {"rows", "cols", "shaded", "labels"}),
    "fraction_bar": (fraction_bar, {"parts", "shaded", "label"}),
    "bar_chart": (bar_chart, {"categories", "values", "axisLabel"}),
    "rate_table": (rate_table, {"rows", "rowLabels", "factor"}),
}


def diagram(g):
    fn, keys = DIAGRAMS.get((g or {}).get("kind"), (None, set()))
    if not fn or not set(g["data"]) <= keys:
        return ""
    try:
        drawn = fn(g["data"], g.get("alt", ""))
    except (KeyError, TypeError, ValueError, ZeroDivisionError):
        return ""
    return f'<figure>{drawn}<figcaption>{e(g.get("alt", ""))}</figcaption></figure>' if drawn else ""


# ---- lessons ----
def lesson_body(d, year, subject, prev, nxt):
    out = [f'<p><a href="/lessons/">All lessons</a> · Year {year} {SUBJECTS[subject]}</p><h1>{e(d["title"])}</h1><p class="lead">{e(d["summary"])}</p>']
    for s in d["sections"]:
        kind = s["type"]
        text = s.get("text") or []
        paras = "".join(f"<p>{e(p)}</p>" for p in ([text] if isinstance(text, str) else text))
        if kind == "explain":
            out.append(f'<h2>{e(s["heading"])}</h2>{paras}{diagram(s.get("diagram"))}')
            if s.get("keyTerms"):
                out.append('<div class="box"><p><b>Words to know</b></p><dl>' + "".join(f'<dt>{e(k["term"])}</dt><dd>{e(k["meaning"])}</dd>' for k in s["keyTerms"]) + "</dl></div>")
        elif kind == "example":
            steps = "".join(f'<li>{e(x["text"])}{diagram(x.get("diagram"))}</li>' for x in s["steps"])
            out.append(f'<div class="box"><h2>Worked example: {e(s["heading"])}</h2><p><b>{e(s["problem"])}</b></p><ol>{steps}</ol>'
                       f'<p><b>Answer: {e(str(s["answer"]))}</b></p>{diagram(s.get("diagram"))}</div>')
        elif kind == "tip":
            out.append(f'<div class="box"><p><b>Tip.</b> {" ".join(e(p) for p in ([text] if isinstance(text, str) else text))}</p></div>')
    out.append('<h2>Practise it</h2><p>Answer questions on this topic in Learn, or run through the right doors in Door runner. '
               f'Choose Year {year} and pick “{e(d["title"])}”.</p><p><a class="go" href="/learn/">Practise in Learn</a></p>')
    links = (f'<a href="{prev[1]}">Previous: {e(prev[0])}</a>' if prev else "<span></span>") + (f'<a href="{nxt[1]}">Next: {e(nxt[0])}</a>' if nxt else "")
    out.append(f'<p class="next">{links}</p>')
    return "\n".join(out)


def read_lessons(content):
    """{(subject, year): [lesson, ...]} in the order of topics.yaml (the packs' own order when a topic is not listed)."""
    order = {}
    topics = content / "topics.yaml"
    if topics.exists():
        for i, m in enumerate(re.finditer(r"^[ \t]+([a-z0-9_]+):[ \t]*\S", topics.read_text(encoding="utf-8"), re.M)):
            order.setdefault(m.group(1), i)
    groups = {}
    for f in sorted((content / "packs").glob("*/*.lesson.json")):
        d = json.loads(f.read_text(encoding="utf-8"))
        m = re.match(r"([a-z]+)_(\d+)_(.+)$", d["pack"])
        if d.get("hidden") or not m or m.group(1) not in SUBJECTS:
            continue
        groups.setdefault((m.group(1), int(m.group(2))), []).append((order.get(m.group(3), 10**6), d["pack"], d))
    return {k: [d for _, _, d in sorted(v, key=lambda t: t[:2])] for k, v in sorted(groups.items(), key=lambda kv: (kv[0][1], kv[0][0]))}


# ---- fixed pages ----
HOW = """<h1>How to play</h1>
<p class="lead">Two ways to practise, both free and both in your browser. There is nothing to install and no account.</p>
<h2>Learn</h2>
<p>Learn is the quiet way to practise. Pick your year and an activity, read the short lesson if you want it, then answer the questions one by one.
After each answer you see whether it was right, and often why.</p>
<ul><li>Take your time. There is no rush to answer.</li><li>Read every answer before you choose.</li><li>Play the same activity again to get better at it.</li></ul>
<p><a class="go" href="/learn/">Open Learn</a></p>
<h2>Door runner</h2>
<p>Cubo the number cube runs down a corridor towards a row of doors. Each door shows an answer. Read the question, steer to the lane with the right
answer and run through the door. On a computer, use the arrow keys; on a phone, hold it upright and use your finger.</p>
<ul><li>Read every door before you choose.</li><li>Take a moment if the question is tricky. You can pause at any time.</li>
<li>Get a difficulty done with 8 right answers out of any 10 in a row.</li><li>Two players can take turns on one device when an activity is chosen.</li></ul>
<p><a class="go" href="/door-runner/">Play Door runner</a></p>
<h2>Easy, medium and hard</h2>
<p>Every activity has up to three difficulties. When you complete one, the next one opens up as the natural next step. If you leave the activity on
Auto select, the game works through the activities of your year for you. If you already know an activity, you can mark it and skip it, and change your mind later.</p>
<h2>Your progress</h2>
<p>Stars and results are kept in your own browser. <a href="/trail.html">My stars</a> shows what you have completed, and the
<a href="/report.html">Report</a> shows your answers and active time, which is handy for a parent or teacher. Clearing your browser data clears them.</p>"""

ABOUT = """<h1>About Active Mind Craft</h1>
<p class="lead">Active Mind Craft makes free learning games for school students, with a focus on Year 7 and Year 8 maths.</p>
<h2>Why games</h2>
<p>Practice works best when you want to do one more round. Our games put real questions at the centre: you move forward by working out the answer,
not by tapping quickly.</p>
<h2>What is here</h2>
<ul><li><a href="/lessons/">Lessons</a> with short explanations and worked examples, step by step.</li>
<li><a href="/learn/">Learn</a>, for answering questions at your own pace.</li>
<li><a href="/door-runner/">Door runner</a>, where every door is an answer.</li>
<li><a href="/trail.html">My stars</a> and a <a href="/report.html">Report</a> that show how practice is going.</li></ul>
<h2>What we care about</h2>
<ul><li>No account and no names. Progress stays in your browser.</li><li>No chat and no messages from strangers.</li>
<li>Nothing to buy on this website.</li><li>Plain words, clear steps and time to think.</li></ul>
<p>Found a mistake in a question or a lesson? Please <a href="/contact/">tell us</a> and we will fix it.</p>"""

CONTACT = f"""<h1>Contact us</h1>
<p class="lead">Email <a href="mailto:{EMAIL}">{EMAIL}</a>.</p>
<h2>Reporting a mistake</h2>
<p>Tell us the game or lesson, the year, and the question as it appeared. A screenshot helps.</p>
<h2>Parents, carers and teachers</h2>
<p>We are happy to answer questions about the games, the lessons, <a href="/privacy/">privacy</a> or an advertisement you think should not be on a site for students.</p>
<h2>Students</h2>
<p>If you are under 15, please ask a parent, carer or teacher to write to us. Do not send us your full name, school, address or phone number.</p>"""

PRIVACY = f"""<h1>Privacy</h1>
<p class="lead">This page is about the website activemindcraft.com. Last updated {UPDATED}.</p>
<div class="box"><p><b>In short.</b> There is no account and we do not ask for your name. Your progress stays in your own browser.
If we show advertisements, they are set for children and are not based on who you are or what you do online.</p></div>
<h2>What stays on your device</h2>
<p>The games save your school year, progress, stars, answers, active time and settings in your browser. We cannot see them. A small cookie called
<code>amc_year</code> remembers the school year you chose (a number from 0 to 12), so that the site opens the right version of a game; the browser sends it to our
website with each page. Clear your browser data for this site to remove all of it.</p>
<h2>What our website receives</h2>
<p>As with any website, your browser sends its internet address (IP address) and basic details such as the browser type when it asks for a page.
We use this only to deliver the site and keep it working. We use no analytics service.</p>
<h2>Advertising</h2>
<p>We may show advertisements from Google AdSense to keep the site free. Because our visitors are students:</p>
<ul><li>every advertisement is requested with Google’s child setting, which turns off personalised advertising and remarketing and limits the kinds of products shown;</li>
<li>advertisements are labelled, and never appear during a round, a question or a lesson;</li>
<li>we do not give Google a name, a school year, answers or progress.</li></ul>
<p>When an advertisement is shown, third parties, including Google, may place and read cookies in your browser, or use web beacons and your IP address, to deliver
the advertisement, limit how often it appears, measure it and prevent fraud. Read
<a href="https://policies.google.com/technologies/partner-sites" rel="noopener">how Google uses information from sites that use its services</a>.
Personalised advertising can also be turned off in <a href="https://www.google.com/settings/ads" rel="noopener">Google’s ad settings</a>.</p>
<h2>Children and parents</h2>
<p>This site is made for school students, including children under 13. We do not knowingly collect a child’s name or contact details. If you think a child has sent us
personal information, or you want to ask about, see or delete information, email <a href="mailto:{EMAIL}">{EMAIL}</a>.</p>
<h2>If you email us</h2>
<p>We use your email address and message only to answer you.</p>
<h2>Changes</h2>
<p>If this page changes, the date at the top changes with it.</p>"""

FIXED = [
    ("how-to-play", "How to play", "How to play Learn and Door runner, how the difficulties work, and where your progress is kept.", HOW),
    ("about", "About", "Active Mind Craft makes free learning games for school students, with a focus on Year 7 and Year 8 maths.", ABOUT),
    ("contact", "Contact", "How to contact Active Mind Craft, report a mistake or ask about privacy.", CONTACT),
    ("privacy", "Privacy", "What activemindcraft.com stores, what it does not, and how advertising is set for children.", PRIVACY),
]


def home_body(groups):
    cards, featured, topics = [], [], []
    for (subject, year), (lessons, links) in groups.items():
        base = f"/lessons/{subject}-year-{year}/"
        first = links[0][1]
        cards.append(f'<div class="box"><h3>Year {year} {SUBJECTS[subject].lower()}</h3><p>{len(lessons)} lessons with worked examples.</p>'
                     f'<p><a href="{base}">See the lessons</a> · <a href="{first}">Start with the first</a></p></div>')
        for d, (t, h) in list(zip(lessons, links))[:3]:
            text = next((s.get("text") for s in d["sections"] if s["type"] == "explain" and s.get("text")), "")
            line = text if isinstance(text, str) else text[0]
            featured.append(f'<div class="box"><h3><a href="{h}">{e(t)}</a></h3><p><b>Year {year}.</b> {e(line)}</p></div>')
        topics.append(f'<h3>Year {year} {SUBJECTS[subject].lower()}</h3><p>' + " · ".join(f'<a href="{h}">{e(t)}</a>' for t, h in links) + "</p>")
    years = " and ".join(str(y) for _, y in groups)
    return "\n".join([
        f'<div class="hero"><h1>Free maths practice for Year {years}</h1>',
        '<p class="lead">Read a short lesson, practise with questions that tell you straight away whether you were right, and collect stars. '
        'No account, no names, and your progress stays in your browser.</p>',
        '<p><a class="go" href="/learn/">Start learning</a></p></div>',
        "<h2>Pick your year</h2>", '<div class="cards">' + "".join(cards) + "</div>",
        "<h2>How it works</h2>", '<div class="cards">',
        '<div class="box"><h3>1. Read a short lesson</h3><p>A few minutes of plain explanation and examples worked step by step.</p></div>',
        '<div class="box"><h3>2. Practise</h3><p>Answer questions on the same topic, at easy, medium and then hard.</p></div>',
        '<div class="box"><h3>3. Earn stars</h3><p>Get 8 right out of 10 to complete a difficulty, and see how you are going.</p></div></div>',
        '<p><a href="/how-to-play/">More about how it works</a></p>',
        "<h2>Featured lessons</h2>", '<div class="cards">' + "".join(featured) + "</div>",
        "<h2>Topics covered</h2>", *topics,
        "<h2>For parents and teachers</h2>",
        '<p>The <a href="/report.html">Report</a> shows the answers given, what has been completed and the active time on this device. '
        'There are no accounts, no chat and nothing to buy. If advertisements are shown, they are set for children and are not personalised, '
        'and none appear during a question or a round. Read the <a href="/privacy/">privacy page</a> or <a href="/contact/">contact us</a>.</p>',
    ])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--content", required=True, type=Path)
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--site", default="https://activemindcraft.com")
    a = ap.parse_args()
    paths = []

    def put(path, title, desc, body, **kw):
        f = a.out / path.strip("/") / "index.html"
        f.parent.mkdir(parents=True, exist_ok=True)
        f.write_text(page(title, desc, path, body, site=a.site, **kw), encoding="utf-8")
        paths.append(path)

    shutil.rmtree(a.out / "lessons", ignore_errors=True)
    groups = read_lessons(a.content)
    if not groups:
        sys.exit(f"no lessons under {a.content}/packs")
    index = ['<h1>Lessons</h1><p class="lead">Short maths lessons with worked examples. Read one in a few minutes, then practise it in a game.</p>']
    linked = {}
    for (subject, year), lessons in groups.items():
        base = f"/lessons/{subject}-year-{year}/"
        seen, links = {}, []
        for d in lessons:
            s = slugify(d["title"])
            seen[s] = seen.get(s, 0) + 1
            links.append((d["title"], f"{base}{s if seen[s] == 1 else f'{s}-{seen[s]}'}/"))
        linked[(subject, year)] = (lessons, links)
        for i, d in enumerate(lessons):
            put(links[i][1], f'{d["title"]}: Year {year} {SUBJECTS[subject]}', d["summary"],
                lesson_body(d, year, subject, links[i - 1] if i else None, links[i + 1] if i + 1 < len(links) else None))
        items = "".join(f'<li><a href="{h}">{e(t)}</a>. {e(d["summary"])}</li>' for (t, h), d in zip(links, lessons))
        index.append(f"<h2>Year {year} {SUBJECTS[subject]}</h2><ul>{items}</ul>")
        put(base, f"Year {year} {SUBJECTS[subject]} lessons", f"Year {year} {SUBJECTS[subject].lower()} lessons with worked examples.",
            f'<h1>Year {year} {SUBJECTS[subject]} lessons</h1><ul>{items}</ul>')
    put("/lessons/", "Lessons", "Free Year 7 and Year 8 maths lessons with clear explanations and worked examples.", "\n".join(index))
    for slug, title, desc, body in FIXED:
        put(f"/{slug}/", title, desc, body)
    put("/", "Home", "Free maths lessons and practice for Year 7 and 8 students, with worked examples and no account.", home_body(linked),
        full_title=f"{BRAND}: free maths lessons and practice", banner=BANNER)

    (a.out / "go").mkdir(parents=True, exist_ok=True)
    (a.out / "go/index.html").write_text((SITE / "index.html").read_text(encoding="utf-8"), encoding="utf-8")
    sm = a.out / "sitemap.xml"
    if sm.exists():
        t = sm.read_text(encoding="utf-8")
        new = "".join(f"  <url><loc>{a.site}{p}</loc></url>\n" for p in sorted(paths) if f"<loc>{a.site}{p}</loc>" not in t)
        sm.write_text(t.replace("</urlset>", new + "</urlset>"), encoding="utf-8")
    print(f"site pages: {len(paths)} pages, {sum(map(len, groups.values()))} lessons")


if __name__ == "__main__":
    main()
