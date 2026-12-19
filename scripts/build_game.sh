#!/usr/bin/env bash
# Build the web version of one game.
#   scripts/build_game.sh <build id> [<app-dir> [out-dir]]
# <build id> is a `slug` of games.yaml (y0, y7, y11, p1, p2): an internal build, never a public address (W8).
# <app-dir> is a checkout of the app repo (see games.yaml); when it is left out, APPS_DIR/<repo name> is used
# (default ../apps next to this repo). BASE_HREF overrides the served path (default /_b/<id>/; the
# preview on the test site uses /appgames/web-<id>/). The app is copied to a
# temporary folder, the overlay for its family is copied on top, and the web bundle is built from the
# copy: the app checkout itself is never changed. Output: dist/_b/<id>/ (served at /_b/<id>/; the game addresses are answered by scripts/serve-static.cjs).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SLUG="${1:?build id, for example y0}"
REPO="$(awk -v s="$SLUG" '$1=="-" && $2=="slug:" {cur=($3==s)} cur && $1=="app:" {print $2; exit}' "$ROOT/games.yaml")"
[ -n "$REPO" ] || { echo "Unknown slug: $SLUG (see games.yaml)"; exit 1; }
APP="${2:-${APPS_DIR:-$ROOT/../apps}/${REPO#*/}}"
OUT="${3:-$ROOT/dist/_b/$SLUG}"
BASE_HREF="${BASE_HREF:-/_b/$SLUG/}"
[ -f "$APP/pubspec.yaml" ] || { echo "No app checkout at $APP"; exit 1; }
FAMILY="$(awk -v s="$SLUG" '$1=="-" && $2=="slug:" {cur=($3==s)} cur && $1=="family:" {print $2; exit}' "$ROOT/games.yaml")"
[ -n "$FAMILY" ] || { echo "Unknown slug: $SLUG (see games.yaml)"; exit 1; }
[ -d "$ROOT/overlay/$FAMILY" ] || { echo "No overlay for family $FAMILY yet"; exit 1; }
APP_SHA="$(git -C "$APP" rev-parse HEAD 2>/dev/null || echo unknown)"
WEB_SHA="$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || echo unknown)"
# The games are packages in game-factory; the app's lock file says which commit of it this build uses.
FACTORY_SHA="$(awk '/resolved-ref:/ {gsub(/"/,"",$2); r=$2} /url:.*game-factory/ {print r; exit}' "$APP/pubspec.lock" 2>/dev/null)"
[ -n "$FACTORY_SHA" ] || FACTORY_SHA=unknown
# factory.ref (this repo): the game-factory commit the WEB builds use for the shared games and game_core, whatever
# the app pins (the apps are paused, owner 2026-11-22, so their pins do not move). Empty or missing = the app's own pin.
WEB_FACTORY_REF=""
[ -f "$ROOT/factory.ref" ] && WEB_FACTORY_REF="$(grep -Eo '^[0-9a-f]{40}' "$ROOT/factory.ref" | head -1 || true)"
[ -n "$WEB_FACTORY_REF" ] && FACTORY_SHA="$WEB_FACTORY_REF"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/app"
tar -C "$APP" --exclude=.git --exclude=build --exclude=.dart_tool -cf - . | tar -C "$TMP/app" -xf -
# Renamed games (equation_builder -> bridge_builder): the apps pin an older game-factory with the old package, the web
# uses factory.ref where only the new one exists; patch the copy (before the overlay, which holds the old id on purpose).
[ -n "$WEB_FACTORY_REF" ] && python3 "$ROOT/scripts/patch_renamed_games.py" "$TMP/app"
[ -d "$ROOT/overlay/common/lib" ] && cp -R "$ROOT/overlay/common/lib/." "$TMP/app/lib/"
cp -R "$ROOT/overlay/$FAMILY/lib/." "$TMP/app/lib/"
[ -d "$ROOT/overlay/$FAMILY/test" ] && mkdir -p "$TMP/app/test" && cp -R "$ROOT/overlay/$FAMILY/test/." "$TMP/app/test/"
# Overlay tests import the app by package name; the apps differ, so the files carry APP_PKG until here.
PKG_NAME="$(awk '/^name:/ {print $2; exit}' "$TMP/app/pubspec.yaml")"
[ -d "$ROOT/overlay/$FAMILY/test" ] && grep -rl APP_PKG "$TMP/app/test" 2>/dev/null | xargs -r sed -i "s/APP_PKG/$PKG_NAME/g"
# Craft: every Craft game plays every year and topic (W6), so merge the free packs and topics of the other Craft apps
# into this temporary copy (the checkouts and this public repo are not changed).
if [ "$FAMILY" = craft ]; then
  OTHERS=()
  while read -r other_slug other_repo; do
    [ "$other_slug" = "$SLUG" ] && continue
    d="${APPS_DIR:-$ROOT/../apps}/${other_repo#*/}"
    if [ -d "$d/assets/content" ]; then OTHERS+=("$d"); else echo "WARNING: no checkout of $other_slug at $d; its years are missing from $SLUG"; fi
  done < <(awk '$1=="-" && $2=="slug:" {s=$3} $1=="app:" {a=$2} $1=="family:" {if ($2=="craft") print s, a}' "$ROOT/games.yaml")
  [ "${#OTHERS[@]}" -gt 0 ] && python3 "$ROOT/scripts/merge_craft_content.py" "$TMP/app" "${OTHERS[@]}"  # Packs that only game-content has yet (the apps are paused, so their content does not move): add them to the copy.
  GAME_CONTENT_DIR="${GAME_CONTENT_DIR:-$ROOT/../game-content}"
  if [ -d "$GAME_CONTENT_DIR/packs" ]; then python3 "$ROOT/scripts/merge_game_content.py" "$TMP/app" "$GAME_CONTENT_DIR"
  else echo "WARNING: no game-content checkout at $GAME_CONTENT_DIR; only the packs in the apps are used"; fi
fi
if [ -n "$WEB_FACTORY_REF" ]; then
  python3 - "$TMP/app/pubspec.yaml" "$WEB_FACTORY_REF" <<'PY'
import re, sys
p, ref = sys.argv[1], sys.argv[2]
s = open(p).read()
# every git dependency on game-factory: point its ref at the web's commit
s, n = re.subn(r'(url:\s*https://github\.com/ya-spark/game-factory(?:\.git)?\s*\n(?:\s*path:[^\n]*\n)?\s*ref:\s*)[0-9a-f]{40}', r'\g<1>' + ref, s)
print('factory.ref: moved %d game-factory refs to %s' % (n, ref[:7]))
open(p, 'w').write(s)
PY
fi
cd "$TMP/app"
flutter pub get >/dev/null
# --pwa-strategy=none: the page is served at /<game>/ while its files live under /_b/<id>/, outside the service worker's scope.
flutter build web --release --no-web-resources-cdn --pwa-strategy=none --base-href "$BASE_HREF" -t lib/web_product/main_web.dart
# Craft: list the app's real minigames (free or coin-locked, item types, years) for the catalog page.
if [ "$FAMILY" = craft ] && [ -f "$TMP/app/test/web_minigames_test.dart" ]; then
  MINIGAMES_OUT="$TMP/app/build/web/minigames.json" flutter test test/web_minigames_test.dart >/dev/null 2>&1 \
    || echo "WARNING: could not list the minigames for $SLUG; the catalog will show Quick quiz only"
fi
# Craft games read their content packs one year at a time (overlay/craft lib/web_product/lazy_packs.dart). Over a real
# network each file is a round trip, so the page itself starts the downloads for the year the player will open (the
# year in the address, else the saved one): it reads index.json, then fetches the packs and lessons of that year in
# parallel. The app's own reads of the same files take over those in-flight requests (one download, not two); a file the
# app asks for that was not prefetched is fetched normally. No saved year yet = only index.json and topics.yaml.
if [ "$FAMILY" = craft ] && [ -d "$TMP/app/assets/content" ]; then
  python3 - "$TMP/app/build/web/index.html" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
js = r"""(function(){try{
var B='assets/assets/content/',P={},nf=window.fetch;
function abs(u){return new URL(u,document.baseURI).href}
function pre(f){var u=abs(B+f);return P[u]=nf.call(window,u)}
function year(){var h=location.hash,m=/^#\/play\/[^\/]+\/[^\/]+\/(\d{1,2})(?:\/|$)/.exec(h)||/^#\/(?:learn|lesson|topic)\/[^\/]+\/(\d{1,2})(?:\/|$)/.exec(h);
if(m)return +m[1];try{var s=JSON.parse(localStorage.getItem('amc.state'));if(s&&typeof s.year==='number')return s.year}catch(e){}return null}
window.fetch=function(i,o){try{var u=typeof i==='string'?i:(i&&i.url);u=u&&abs(u);var m=String((o&&o.method)||(i&&i.method)||'GET').toUpperCase();
if(u&&P[u]&&m==='GET'){var p=P[u];delete P[u];return p.then(function(r){return r.ok?r.clone():nf.call(window,i,o)},function(){return nf.call(window,i,o)})}}catch(e){}
return nf.apply(window,arguments)};
pre('topics.yaml');
pre('index.json').then(function(r){return r.clone().json()}).then(function(ix){var y=year();if(y===null)return;
(ix.packs||[]).forEach(function(p){if(p.year===y){if(p.file&&p.file.path)pre(p.file.path);if(p.lesson&&p.lesson.path)pre(p.lesson.path)}})}).catch(function(){});
}catch(e){}})();"""
tag = '<script>' + js + '</script>'
assert '</head>' in s
open(p, 'w').write(s.replace('</head>', tag + '</head>', 1))
PY
fi
# Loading screen: the app's own web/index.html shows its icon and "<family> Games" until the first frame; show the
# Active Mind Craft logo (inline, dark variant: the loading page is always dark) with the same bar and text instead.
# The page <title> keeps the game name. A game without a #loading block gets one (warning). Never fails the build.
python3 "$ROOT/scripts/loading_logo.py" "$TMP/app/build/web/index.html" "$ROOT/site/art/brand/logo-vertical-dark.svg" \
  || echo "WARNING: could not set the logo on the loading screen of $SLUG; the app's own loading block stays"
# Names: the app's own page title, social tags and manifest carry the store app's name (W8: the web shows games only).
# The server sets the real per-game title at serve time; here the build gets the brand, so no build shows an app name.
python3 "$ROOT/scripts/web_names.py" "$TMP/app/build/web" || echo "WARNING: could not neutralise the app name in $SLUG"
# build-info.json: which commits this build came from (served at <base>/build-info.json).
CONTENT_SHA="$(git -C "${GAME_CONTENT_DIR:-$ROOT/../game-content}" log -1 --format=%H -- packs skills.yaml topics.yaml skill_names.yaml catalogue.yaml catalogue.json 2>/dev/null || echo unknown)"
printf '{"slug":"%s","app":"%s","appCommit":"%s","gamesCommit":"%s","gamesWebCommit":"%s","contentCommit":"%s","builtAt":"%s"}\n' \
  "$SLUG" "$REPO" "$APP_SHA" "$FACTORY_SHA" "$WEB_SHA" "$CONTENT_SHA" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > build/web/build-info.json
# Version badge: a tiny fixed label on the game page (app commit, site commit) so what is deployed can be checked at a glance.
python3 - "$TMP/app/build/web/index.html" "${APP_SHA:0:7}" "${FACTORY_SHA:0:7}" "${WEB_SHA:0:7}" <<'PY'
import sys
p, a, g, w = sys.argv[1:5]
s = open(p).read()
tag = ('<div id="build-version" aria-hidden="true" style="position:fixed;left:6px;bottom:4px;z-index:2147483647;'
       'pointer-events:none;font:10px/1 monospace;color:#fff;background:rgba(0,0,0,.45);padding:2px 5px;border-radius:4px">'
       'app ' + a + ' · games ' + g + ' · site ' + w + '</div>')
assert '</body>' in s
open(p, 'w').write(s.replace('</body>', tag + '</body>', 1))
PY
rm -rf "$OUT"; mkdir -p "$(dirname "$OUT")"; cp -R build/web "$OUT"
echo "Built $SLUG into $OUT"
