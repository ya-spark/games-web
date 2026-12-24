#!/usr/bin/env python3
"""python3 scripts/test_site_pages.py: the readable pages, closed and open, and no private hierarchy wording."""
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import site_pages as sp  # noqa: E402

LESSON = {"id": "x", "pack": "maths_7_act_0002", "title": "Adding & taking away", "summary": "Sums <fast>.", "sections": [
    {"type": "explain", "heading": "Idea", "text": ["Add."], "keyTerms": [{"term": "sum", "meaning": "total"}],
     "diagram": {"kind": "number_line", "data": {"min": 0, "max": 10, "step": 1, "points": [3]}, "alt": "A line."}},
    {"type": "example", "heading": "One", "problem": "1 + 2?", "steps": [{"text": "Count."}], "answer": "3"},
    {"type": "tip", "text": "Check."}, {"type": "try", "text": "Go", "count": 5}]}


def build(tmp):
    c, out = tmp / "content", tmp / "out"
    for n, title in (("0002", LESSON["title"]), ("0001", "Place value")):
        d = c / f"packs/maths_7_act_{n}"
        d.mkdir(parents=True, exist_ok=True)
        (d / f"maths_7_act_{n}.lesson.json").write_text(json.dumps({**LESSON, "pack": f"maths_7_act_{n}", "title": title}))
    (c / "topics.yaml").write_text("maths:\n  7:\n    act_0001: Place value\n    act_0002: Adding\n")
    out.mkdir(exist_ok=True)
    (out / "sitemap.xml").write_text("<urlset>\n</urlset>\n")
    sys.argv = ["x", "--content", str(c), "--out", str(out)]
    sp.main()
    return out


with tempfile.TemporaryDirectory() as t:
    out = build(Path(t))
    p = (out / "lessons/maths-year-7/adding-taking-away/index.html").read_text()
    assert "Adding &amp; taking away" in p and "Sums &lt;fast&gt;." in p and "<svg" in p and "Answer: 3" in p
    assert "Previous: Place value" in p, "order of topics.yaml"
    home = (out / "index.html").read_text()
    assert sp.BANNER in home and 'content="index, follow"' in home and "google-adsense-account" in home
    assert "door-runner" not in home and 'href="/go/"' not in home, "no games on the home page"
    assert '<link rel="canonical" href="https://activemindcraft.com/">' in home
    assert "Featured lessons" not in home and "Topics covered" not in home
    for d in ("about", "contact", "privacy", "how-to-play", "lessons/maths-year-7"):
        assert (out / d / "index.html").exists(), d
    assert 'content="noindex"' in (out / "go/index.html").read_text()
    sm = (out / "sitemap.xml").read_text()
    for u in ("/", "/lessons/", "/privacy/", "/lessons/maths-year-7/place-value/"):
        assert f"<loc>https://activemindcraft.com{u}</loc>" in sm, u
# the owner's rule: strand, outcome and curriculum are never shown
assert not re.search(r"strand|outcome|curriculum|syllabus", sp.HOW + sp.ABOUT + sp.CONTACT + sp.PRIVACY, re.I)
print("site pages ok")
