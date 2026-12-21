#!/usr/bin/env python3
"""Tests for make_catalog.py (W8): unique addresses, every game mapped, reserved words refused, no build name in the catalog.

    python3 scripts/test_make_catalog.py
"""
import json, subprocess, sys, tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
YAML = """games:
  - slug: p1
    legacy: ember
    live: true
    app: x/game-mind-1
    family: mind
  - slug: y0
    legacy: scout
    live: true
    app: x/game-craft-a
    family: craft
  - slug: y7
    legacy: ranger
    live: true
    app: x/game-craft-b
    family: craft
"""


def app(root, name, years=None, mind=None):
    d = root / "apps" / name
    (d / "assets/content").mkdir(parents=True)
    (d / "lib/ui").mkdir(parents=True)
    (d / "assets/content/index.json").write_text(json.dumps({"packs": [
        {"subject": "maths", "year": y, "topic": f"t{y}", "status": "live"} for y in (years or [])]}))
    (d / "lib/ui/game_registry.dart").write_text("".join(f"MiniGame(id: '{i}', title: '{t}')," for i, t in (mind or [])))


def minis(root, build, ids):
    f = root / "dist" / build
    f.mkdir(parents=True)
    (f / "minigames.json").write_text(json.dumps({"games": [
        {"id": i, "title": i.title(), "modes": ["game"], "playable": {"3": ["maths/3/t3"]}} for i in ids]}))


QUAL = """games:
  memory_match:
    title: "Memory match"
    types:
      pairs: {set: CS1, state: testing, since: 2026-12-18, evidence: "x"}
  shooter:
    title: "Shooter"
    types:
      multiple_choice: {set: CS2, state: qualified, since: 2026-12-18, evidence: "x"}
      category: {set: CS2, state: testing, since: 2026-12-18, evidence: "x"}
  sudoku:
    types:
      none: {set: none, state: qualified, since: 2026-12-18, evidence: "x"}
"""


def run(root, mind_ids, y0_ids, y7_ids):
    app(root, "game-mind-1", mind=[(i, i) for i in mind_ids])
    app(root, "game-craft-a", years=range(0, 7))
    app(root, "game-craft-b", years=range(7, 11))
    minis(root, "y0", y0_ids)
    minis(root, "y7", y7_ids)
    (root / "games.yaml").write_text(YAML)
    (root / "q.yaml").write_text(QUAL)
    return subprocess.run([sys.executable, str(HERE / "make_catalog.py"), "--apps", str(root / "apps"), "--games", str(root / "games.yaml"),
                           "--dist", str(root / "dist"), "--qualification", str(root / "q.yaml"), "--game-content", str(root / "no-gc"), "--out", str(root / "out/catalog.json")], capture_output=True, text=True)


def main():
    with tempfile.TemporaryDirectory() as t:
        root = Path(t)
        r = run(root, ["sudoku", "block_puzzle"], ["memory_match", "quick_quiz"], ["memory_match", "shooter"])
        assert r.returncode == 0, r.stderr
        cat = json.loads((root / "out/catalog.json").read_text())
        routes = json.loads((root / "out/routes.json").read_text())
        slugs = [g["slug"] for g in cat["games"]]
        assert slugs.count("memory-match") == 1 and "block-puzzle" in slugs and "sudoku" in slugs and "shooter" in slugs, slugs
        assert "quick-quiz" not in slugs
        assert routes["games"]["memory-match"]["builds"] == ["y0", "y7"]
        assert routes["games"]["learn"]["builds"] == ["y0", "y7"]
        assert routes["games"]["shooter"]["builds"] == ["y7"]
        assert routes["games"]["sudoku"]["route"] == "/game/sudoku"
        assert routes["legacy"] == {"ember": "p1", "scout": "y0", "ranger": "y7"}
        st = {g["slug"]: g["state"] for g in cat["games"]}
        assert st["memory-match"] == "testing" and st["shooter"] == "testing" and st["sudoku"] == "qualified", st
        assert st["block-puzzle"] == "not_yet", st  # no factory entry: not_yet, and listed on stderr
        assert "block_puzzle" in r.stderr, r.stderr
        assert cat["games"][0]["link"].startswith("/")
        text = json.dumps(cat) + json.dumps({k: v for k, v in routes.items() if k != "legacy"})
        for w in ("scout", "ranger", "champion", "ember", "presto", "from", "Craft", "Mind "):
            assert w not in text, w
        sm = (root / "out/sitemap.xml").read_text()
        assert "/learn/" in sm and "scout" not in sm
        assert "/sudoku/" in sm and "/memory-match/" not in sm and "/shooter/" not in sm and "/block-puzzle/" not in sm, sm  # qualified only
        assert "memory-match" in routes["games"]  # a hidden game still has its route
        assert "<loc>https://activemindcraft.com/</loc>" not in sm and "/go/" not in sm, sm  # placeholder root and games list: not listed
        rb = (root / "out/robots.txt").read_text()
        assert "Sitemap: https://activemindcraft.com/sitemap.xml" in rb and "Disallow: /go/" in rb, rb
    with tempfile.TemporaryDirectory() as t:
        r = run(Path(t), ["sudoku"], ["sudoku"], [])  # the same id in a puzzle and a learning build
        assert r.returncode != 0 and "two games get the address" in r.stderr, r.stderr
    with tempfile.TemporaryDirectory() as t:
        r = run(Path(t), ["learn"], [], [])
        assert r.returncode != 0 and "reserved" in r.stderr, r.stderr
    with tempfile.TemporaryDirectory() as t:
        r = run(Path(t), ["go"], [], [])  # /go/ is the games list
        assert r.returncode != 0 and "reserved" in r.stderr, r.stderr
    # outcome names for the /report page come from game-content hierarchy.yaml; ids, strands and codes do not ship
    sys.path.insert(0, str(HERE))
    import make_catalog
    with tempfile.TemporaryDirectory() as t:
        h = Path(t) / "hierarchy.yaml"
        h.write_text("""# comment
version: 1
outcomes:
  out_0001: {name: "Whole-number computation", strand: str_001}
  out_0002: {name: "Words", strand: str_007}   # a note
activities:
  act_0001:
    name: "Place value"
    codes: "N01"
  act_0009:
    name: "Spelling"
    legacy: true
    legacy_key: spelling_vocab
order:
  maths:
    strands: [str_001]
    years:
      7:
      - outcome: out_0001   # Whole-number computation
        activities: [act_0001, act_0002]
  english:
    years:
      7:
      - outcome: out_0002
        activities: [act_0009]
""")
        o = make_catalog.read_outcomes(h)
        assert o == {("maths", 7, "act_0001"): ("Whole-number computation", 1), ("maths", 7, "act_0002"): ("Whole-number computation", 1),
                     ("english", 7, "spelling_vocab"): ("Words", 1)}, o
        assert make_catalog.read_outcomes(Path(t) / "missing.yaml") == {} and make_catalog.read_outcomes(None) == {}
    print("test_make_catalog.py: all passed")


main()
