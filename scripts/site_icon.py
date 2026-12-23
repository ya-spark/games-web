#!/usr/bin/env python3
"""Make the Active Mind Craft logo the icon of a built web bundle (owner, 23 Dec 2026: on every page, every time).

  site_icon.py <built web folder> <site folder>

Copies site/art/icon/* into <web>/icons/ and site/favicon.ico next to index.html, replaces the app's own icon files
(favicon.png, icons/Icon-*.png) so no old address still shows them, points the icon links of index.html at the logo and
lists the logo in manifest.json. Exits 1 when the page has no </head>.
"""
import json, re, shutil, sys
from pathlib import Path

LINKS = ('<link rel="icon" href="favicon.ico" sizes="16x16 32x32 48x48">'
         '<link rel="icon" type="image/svg+xml" href="icons/icon.svg">'
         '<link rel="apple-touch-icon" href="icons/apple-touch-icon.png">')


def main():
    root, site = Path(sys.argv[1]), Path(sys.argv[2])
    art, icons = site / "art" / "icon", root / "icons"
    icons.mkdir(exist_ok=True)
    for f in art.iterdir():
        shutil.copyfile(f, icons / f.name)
    shutil.copyfile(site / "favicon.ico", root / "favicon.ico")
    shutil.copyfile(art / "icon-32.png", root / "favicon.png")
    for size in (192, 512):
        shutil.copyfile(art / f"icon-{size}.png", icons / f"Icon-{size}.png")
        shutil.copyfile(art / f"icon-maskable-{size}.png", icons / f"Icon-maskable-{size}.png")

    idx = root / "index.html"
    s = re.sub(r'<link\b[^>]*\brel=["\'](?:shortcut icon|icon|apple-touch-icon)["\'][^>]*>\s*', "", idx.read_text(), flags=re.I)
    if "</head>" not in s:
        sys.exit("no </head> in index.html")
    idx.write_text(s.replace("</head>", LINKS + "</head>", 1))

    mf = root / "manifest.json"
    if mf.exists():
        m = json.loads(mf.read_text())
        m["icons"] = [{"src": f"icons/{name}-{size}.png", "sizes": f"{size}x{size}", "type": "image/png", "purpose": purpose}
                      for name, purpose in (("icon", "any"), ("icon-maskable", "maskable")) for size in (192, 512)]
        mf.write_text(json.dumps(m, indent=4) + "\n")


if __name__ == "__main__":
    main()
