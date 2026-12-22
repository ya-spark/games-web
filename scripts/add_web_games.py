#!/usr/bin/env python3
"""Add the web-only games to ONE TEMPORARY copy of a Craft app (never a checkout).

    python3 scripts/add_web_games.py <app copy>

The apps are paused (owner, 2026-11-22) and are never changed for the web, so a game that is new since the pause is
added at build time: build_game.sh runs this on the copy, after patch_renamed_games.py and before the overlay. For each
game below it adds the git dependency on game-factory (the ref is then moved to factory.ref like every other one), the
import and one RegistryEntry in lib/ui/game_registry.dart. Idempotent: a copy that already lists the game is left alone.
A copy without a Craft registry is left alone too (Mind apps).
"""
import re
import sys
from pathlib import Path

# One entry per web-only game: package, path in game-factory, import, and the registry entry to add.
GAMES = [
    {
        "pkg": "game_exam_desk",
        "path": "games/exam_desk",
        "import": "package:game_exam_desk/exam_desk.dart",
        # Year 7 only for now (owner, 22 Dec 2026: "focus on Year 7").
        "entry": "RegistryEntry(examDeskGame, minYear: 7, maxYear: 7)",
        "art": "site/art/exam_desk.svg",
        "art_id": "exam_desk",
    },
]

REGISTRY = "lib/ui/game_registry.dart"
ART_DATA = "lib/ui/kit/game_art_data.dart"
ROOT = Path(__file__).resolve().parent.parent
TRIPLE = "'" * 3
FACTORY_URL = "https://github.com/ya-spark/game-factory.git"


def add_dependency(pubspec, g):
    s = pubspec.read_text()
    if re.search(r"^  %s:" % re.escape(g["pkg"]), s, re.M):
        return False
    # Take the ref of an existing game-factory dependency (build_game.sh moves them all to factory.ref anyway).
    m = re.search(r"url:\s*https://github\.com/ya-spark/game-factory(?:\.git)?\s*\n(?:\s*path:[^\n]*\n)?\s*ref:\s*([0-9a-f]{40})", s)
    assert m, "no game-factory git dependency in %s" % pubspec
    block = ("  %s:\n    git:\n      url: %s\n      path: %s\n      ref: %s\n" % (g["pkg"], FACTORY_URL, g["path"], m.group(1)))
    deps = re.search(r"^dependencies:\s*\n", s, re.M)
    assert deps, "no dependencies: section in %s" % pubspec
    s = s[: deps.end()] + block + s[deps.end():]
    pubspec.write_text(s)
    return True


def add_entry(registry, g):
    s = registry.read_text()
    if g["import"] in s:
        return False
    imports = list(re.finditer(r"^import '[^']+';\n", s, re.M))
    assert imports, "no imports in %s" % registry
    at = imports[-1].end()
    s = s[:at] + "import '%s';\n" % g["import"] + s[at:]
    m = re.search(r"MiniGameRegistry\(\[\n", s)
    assert m, "no MiniGameRegistry([ in %s" % registry
    end = s.index("]);", m.end())
    s = s[:end] + "  %s,\n" % g["entry"] + s[end:]
    registry.write_text(s)
    return True


def add_art(art_data, g):
    """The menu tile art: the app's gameArtData map holds one SVG per game id."""
    if not art_data.is_file():
        return False
    s = art_data.read_text()
    if "'%s':" % g["art_id"] in s:
        return False
    svg = (ROOT / g["art"]).read_text().strip()
    assert TRIPLE not in svg
    end = s.rindex("};")
    s = s[:end] + "  '%s': r%s%s%s,\n" % (g["art_id"], TRIPLE, svg, TRIPLE) + s[end:]
    art_data.write_text(s)
    return True


def main():
    app = Path(sys.argv[1])
    registry = app / REGISTRY
    if not registry.is_file() or "MiniGameRegistry([" not in registry.read_text() or "RegistryEntry(" not in registry.read_text():
        print("add_web_games: no Craft registry in %s; nothing to add" % app)
        return
    for g in GAMES:
        dep = add_dependency(app / "pubspec.yaml", g)
        reg = add_entry(registry, g)
        art = add_art(app / ART_DATA, g)
        print("add_web_games: %s %s" % (g["pkg"], "added" if (dep or reg or art) else "already there"))


if __name__ == "__main__":
    main()
