#!/usr/bin/env python3
"""Build catalog.json, routes.json, sitemap.xml and robots.txt for the site from the app checkouts and games.yaml.

    python3 scripts/make_catalog.py --apps <dir with the app checkouts> --out <catalog.json> [--dist <dir>]

games.yaml lists BUILDS (internal ids y0, y7, y11, p1, p2); the public unit is the GAME and its address (W8, owner 2026-12-16):
- `games`: one entry per playable game, merged over the builds that hold it. `slug` is the public address
  (`memory-match`, `sudoku`: the game id with `_` -> `-`), `link` is `/<address>/#/play/<id>` (learning game) or
  `/<address>/#/game/<id>` (puzzle). No build name or "from" label is written.
  * puzzle builds (family mind): one entry per game in lib/ui/game_registry.dart (kind "mind").
  * learning builds (family craft): one entry per free minigame (not coin-locked, Game mode) in
    <dist>/<build>/minigames.json (kind "craft"); `minYear`/`maxYear` span the builds that hold the game and `playable`
    (B-13: the topic keys the game has enough questions for, by year) is merged over them.
- `craft`: the year bands of the learning builds ({"slug": "y0", minYear, maxYear}); `builds`: every live build id.
- `years`: for every year with free content, the topics in teaching order, merged over all learning builds.
- routes.json (next to catalog.json): what the server needs: builds with bands, the legacy addresses, every game address
  with its build list, ids that were renamed. sitemap.xml lists /learn/ and the QUALIFIED games only (hidden games keep working by their address); robots.txt points to it
  and disallows /go/ (the games list, noindex while the site is under development; the root is a noindex placeholder).
- Qualification (game-factory `registry/qualification.yaml`, the pinned factory checkout next to games-web, or `--qualification`):
  every game card gets `state` = the game's overall state (`not_yet`, `testing` or `qualified`; the weakest over its question
  types). A catalog game that matches no factory game (by id or by QUAL_ALIASES) is `not_yet` and listed on stderr. The state
  is data; the pages decide what a player sees (site/visibility.js: players see qualified only; `?show=` is for developers).
- Fails when two games get the same address or one is a reserved word. Nothing here needs a network.
"""
import argparse
import json
import re
import sys
from datetime import datetime, timezone
from pathlib import Path


def read_games(path):
    games, cur = [], None
    for line in Path(path).read_text().splitlines():
        m = re.match(r"\s*-\s+slug:\s*(\S+)", line)
        if m:
            cur = {"slug": m.group(1)}
            games.append(cur)
            continue
        m = re.match(r"\s+(live|title|app|family|legacy):\s*(.+?)\s*$", line)
        if m and cur is not None:
            v = m.group(2).strip().strip('"')
            cur[m.group(1)] = (v == "true") if m.group(1) == "live" else v
    return games


def read_topics(topics_yaml):
    """{(subject, year): [(topic id, display name)]} from assets/content/topics.yaml (indent based, no yaml lib)."""
    order, subject, year = {}, None, None
    if not topics_yaml.exists():
        return order
    for raw in topics_yaml.read_text().splitlines():
        line = raw.split("#", 1)[0].rstrip()
        if not line.strip():
            continue
        indent = len(line) - len(line.lstrip())
        key, _, name = line.strip().partition(":")
        key = key.strip()
        if indent == 0:
            subject, year = key, None
        elif indent == 2 and key.isdigit():
            year = int(key)
            order.setdefault((subject, year), [])
        elif indent == 4 and subject is not None and year is not None:
            order[(subject, year)].append((key, name.strip().strip('"\'')))
    return order


def free_packs(app_dir):
    index = json.loads((app_dir / "assets/content/index.json").read_text())
    return [p for p in index.get("packs", []) if not p.get("product_id") and p.get("status", "live") == "live"]


def read_outcomes(hierarchy_yaml):
    """{(subject, year, topic key): (outcome name, outcome position)} from game-content hierarchy.yaml (indent based, no yaml lib).
    Only the outcome NAME and its order ship (for the /report page's headings, owner 21 Dec 2026); ids, strands and codes never do.
    A topic key is the activity id, or its legacy_key for an old live activity."""
    if hierarchy_yaml is None or not hierarchy_yaml.exists():
        return {}
    names, legacy, out = {}, {}, {}
    section, act, subject, year, outcome, pos = None, None, None, None, None, 0
    for raw in hierarchy_yaml.read_text().splitlines():
        line = raw.split(" #", 1)[0].rstrip() if not raw.lstrip().startswith("#") else ""
        if not line.strip():
            continue
        indent = len(line) - len(line.lstrip())
        text = line.strip()
        if indent == 0:
            section = text.rstrip(":")
            continue
        if section == "outcomes" and indent == 2:
            m = re.match(r'(out_\d+):\s*\{.*?name:\s*"([^"]*)"', text)
            if m:
                names[m.group(1)] = m.group(2)
        elif section == "activities":
            if indent == 2:
                act = text.rstrip(":")
            elif indent == 4 and act:
                m = re.match(r"legacy_key:\s*\"?([a-z0-9_]+)\"?", text)
                if m:
                    legacy[act] = m.group(1)
        elif section == "order":
            if indent == 2:
                subject, year = text.rstrip(":"), None
            elif indent == 6 and text.rstrip(":").isdigit():
                year, pos = int(text.rstrip(":")), 0
            elif year is not None and text.startswith("- outcome:"):
                outcome, pos = text.split(":", 1)[1].strip(), pos + 1
            elif year is not None and outcome and text.startswith("activities:"):
                for a in re.findall(r"act_\d+", text):
                    if outcome in names:
                        out[(subject, year, legacy.get(a, a))] = (names[outcome], pos)
    return out


def year_topics(app_dirs, gc_dir=None):
    """{year: [topic entries]} for every (subject, year, topic) with a free pack in any Craft app."""
    have, names, order = set(), {}, {}
    for d in app_dirs:
        for p in free_packs(d):
            have.add((p["subject"], p["year"], p["topic"]))
        for (subj, yr), lst in read_topics(d / "assets/content/topics.yaml").items():
            order.setdefault((subj, yr), [])
            for tid, name in lst:
                if tid not in [t for t, _ in order[(subj, yr)]]:
                    order[(subj, yr)].append((tid, name))
                names[(subj, yr, tid)] = name
    # game-content (merged into every Craft build, see merge_game_content.py): its live free packs count, and its topic
    # order and display names win over the older app files; app-only topics follow.
    if gc_dir is not None and (gc_dir / "topics.yaml").exists():
        for f in sorted((gc_dir / "packs").glob("*/*.json")):
            if f.name.endswith(".lesson.json"):
                continue
            d = json.loads(f.read_text())
            if not d.get("product_id") and d.get("status", "live") == "live":
                have.add((d["subject"], d["year"], d["topic"]))
        for (subj, yr), lst in read_topics(gc_dir / "topics.yaml").items():
            cur = order.setdefault((subj, yr), [])
            first = [t for t, _ in lst]
            ids = {t for t, _ in cur}
            cur.extend((t, n) for t, n in lst if t not in ids)
            cur.sort(key=lambda e: first.index(e[0]) if e[0] in first else len(first))
            gnames = dict(lst)
            cur[:] = [(t, gnames.get(t, n)) for t, n in cur]
            for t, n in cur:
                names[(subj, yr, t)] = n
    # B-13: a pack topic that topics.yaml does not name is still played (the game lists it after the named ones, by id,
    # like the web shell does); list it here too so "Topic N of M" and the topic list agree with the game.
    for (sj, yr, tid) in sorted(have):
        order.setdefault((sj, yr), [])
        if tid not in [t for t, _ in order[(sj, yr)]]:
            order[(sj, yr)].append((tid, ""))
    outcomes = read_outcomes(gc_dir / "hierarchy.yaml" if gc_dir is not None else None)
    out = {}
    for subj in ("maths", "english"):
        for (sj, yr), lst in sorted(order.items(), key=lambda kv: kv[0][1]):
            if sj != subj:
                continue
            for tid, name in lst:
                if (sj, yr, tid) in have:
                    entry = {
                        "key": f"{sj}/{yr}/{tid}", "subject": sj, "topic": tid,
                        "title": name or tid.replace("_", " ").capitalize(),
                    }
                    if (sj, yr, tid) in outcomes:
                        entry["outcome"], entry["outcomeOrder"] = outcomes[(sj, yr, tid)]
                    out.setdefault(yr, []).append(entry)
    # subjects other than maths and english (none today)
    for (sj, yr, tid) in sorted(have):
        if sj in ("maths", "english"):
            continue
        out.setdefault(yr, []).append({"key": f"{sj}/{yr}/{tid}", "subject": sj, "topic": tid,
                                       "title": names.get((sj, yr, tid)) or tid.replace("_", " ").capitalize()})
    return {str(y): out[y] for y in sorted(out)}


RESERVED = {"ads.txt", "robots.txt", "sitemap.xml", "catalog.json", "routes.json", "trail", "trail.html", "report", "report.html", "learn", "_site", "_b",
            "index.html", "build-info.json", "favicon.ico", "games", "go"}
# Ids that were renamed (kept in step with renamedGameIds in overlay/common/lib/web_product/web_state_model.dart).
RENAMED = {"equation_builder": "bridge_builder", "true_false": "judge_bot"}
SITE = "https://activemindcraft.com"
# App-side game ids that differ from the factory game id (the apps pin an older factory; see patch_renamed_games.py).
QUAL_ALIASES = {"equation_builder": "bridge_builder", "true_false": "judge_bot", "series_builder": "domino_chain",
                "snake": "parcel_train", "runner": "wind_up_dash", "bricks": "brick_breaker", "stack": "stack_tower"}
QUAL_STATES = ["not_yet", "testing", "qualified"]  # weakest first
QUAL_TYPE_RE = re.compile(r"^      (\w+): \{set: (\w+), state: (\w+),")


def read_qualification(path):
    """{factory game id: overall state} from registry/qualification.yaml (the weakest state over the game's types).
    No file = {} (every game then reads not_yet)."""
    path = Path(path)
    if not path.is_file():
        return {}
    states, cur = {}, None
    for line in path.read_text().splitlines():
        m = re.match(r"^  (\w+):\s*$", line)
        if m:
            cur = m.group(1)
            states[cur] = []
            continue
        m = QUAL_TYPE_RE.match(line)
        if m and cur is not None and m.group(3) in QUAL_STATES:
            states[cur].append(m.group(3))
    return {g: min(v, key=QUAL_STATES.index) if v else "not_yet" for g, v in states.items()}


def qualification_state(game_id, quals):
    """(state, matched). An id that matches no factory game is not_yet and not matched."""
    gid = QUAL_ALIASES.get(game_id, game_id)
    if gid in quals:
        return quals[gid], True
    return "not_yet", False


def address_of(game_id):
    return game_id.replace("_", "-")


def mind_games(game, app_dir):
    text = (app_dir / "lib/ui/game_registry.dart").read_text()
    games = []
    for m in re.finditer(r"MiniGame\(\s*id:\s*'([^']+)',\s*title:\s*'([^']+)'", text):
        gid, title = m.group(1), m.group(2)
        games.append({"kind": "mind", "build": game["slug"], "gameId": gid, "title": title, "art": gid})
    return games


def craft_years(app_dir):
    ys = [p["year"] for p in free_packs(app_dir)]
    return (min(ys), max(ys)) if ys else (0, 12)


def craft_games(game, app_dir, dist=None):
    mini_file = Path(dist) / game["slug"] / "minigames.json" if dist else None
    if not (mini_file and mini_file.exists()):
        return []
    games = []
    for g in json.loads(mini_file.read_text()).get("games", []):
        if g["id"] == "quick_quiz" or (g.get("access") == "coins" and g["id"] != "tug_of_war") or "game" not in g.get("modes", []):
            continue
        entry = {"kind": "craft", "build": game["slug"], "gameId": g["id"], "title": g["title"], "art": g["id"]}
        # B-13: {"<year>": ["maths/3/money", ...]} = the topics this game has enough questions for.
        if isinstance(g.get("playable"), dict):
            entry["playable"] = {y: t for y, t in g["playable"].items() if t}
        games.append(entry)
    return games


def merge_games(rows, bands):
    """One entry per game id over all builds: min/max year of the builds that hold it, playable merged, builds listed."""
    by, order = {}, []
    for r in rows:
        key = (r["kind"], r["gameId"])
        if key not in by:
            by[key] = {"kind": r["kind"], "gameId": r["gameId"], "title": r["title"], "art": r["art"], "builds": []}
            order.append(key)
        e = by[key]
        e["builds"].append(r["build"])
        if r["kind"] == "craft" and "playable" in r:
            pl = e.setdefault("playable", {})
            for y, topics in r["playable"].items():
                pl[y] = sorted(set(pl.get(y, [])) | set(topics))
    out = []
    for key in order:
        e = by[key]
        if e["kind"] == "craft":
            e["minYear"] = min(bands[b][0] for b in e["builds"])
            e["maxYear"] = max(bands[b][1] for b in e["builds"])
        out.append(e)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--apps", required=True, help="folder with the app checkouts, named like the repos")
    ap.add_argument("--games", default=str(Path(__file__).resolve().parent.parent / "games.yaml"))
    ap.add_argument("--dist", help="folder with the built games (<build>/minigames.json), for the learning game cards")
    ap.add_argument("--qualification", default=str(Path(__file__).resolve().parent.parent.parent / "game-factory/registry/qualification.yaml"),
                    help="game-factory registry/qualification.yaml (default: the game-factory checkout next to games-web)")
    ap.add_argument("--game-content", default=str(Path(__file__).resolve().parent.parent.parent / "game-content"),
                    help="game-content checkout: its topics and packs are merged into every Craft build, so the catalog lists them too")
    ap.add_argument("--out", required=True)
    ap.add_argument("--site", default=SITE, help="public origin, for sitemap.xml")
    a = ap.parse_args()
    builds, rows, bands, craft, craft_dirs, legacy, families = [], [], {}, [], [], {}, {}
    for g in read_games(a.games):
        if not g.get("live"):
            continue
        app_dir = Path(a.apps) / g["app"].split("/", 1)[1]
        if not app_dir.is_dir():
            sys.exit(f"no checkout for {g['slug']} at {app_dir}")
        builds.append(g["slug"])
        families[g["slug"]] = g.get("family")
        if g.get("legacy"):
            legacy[g["legacy"]] = g["slug"]
        if g.get("family") == "mind":
            rows += mind_games(g, app_dir)
        else:
            lo, hi = craft_years(app_dir)
            bands[g["slug"]] = (lo, hi)
            craft.append({"slug": g["slug"], "minYear": lo, "maxYear": hi})
            craft_dirs.append(app_dir)
            rows += craft_games(g, app_dir, a.dist)
    merged = merge_games(rows, bands)
    quals = read_qualification(a.qualification)
    if not quals:
        print(f"warning: no qualification data at {a.qualification}: every game is not_yet", file=sys.stderr)
    unmatched = []
    games, routes, seen = [], {}, {}
    for e in merged:
        addr = address_of(e["gameId"])
        if addr in RESERVED:
            sys.exit(f"address {addr!r} (game {e['gameId']}) is a reserved word")
        if addr in seen:
            sys.exit(f"two games get the address {addr!r}: {seen[addr]} and {e['gameId']}")
        seen[addr] = e["gameId"]
        if e["kind"] == "craft":
            link, route = f"/{addr}/#/play/{e['gameId']}", f"/play/{e['gameId']}"
        else:
            link, route = f"/{addr}/#/game/{e['gameId']}", f"/game/{e['gameId']}"
        card = {"kind": e["kind"], "slug": addr, "gameId": e["gameId"], "title": e["title"], "art": e["art"], "link": link}
        for k in ("minYear", "maxYear", "playable"):
            if k in e:
                card[k] = e[k]
        card["state"], matched = qualification_state(e["gameId"], quals)
        if quals and not matched:
            unmatched.append(e["gameId"])
        games.append(card)
        routes[addr] = {"kind": e["kind"], "title": e["title"], "gameId": e["gameId"], "route": route, "builds": e["builds"]}
    craft_ids = [b["slug"] for b in craft]
    if craft_ids:
        routes["learn"] = {"kind": "learn", "title": "Learn", "gameId": "quick_quiz", "route": "/learn", "builds": craft_ids}
    now = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    out = {"format": 3, "generatedAt": now, "builds": builds, "craft": craft,
           "years": year_topics(craft_dirs, Path(a.game_content) if Path(a.game_content, "topics.yaml").exists() else None), "games": games}
    outp = Path(a.out)
    outp.parent.mkdir(parents=True, exist_ok=True)
    outp.write_text(json.dumps(out, indent=1) + "\n")
    route_doc = {
        "format": 1, "generatedAt": now,
        "builds": {b: {"family": families[b], **({"minYear": bands[b][0], "maxYear": bands[b][1]} if b in bands else {})} for b in builds},
        "legacy": legacy, "renamed": RENAMED, "games": routes,
    }
    (outp.parent / "routes.json").write_text(json.dumps(route_doc, indent=1) + "\n")
    # Players see only qualified games (owner, 2026-12-19): the sitemap lists /learn/ and qualified games only. The root (an
    # "under development" placeholder) and the games list /go/ are noindex and left out (owner, 2026-12-21).
    # A hidden game's build and address keep working; routes.json still has every game.
    listed = {c["slug"] for c in games if c["state"] == "qualified"}
    urls = [f"{a.site}/{k}/" for k in sorted(routes, key=lambda k: (k != "learn", k)) if k == "learn" or k in listed]
    (outp.parent / "sitemap.xml").write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
        + "".join(f"  <url><loc>{u}</loc></url>\n" for u in urls) + "</urlset>\n")
    (outp.parent / "robots.txt").write_text(f"User-agent: *\nAllow: /\nDisallow: /go/\n\nSitemap: {a.site}/sitemap.xml\n")
    topics = sum(len(v) for v in out["years"].values())
    if unmatched:
        print(f"qualification: no factory game for {', '.join(unmatched)}: not_yet", file=sys.stderr)
    counts = {k: sum(1 for g in games if g["state"] == k) for k in QUAL_STATES}
    print("qualification: " + ", ".join(f"{v} {k}" for k, v in counts.items()))
    print(f"catalog: {len(games)} games, {len(out['years'])} years, {topics} topics -> {a.out} (+ routes.json, sitemap.xml, robots.txt)")


if __name__ == "__main__":
    main()
