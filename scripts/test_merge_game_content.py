#!/usr/bin/env python3
"""Tests for merge_game_content.py: a *.lesson.json is never read as a pack, and a lesson is attached to its pack.

    python3 scripts/test_merge_game_content.py
"""
import json, subprocess, sys, tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
TOPICS = "maths:\n  7:\n    fractions_ratios: Fractions and ratios\n"


def write(p, text):
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text if isinstance(text, str) else json.dumps(text), encoding="utf-8")


def run(app, gc):
    return subprocess.run([sys.executable, str(HERE / "merge_game_content.py"), str(app), str(gc)], capture_output=True, text=True)


def make(tmp, hidden=False, with_pack_in_app=False):
    app, gc = tmp / "app", tmp / "gc"
    write(app / "assets/content/index.json", {"packs": []})
    write(app / "assets/content/topics.yaml", "")
    write(gc / "topics.yaml", TOPICS)
    pack = {"id": "maths_7_fractions_ratios", "version": 1, "subject": "maths", "year": 7, "topic": "fractions_ratios",
            "title": "Fractions", "product_id": None, "items": [{"id": "a"}]}
    write(gc / "packs/maths_7_fractions_ratios/maths_7_fractions_ratios.json", pack)
    lesson = {"id": "maths_7_fractions_ratios.lesson", "pack": "maths_7_fractions_ratios", "version": 1, "title": "x"}
    if hidden:
        lesson["hidden"] = True
    write(gc / "packs/maths_7_fractions_ratios/maths_7_fractions_ratios.lesson.json", lesson)
    # a lesson whose pack is not in the build
    write(gc / "packs/other/other.lesson.json", {"id": "other.lesson", "pack": "other", "version": 1})
    return app, gc


def main():
    with tempfile.TemporaryDirectory() as t:
        app, gc = make(Path(t))
        r = run(app, gc)
        assert r.returncode == 0, r.stderr + r.stdout
        index = json.loads((app / "assets/content/index.json").read_text())
        ids = [p["id"] for p in index["packs"]]
        assert ids == ["maths_7_fractions_ratios"], ids  # the lesson was not read as a pack
        lesson = index["packs"][0]["lesson"]
        f = app / "assets/content" / lesson["path"]
        assert lesson["path"] == "packs/maths_7_fractions_ratios.lesson.json" and f.exists()
        import hashlib
        assert hashlib.sha256(f.read_bytes()).hexdigest() == lesson["sha256"] and lesson["size"] == f.stat().st_size
        assert not (app / "assets/content/packs/other.lesson.json").exists()
        assert "1 lessons" in r.stdout, r.stdout
    with tempfile.TemporaryDirectory() as t:
        app, gc = make(Path(t), hidden=True)
        assert run(app, gc).returncode == 0
        index = json.loads((app / "assets/content/index.json").read_text())
        assert "lesson" not in index["packs"][0], "a hidden lesson is left out"
    # the game-content order wins over the app's own order; app-only topics follow
    with tempfile.TemporaryDirectory() as t:
        app, gc = make(Path(t))
        write(app / "assets/content/topics.yaml", "maths:\n  7:\n    zz_app: Z\n    b_two: B\n")
        write(gc / "topics.yaml", "maths:\n  7:\n    fractions_ratios: F\n    b_two: B\n")
        assert run(app, gc).returncode == 0
        txt = (app / "assets/content/topics.yaml").read_text()
        assert txt.index("fractions_ratios") < txt.index("b_two") < txt.index("zz_app"), txt
    print("ok: lesson files are skipped as packs and attached to their pack")


main()
