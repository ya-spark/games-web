#!/usr/bin/env python3
"""Replace the store app's name in a built web bundle with the brand (W8: the web shows games only, no app names).

  web_names.py <built web folder>

index.html: <title>, og:title, twitter:title, apple-mobile-web-app-title and the descriptions; manifest.json: name,
short_name, description. The server (scripts/serve-static.cjs) then sets the per-game title when it answers a game address.
Fails (exit 1) when a page still has one of the seven words after the change.
"""
import json, re, sys
from pathlib import Path

BRAND = "Active Mind Craft"
DESC = "Maths, English and puzzle games, free in your browser."
FORBIDDEN = re.compile(r"\b(craft|scout|ranger|champion|mind|ember|presto)\b", re.I)


def main():
    root = Path(sys.argv[1])
    idx = root / "index.html"
    s = idx.read_text()
    s = re.sub(r"<title>[^<]*</title>", f"<title>{BRAND}</title>", s, count=1)
    for pat in (r'(<meta\s+property="og:title"\s+content=")[^"]*(")', r'(<meta\s+name="twitter:title"\s+content=")[^"]*(")',
                r'(<meta\s+name="apple-mobile-web-app-title"\s+content=")[^"]*(")'):
        s = re.sub(pat, r"\g<1>" + BRAND + r"\g<2>", s)
    for pat in (r'(<meta\s+name="description"\s+content=")[^"]*(")', r'(<meta\s+property="og:description"\s+content=")[^"]*(")',
                r'(<meta\s+name="twitter:description"\s+content=")[^"]*(")'):
        s = re.sub(pat, r"\g<1>" + DESC + r"\g<2>", s)
    idx.write_text(s)
    mf = root / "manifest.json"
    if mf.exists():
        m = json.loads(mf.read_text())
        m["name"] = m["short_name"] = BRAND
        m["description"] = DESC
        mf.write_text(json.dumps(m, indent=4) + "\n")
    # What a player can read in the page head and the manifest (the app code and its content are checked by the crawl test).
    head = re.sub(r"<script.*?</script>|<style.*?</style>|<svg.*?</svg>", "", s, flags=re.S)
    text = re.sub(r"<[^>]+>", " ", head)
    meta = " ".join(re.findall(r'content="([^"]*)"', head))
    bad = FORBIDDEN.findall((text + " " + meta).replace(BRAND, "") + (mf.read_text().replace(BRAND, "") if mf.exists() else ""))
    if bad:
        print("forbidden words left in the page head or manifest:", sorted(set(w.lower() for w in bad)))
        sys.exit(1)


if __name__ == "__main__":
    main()
