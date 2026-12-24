# games-web

The public web versions of the games. One address per game: `https://activemindcraft.com/<game>/` (`/memory-match/`,
`/sudoku/`, `/learn/` for the Quick quiz). The web shows games only: no store-app name appears (W8, owner 2026-12-16).
The `/appgames/<name>/` pages are only test copies of the store apps and are built elsewhere.

## Addresses and builds (W8)
- `games.yaml` lists internal BUILDS: `y0` (Years 0 to 6), `y7` (Years 7 to 10), `y11` (Years 11 and 12) are the learning
  builds, `p1` and `p2` the puzzle builds. Each is built to `/_b/<id>/`; nobody links to that path.
- `scripts/make_catalog.py` writes `catalog.json` (one card per game, link `/<game>/#/play/<id>`), `routes.json` (game address
  to builds, old addresses, renamed ids), `sitemap.xml` and `robots.txt` (new addresses only). It fails on a duplicate or reserved address.
- `scripts/serve-static.cjs` (in game-studio, copied into the container) answers a game address with the `index.html` of the right
  build: a learning game by the visitor's year in the cookie `amc_year` (0 to 12, a copy of the saved year; no cookie = first band,
  and a build that lacks the game falls to the nearest one that has it), a puzzle game by its build. It sets the title, social
  tags and canonical link per game and injects a small script that keeps the cookie in step with `localStorage['amc.state']`
  (also when the app saves a new year), opens the game when the address has no `#` route, and reloads once when the year
  moves to another band. The old build addresses (`/scout/ /ranger/ /champion/ /ember/ /presto/`, also under `/games/`) answer a
  redirect page that maps the old hash to the new address; their `build-info.json` keeps answering.
- Caching (Cloudflare will be added): a game address is sent with `Cache-Control: private, no-cache` and `Vary: Cookie`; the
  cache must bypass HTML (game pages, the root, `/go/`, `/learn/`) or vary on the cookie `amc_year`, never cache them alone.
- Wording: `scripts/web_names.py` replaces the store app's name in each build's page head and manifest and fails when one of the
  seven words is left; `scripts/sync_rules.py` fails on them in the rules text; the studio name "Active Mind Craft" is the brand.
- Tests: `python3 scripts/test_make_catalog.py`, `node site/progress.test.js`, `node site/theme.test.js`, `node site/report.test.js`, `node ../scripts/serve-static.test.cjs`.

Rules of the web product: no coins, no shop, no purchases, no profiles, no backend. The app repos are never changed for it.
What the browser remembers (owner, 2026-11-21): one small JSON blob on this device only (`amc.state`: year, which topics are
known or being practised, last game), plus the theme and one rules-seen flag per game. Nothing is sent anywhere.
Student report (owner, 2026-12-21, "on the device only"): the games also keep, on this device only, every answer (`amc.log`:
time, game, activity, level, question, the answer given when the game reports it, the right answer, right or wrong, time
taken; newest 5000), active play time (`amc.active` by local hour, `amc.activeAct` by day and activity; counted only while
the page is visible and was used in the last minute) and completions (`amc.done`: rounds, passed levels, known topics).
No names or other personal details. `/report.html` (`site/report.html`, `site/report.js`) shows them (no clear button, owner
21 Dec 2026). Its active-time chart (Hour, Day, Week, Month) can be moved to a chosen date, week or month
(date or month picker, Prev / Next, Today) and shows that period's total. Writer: `overlay/common/lib/web_product/web_report.dart` and `web_active.dart`.

## How it works
- `games.yaml` lists the builds: id (`slug`), old address (`legacy`), the app repo the code comes from, and the overlay family.
- `overlay/<family>/lib/...` holds the web entry for a family of apps (`mind`, later `craft`).
- Web-only games newer than the app pause (Exam desk) are added to the temporary copy of each Craft app by
  `scripts/add_web_games.py` (dependency, registry entry, tile art); the app checkouts are never changed.
- `scripts/build_game.sh <build id> <app checkout>` copies the app to a temporary folder, copies the
  overlay on top, and builds the web bundle into `dist/_b/<id>/` (not committed). The app checkout
  is not modified.

- Loading screen: the app's `web/index.html` shows its icon and "<family> Games" in a `#loading` block until
  `flutter-first-frame`. `build_game.sh` runs `scripts/loading_logo.py` on the built `index.html` (next to the version badge):
  the block's content becomes the centred Active Mind Craft logo (`site/art/brand/logo-vertical-dark.svg`, inline, dark
  variant because the loading page is always `#101820`), the sliding bar and "Getting ready...". The removal script and the
  page `<title>` (the game name) are kept. A page with no `#loading` block gets one (warning). The app checkout is not changed.

- Fast start (owner, 24 Dec 2026: "load only needed components and start the game"):
  - A Craft game starts with the pack of the ONE activity it opens. The build counts what each year holds
    (`offers_<year>.json`, written by `overlay/craft/test/web_minigames_test.dart`, read by `year_offers.dart`): the shell picks
    the activity, the difficulty and the menus from those counts, asks `lazy_packs.dart` for that pack, and starts. The other
    packs of the year follow 6 at a time in the background; a mixed round, Revise or Timed test waits for them. Lessons are
    read when opened. No table (failed step): the whole year is read first, as before.
  - `scripts/fast_start.py` (last step on the web bundle): the first files are downloaded at once and together, and carry
    `?v=<hash>` (the engine sits in `canvaskit-<hash>/`), which `serve-static.cjs` answers with a year of browser caching.
    A new file loaded at every start belongs in its `start_files`. `scripts/precompress.mjs` writes the `.br` copies.
  - `site/warm.js`: the games list fetches those files (`start.json` of the build) while the visitor is choosing; not with
    data saving on or on 2G.
  - Tests: `python3 scripts/test_fast_start.py`, `node site/warm.test.js`, `overlay/craft/test/web_lazy_content_test.dart`.

- Icon (browser tab, home screen, bookmarks): always the Active Mind Craft logo, on every page (owner, 23 Dec 2026). Files:
  `site/favicon.ico` and `site/art/icon/` (made from `site/art/brand/logo-mark-light.svg`). `build_game.sh` runs
  `scripts/site_icon.py`, which replaces the app's own icons in the built copy. A new page in `site/` needs the same three
  icon links as `site/index.html`.

## Running it on your laptop

Needs Flutter (the version in game-factory's `.flutter-version`), Python 3, and the app checkouts. Inside the
`game-studio` checkout they are in `../apps`; elsewhere set `APPS_DIR` to a folder holding the app repos.

| Script | What it does |
|---|---|
| `scripts/setup.sh` | Checks tools and app checkouts (`CLONE=1` clones missing app repos; they are private). |
| `scripts/run.sh [slug ...]` | Builds the games (default: all) and the site pages (`/` placeholder, `/go/` games list) into `dist/`, then serves at `http://localhost:8080/`. |
| `scripts/build.sh [slug ...]` | Build only (`--site` redoes just the landing page and `catalog.json`, no Flutter build). |
| `scripts/serve.sh` | Serve what is in `dist/` (`PORT`, `HOST`, `NO_OPEN=1`). |
| `scripts/stop.sh`, `scripts/restart.sh` | Stop the server; stop and run again. |

A web release build takes a few minutes per game and there is no Flutter hot reload. `scripts/run.sh [slug ...]` therefore
runs in watch mode by default (`scripts/watch.sh`): it serves, rebuilds what changed (`site/` alone takes seconds; `overlay/` or an app
checkout rebuilds those games) and reloads the open page when the build is ready. Use `WATCH=0 scripts/run.sh` for a plain build and
serve, `SITE_ONLY=1` or `NO_BUILD=1` to skip the watcher. On start it builds only games missing from `dist/` (plus the landing page); `FULL=1` rebuilds them all. Locally the games are served from `/<slug>/`, not
`/games/<slug>/`; the deploy builds with the real path.

## The landing page (`site/`) and the games-first flow (W6)

**Landing page and readable pages (owner, 24 Dec 2026):** `scripts/site_pages.py` writes `/` (text, lessons and links, no games
shown, with an "Under development, developers only" banner: set `BANNER` to "" to remove it; it is a notice, not a lock),
`/lessons/...` (one page per game-content lesson), `/how-to-play/`, `/about/`, `/contact/` and `/privacy/`, and adds them to
`sitemap.xml`. The games list (`site/index.html`) stays at `/go/` (noindex, `Disallow: /go/`); "All games" links go there.

**Ads:** `site/ads.js` is the only place that decides whether an ad shows. It is ON since 24 Dec 2026 with the owner's three
ad units (switch off with `enabled: false`). Every ad is tagged child-directed and non-personalised; places are the games list, the right column of a game after a
round and under the results on a phone; never during a round; none for visitors in Europe. Keep AdSense Auto ads off.
Test: `node site/ads.test.js`, `python3 scripts/test_site_pages.py`.

`site/index.html` is plain HTML and JavaScript (no Flutter) and shows the games only: Craft games sorted by the saved
year (Scout for Years 0 to 6 first, then Ranger 7 to 10, Champion 11 to 12; nothing hidden), then a "Puzzles" section with
the Mind games. A Year chip in the header sets the active year (asked once, on the first game opened, then saved).
`site/progress.js` reads and writes the saved state (`amc.state`); the Flutter builds read the same key, so keep
`overlay/common/lib/web_product/web_state_model.dart` and `progress.js` in step. Tests: `node site/progress.test.js`
and, in a Craft build, `overlay/craft/test/web_state_test.dart` and `web_shell_test.dart` (copied in by `build_game.sh`).

`scripts/make_catalog.py` writes `catalog.json` (format 2) at deploy time from the app checkouts: `games` (one entry per
Mind game in a Mind app's `lib/ui/game_registry.dart`, one per free minigame in a Craft app's `minigames.json`),
`craft` (the Craft apps with their year band) and `years` (the topics of each year in teaching order, Maths then
English, merged over all Craft apps). Links: `<slug>/#/play/<gameId>[/<subject>/<year>/<topic>]` (Craft game),
`<slug>/#/learn[/<subject>/<year>/<topic>]` (Learn, the Quick quiz for now; `#/quiz/...` still works as the old name),
`<slug>/#/game/<id>` (Mind game). `topic` may be `all` for a mixed round; a link without a year or topic uses the saved
year and the first topic not marked known.

Every Craft game plays every year and topic: `build_game.sh` runs `scripts/merge_craft_content.py`, which copies the free
packs and topics of the other Craft apps into the temporary copy of the app (nothing is committed here; the checkouts are
never changed). A game with too few questions for a topic says so and proposes the games that can run it (never the Quick quiz). Below the games it adds "This game plays these topics": the same year's topics this game can run (its own `canPlay` check per topic over the pool; Maths then English, teaching order), each a keyboard-focusable link that opens this game on that topic; none = only the games (U2 item 3).

Inside a game the thin bar (`overlay/common/.../web_rules.dart`, `web_bar.dart`) has Year, Game, Topic, "I know this", Learn
and Rules. A topic is new, practising, known or skipped; known (the lit star) applies in every game and is reached by passing
every difficulty the game offers (8 of the last 10 each); "I know this" is a plain tick that marks it skipped (no
questions, no star; Auto select leaves it out) and can be undone (owner, 21 Dec 2026). When every topic of the year is known the game offers the next year. The card art in
`site/art/` is the studio's own icon set (from game-factory `design/game_art`, original work, see its README). Every game
opens with a how-to-play dialog the first time in a browser (`overlay/common`), and a Rules button brings it back.

## Play flows: Practice, Revise, Timed test (owner, 22 Dec 2026)

The picker next to the difficulty selector (bar, or the phone menu) chooses the flow; it starts at Practice on every visit.
Craft builds only (`overlay/craft/lib/web_product/web_play_flows.dart` and `craft_shell.dart`; test
`overlay/craft/test/web_play_flows_test.dart`). Games get the flow and the time limit in `MiniGameContext`.

- **Practice**: the games as before. Exam desk is an endless run like Door runner (Auto select, struggle ladder, next-topic card).
- **Revise** (every game, Learn too): only completed work of the year (passed difficulties, and those covered by a harder
  one) that the game can play; topic and difficulty chosen or Auto; 10 questions (fewer if there are fewer, at least 4).
  No pass rule, ladder or next-topic card.
- **Timed test** (Exam desk only): 10, 20, 30 or 45 minutes (8, 15, 20, 30 questions, capped by what is completed).
- Revise and Timed rounds never touch Practice stars, best scores, streak or topic status. In the student report their
  answers and rounds carry `f: 'revise'|'timed'`, and `/report.html` lists them in their own sections.

## How-to-play text

The text of every game's how-to-play dialog is the apps' own: `scripts/sync_rules.py --apps <folder with the app checkouts>` reads each app's catalogue (`lib/core/rules/game_rules.dart` in the Mind hubs, `game_core/lib/engine/minigames/how_to_play_catalogue.dart` in game-factory for the Craft apps, found through `--factory`, default `../game-factory`) and writes `overlay/common/lib/web_product/web_rules_data.dart`. Run it after an app's text changes and commit the generated file; never edit that file by hand.

## How a commit reaches the site

This repo has no workflows and no secrets (it is public). `ya-spark/game-studio` holds the deploy: when the `games-web`
pin, or the pin of a web game's app repo, moves on its `main`, the `deploy-games-web` workflow there rebuilds every live
game that is behind (it compares each game's `build-info.json` on the site with `main`) and swaps it into the
`games-web` container on the VPS. Each build's `build-info.json` (`/_b/<id>/build-info.json`; the old `/ranger/build-info.json` still answers) shows the commits that are running.

## Status (2026-11-15)
- `ember` (Mind family): builds; the game list shows the new icons; Sudoku plays.
- `scout` (Craft family): builds; year, subject and topic pickers in the teaching order of `topics.yaml`; a topic or a mixed
  round runs the Quick quiz on an empty anonymous progress with all built-in starter packs open.
- Superseded by W6 (2026-11-21): the browser now keeps the small state described above.
- Not done yet: `presto`, `ranger`, `champion` (same overlays, not built or looked at yet), the minigames of the Craft apps beyond
  the Quick quiz, the public landing page, the ad slot, the build-and-publish workflow and the hosting container.

## factory.ref
`factory.ref` holds the game-factory commit that every web build uses for `game_core` and the shared games. `scripts/build_game.sh` rewrites the game-factory refs in its temporary copy of the app's `pubspec.yaml` (the app checkout and its pin stay as they are), and `build-info.json` reports it as `gamesCommit`. Move it with each game-factory change the web should have; it must be a commit on game-factory `main`.

## Hidden qualification switch (developers only, 2026-12-18)

`catalog.json` gives every game a `state` (`backlog`, `dev`, `prod`), read by `make_catalog.py` from
`game-factory/registry/qualification.yaml` (the pinned factory checkout; `--qualification` overrides; a game with no factory match is `backlog`
and listed on stderr). The list pages (`site/index.html`, `site/trail.html`, through `site/visibility.js`) apply
`?show=prod`, `dev`, `backlog`, `all` or `reset` (one value, nothing else; owner, 2026-12-23); the choice is kept in localStorage `amc.show`. Players have no
control and no wording for it; with no flag the pages list only `prod` games (owner, 2026-12-19; `PLAYER_DEFAULT` in
`site/visibility.js` is the one place to change that). With a flag active, a game that is not in prod carries a chip ("Dev" or "Backlog").
The game pages follow the same rule (owner, 2026-12-21): the Games menu and the next-game pick list only the games the saved
`amc.show` (or the player default) shows, always keeping the game on screen (`overlay/common/lib/web_product/web_catalog.dart`;
its `playerShowDefault` mirrors `PLAYER_DEFAULT`, change both together). `?show=` works on a game's own address too (`applyShowFlag`,
called in both `main_web.dart`; 2026-12-24). A game with no known `state` (the build's own list, until `catalog.json` is read or when it cannot be) counts as `backlog`: hidden from players. Change states only with `game-factory/scripts/qualification.py`.
