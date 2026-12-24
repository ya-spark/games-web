#!/usr/bin/env bash
# Build games and the site pages into dist/ for local use (builds under _b/<id>/, W8; serve with scripts/serve.sh, which uses the router).
# Usage: scripts/build.sh [slug ...]      default: every game in games.yaml
#        scripts/build.sh --site          only redo the site pages and catalog.json (fast, no Flutter build)
# The root / is the landing page and there are lesson and information pages (scripts/site_pages.py, which reads
# GAME_CONTENT_DIR, default ../game-content); the games list is at /go/ (site/index.html).
# The app checkouts are only read. Games that are not built are listed on the games list
# (when live: true) but their cards will not open.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/config.sh"

site_only=0; slugs=()
for arg in "$@"; do
  if [ "$arg" = "--site" ]; then site_only=1
  elif all_slugs | grep -qx -- "$arg"; then slugs+=("$arg")
  else echo "Unknown slug: $arg (available: $(all_slugs | tr '\n' ' '))" >&2; exit 1; fi
done
[ "$site_only" = 1 ] || [ "${#slugs[@]}" -gt 0 ] || while read -r s; do slugs+=("$s"); done < <(all_slugs)

if [ "$site_only" = 0 ]; then
  need_flutter
  flutter config --enable-web >/dev/null
  for slug in "${slugs[@]}"; do
    echo "==> Building $slug"
    BASE_HREF="/_b/$slug/" APPS_DIR="$APPS_DIR" bash "$ROOT_DIR/scripts/build_game.sh" "$slug" "$(app_dir "$slug")" "$DIST_DIR/_b/$slug"
  done
fi

echo "==> Site pages (/ landing page, /lessons/, /go/ games list)"
mkdir -p "$DIST_DIR/_site"
python3 "$ROOT_DIR/scripts/make_catalog.py" --apps "$APPS_DIR" --games "$ROOT_DIR/games.yaml" --dist "$DIST_DIR/_b" --out "$DIST_DIR/catalog.json"
python3 "$ROOT_DIR/scripts/site_pages.py" --content "${GAME_CONTENT_DIR:-$ROOT_DIR/../game-content}" --out "$DIST_DIR"
cp "$ROOT_DIR/site/ads.js" "$DIST_DIR/_site/ads.js"
cp "$ROOT_DIR/site/favicon.ico" "$DIST_DIR/favicon.ico"
cp "$ROOT_DIR/site/trail.html" "$DIST_DIR/trail.html"
cp "$ROOT_DIR/site/report.html" "$DIST_DIR/report.html"
cp "$ROOT_DIR/site/report.js" "$DIST_DIR/_site/report.js"
cp "$ROOT_DIR/site/progress.js" "$DIST_DIR/_site/progress.js"
cp "$ROOT_DIR/site/panel.js" "$DIST_DIR/_site/panel.js"
cp "$ROOT_DIR/site/visibility.js" "$DIST_DIR/_site/visibility.js"
cp "$ROOT_DIR/site/warm.js" "$DIST_DIR/_site/warm.js"
rm -rf "$DIST_DIR/_site/art"; cp -R "$ROOT_DIR/site/art" "$DIST_DIR/_site/art"
echo "Done: $DIST_DIR"
