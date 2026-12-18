#!/usr/bin/env python3
"""Add the packs that game-content has and an app copy does not (Year 7 maths batches), without touching any app repo.

    python3 scripts/merge_game_content.py <app copy> <game-content checkout>

Run by build_game.sh on the TEMPORARY copy of a Craft app, after merge_craft_content.py. The apps are paused (owner,
2026-11-22), so their assets/content does not get new packs; game-content is the source of truth. For each pack in
<game-content>/packs/*/*.json that is free (no product_id) and not in the copy's index.json: copy the file byte for byte,
append an index entry (sha256, size). Topics the copy lacks are added to topics.yaml, and skills.yaml is replaced by
game-content's (it lists the rungs of every topic). Packs already in the copy are only replaced when game-content has the same id with a different item count (extended).
`packs/<id>/<id>.lesson.json` files are NOT packs (skipped above); a lesson is copied to content/packs/ and its pack's index
entry gets `lesson: {path, sha256, size}` (a lesson with "hidden": true is left out).
Nothing is written into the games-web repo, which is public.
"""
import hashlib
import json
import shutil
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from merge_craft_content import parse_topics, write_topics  # noqa: E402


def attach_lessons(gc, content, index):
    """Copies each `packs/<id>/<id>.lesson.json` (not hidden) to content/packs/ and sets `lesson` on its pack's index entry.
    A lesson whose pack is not in this build is ignored; a lesson that is no longer there is removed from the entry."""
    by_id = {p["id"]: p for p in index["packs"]}
    for p in by_id.values():
        p.pop("lesson", None)
    n = 0
    for f in sorted((gc / "packs").glob("*/*.lesson.json")):
        d = json.loads(f.read_text(encoding="utf-8"))
        entry = by_id.get(d.get("pack"))
        if entry is None or d.get("hidden") is True or f.name != f"{d['pack']}.lesson.json":
            continue
        rel = f"packs/{f.name}"
        dst = content / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(f, dst)
        raw = dst.read_bytes()
        entry["lesson"] = {"path": rel, "sha256": hashlib.sha256(raw).hexdigest(), "size": len(raw)}
        n += 1
    return n


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    app, gc = Path(sys.argv[1]), Path(sys.argv[2])
    content = app / "assets/content"
    if not (gc / "topics.yaml").exists() or not (content / "index.json").exists():
        print(f"merge-gc: no game-content at {gc} or no app content, skipped")
        return
    index_path = content / "index.json"
    index = json.loads(index_path.read_text())
    have = {p["id"] for p in index["packs"]}
    topics = parse_topics(content / "topics.yaml")
    added = 0
    replaced = 0
    for f in sorted((gc / "packs").glob("*/*.json")):
        if f.name.endswith(".lesson.json"):
            continue  # a lesson is not a pack: it is attached to its pack below
        d = json.loads(f.read_text())
        if d.get("product_id") or d.get("status", "live") != "live":
            continue
        if d["id"] in have:
            # An extended pack (same id, more items; the .ids file keeps every old item id): replace the app's copy.
            cur = next(e for e in index["packs"] if e["id"] == d["id"])
            if cur.get("product_id") or cur["items"] == len(d["items"]):
                continue
            dst = content / cur["file"]["path"]
            shutil.copyfile(f, dst)
            raw = dst.read_bytes()
            cur["items"] = len(d["items"])
            cur["file"].update({"sha256": hashlib.sha256(raw).hexdigest(), "size": len(raw)})
            replaced += 1
            continue
        rel = f"packs/{f.name}"
        dst = content / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(f, dst)
        raw = dst.read_bytes()
        index["packs"].append({
            "id": d["id"], "version": d.get("version", 1), "subject": d["subject"], "year": d["year"],
            "topic": d["topic"], "title": d["title"], "product_id": None, "status": "live",
            "items": len(d["items"]), "file": {"path": rel, "sha256": hashlib.sha256(raw).hexdigest(), "size": len(raw)},
            "assets": [],
        })
        have.add(d["id"])
        added += 1
    lessons = attach_lessons(gc, content, index)
    for subject, years in parse_topics(gc / "topics.yaml").items():
        for year, lst in years.items():
            mine = topics.setdefault(subject, {}).setdefault(year, [])
            ids = {t for t, _ in mine}
            mine.extend((t, n) for t, n in lst if t not in ids)
            # game-content holds the teaching order: its topics keep that order, app-only topics follow
            first = [t for t, _ in lst]
            mine.sort(key=lambda e: first.index(e[0]) if e[0] in first else len(first))
            names = dict(lst)  # and its display names win over the app's older ones
            mine[:] = [(t, names.get(t, n)) for t, n in mine]
    index_path.write_text(json.dumps(index, indent=1) + "\n")
    write_topics(content / "topics.yaml", topics)
    if (gc / "skills.yaml").exists():
        shutil.copyfile(gc / "skills.yaml", content / "skills.yaml")
    print(f"merge-gc: {added} packs added and {replaced} replaced from game-content, {len(index['packs'])} in total, {lessons} lessons")


if __name__ == "__main__":
    main()
