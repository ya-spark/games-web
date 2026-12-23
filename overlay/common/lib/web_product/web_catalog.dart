// The list of games across all the web builds, read from the site's catalog.json (written by scripts/make_catalog.py).
// A game build lives at <site>/<slug>/ and the catalog at <site>/catalog.json, so it is one level up (`../`). If it
// cannot be read the game menu shows only the game on screen (and Learn).
import 'dart:convert';

import 'web_platform.dart';
import 'web_state_model.dart' show renamedGameIds;

// Which games a player may pick on a game page: the same rule as the homepage (site/visibility.js, window.AMCShow;
// owner, 2026-12-21: "same rule everywhere in game"). Players see only `prod` games; a developer picks another view with
// the flag `?show=prod|dev|backlog|all`, saved in localStorage `amc.show` (same origin, so every page reads the same
// choice). The flag works on the address of a game page too ([applyShowFlag]; owner, 2026-12-24: applied everywhere).

/// The player rule. Mirrors PLAYER_DEFAULT in site/visibility.js: change both together. A state, or 'everything' for
/// every game.
const String playerShowDefault = 'prod';

/// The localStorage key the homepage saves the developer's `?show=` choice in (SHOW_KEY in site/visibility.js).
const String showStorageKey = 'amc.show';

/// The game states, as in site/visibility.js and the catalog.
const List<String> showStates = ['prod', 'dev', 'backlog'];

/// Choices saved before the states were renamed, 2026-12-23 (OLD_SAVED in site/visibility.js).
const Map<String, String> _oldSaved = {
  'qualified': 'prod',
  'testing': 'dev',
  'notyet': 'backlog',
  'qualified,testing,notyet': 'all',
};

/// An `amc.show` value as a list of [showStates] (parseShow in site/visibility.js): one state, or `all` = all three;
/// anything else is empty.
List<String> parseShow(String? v) {
  final t = (v ?? '').toLowerCase().trim();
  if (t == 'all') return [...showStates];
  return showStates.contains(t) ? [t] : [];
}

/// Reads `?show=` from the address of a game page into `amc.show`, as init in site/visibility.js does on the homepage:
/// one state or `all` is saved, `reset` goes back to the player rule, anything else changes nothing. The flag is then
/// taken out of the address ([dropQueryParam]). Call once at the start of main(), before a game list is built.
void applyShowFlag(Uri address) {
  final String? raw;
  try {
    raw = address.queryParameters['show'];
  } on Object {
    return; // an address that cannot be decoded
  }
  if (raw == null) return;
  final t = raw.toLowerCase().trim();
  if (t == 'reset') {
    storageSet(showStorageKey, ''); // empty = no choice (the homepage then removes the key)
  } else if (parseShow(t).isNotEmpty) {
    storageSet(showStorageKey, t);
  }
  dropQueryParam('show');
}

/// The states a player sees now: the saved developer choice ([saved], else `amc.show` in storage) or the player default
/// ('everything' = all of [showStates]; every known state maps to one of them, so that is every game).
Set<String> shownStates({String? saved}) {
  String? stored = saved;
  if (stored == null) {
    try {
      stored = storageGet(showStorageKey);
    } on Object {
      stored = null; // storage blocked: the player rule
    }
  }
  final list = parseShow(_oldSaved[stored] ?? stored);
  if (list.isNotEmpty) return list.toSet();
  return (playerShowDefault == 'everything' ? showStates : parseShow(playerShowDefault)).toSet();
}

class CatalogGame {
  const CatalogGame({
    required this.slug,
    required this.gameId,
    required this.title,
    required this.from,
    required this.kind,
    this.minYear = 0,
    this.maxYear = 12,
    this.playable,
    this.state,
  });

  final String slug;
  final String gameId;
  final String title;
  final String from;

  /// `craft` (learning minigames, take a year and topic) or `mind` (puzzles, no topic).
  final String kind;
  final int minYear;
  final int maxYear;

  bool get isCraft => kind == 'craft';

  /// The catalog `state` (`prod`, `dev` or `backlog`, scripts/make_catalog.py). Null = not known: a game of this
  /// build's own list, used until catalog.json is read or when it cannot be.
  final String? state;

  /// The state as a token of [showStates] (stateKey in site/visibility.js: an unknown or missing value is `backlog`,
  /// so a game is never offered before it is known to be approved).
  String get showState => state == 'prod' || state == 'dev' ? state! : 'backlog';

  /// Shown under [shown] (from [shownStates]).
  bool visibleIn(Set<String> shown) => shown.contains(showState);

  /// B-13: topic keys this game can play (enough questions of its kinds), by year. Null = not known (an older
  /// catalog, or a game of this build's own list): the game is then treated as playable.
  final Map<int, List<String>>? playable;

  /// False only for a Craft game that is known to have no topic with enough questions in [year].
  bool playsIn(int? year) {
    final p = playable;
    if (!isCraft || p == null || year == null) return true;
    return (p[year] ?? const <String>[]).isNotEmpty;
  }
}

class CraftBand {
  const CraftBand(this.slug, this.title, this.minYear, this.maxYear);
  final String slug;
  final String title;
  final int minYear;
  final int maxYear;
}

class WebCatalog {
  const WebCatalog(this.games, this.bands);
  final List<CatalogGame> games;
  final List<CraftBand> bands;

  factory WebCatalog.fromJson(Object? j) {
    final games = <CatalogGame>[];
    final bands = <CraftBand>[];
    if (j is Map) {
      for (final b in (j['craft'] as List? ?? const [])) {
        if (b is Map && b['slug'] is String) {
          bands.add(CraftBand(b['slug'] as String, '${b['title']}', (b['minYear'] as num?)?.toInt() ?? 0,
              (b['maxYear'] as num?)?.toInt() ?? 12));
        }
      }
      for (final g in (j['games'] as List? ?? const [])) {
        if (g is Map && g['slug'] is String && g['gameId'] is String) {
          games.add(CatalogGame(
            slug: g['slug'] as String,
            gameId: g['gameId'] as String,
            title: '${g['title']}',
            from: '${g['from']}',
            kind: '${g['kind']}',
            minYear: (g['minYear'] as num?)?.toInt() ?? 0,
            maxYear: (g['maxYear'] as num?)?.toInt() ?? 12,
            playable: _readPlayable(g['playable']),
            state: g['state'] is String ? g['state'] as String : null,
          ));
        }
      }
    }
    return WebCatalog(games, bands);
  }

  static Map<int, List<String>>? _readPlayable(Object? j) {
    if (j is! Map) return null;
    final out = <int, List<String>>{};
    for (final e in j.entries) {
      final y = int.tryParse('${e.key}');
      if (y != null && e.value is List) out[y] = [for (final t in e.value as List) '$t'];
    }
    return out;
  }

  /// Craft games first, the ones made for [year] before the others (nearest year band first), then the Mind games.
  /// A Craft game with nothing to play in [year] is left out (B-13), and so is a game the homepage rule hides ([show],
  /// default [shownStates]: prod only, unless `amc.show` picks another view), except the one on screen ([keepSlug],
  /// [keepGameId]), which always stays.
  List<CatalogGame> sorted(int? year, {String? keepSlug, String? keepGameId, Set<String>? show}) {
    final shown = show ?? shownStates();
    bool kept(CatalogGame g) => g.slug == keepSlug && g.gameId == keepGameId;
    int distance(CatalogGame g) {
      if (year == null) return g.minYear;
      if (year < g.minYear) return g.minYear - year;
      if (year > g.maxYear) return year - g.maxYear;
      return 0;
    }

    final craft = [
      for (final g in games)
        if (g.isCraft && (kept(g) || (g.playsIn(year) && g.visibleIn(shown)))) g,
    ];
    final mind = [for (final g in games) if (!g.isCraft && (kept(g) || g.visibleIn(shown))) g];
    final order = {for (var i = 0; i < craft.length; i++) craft[i]: i};
    craft.sort((a, b) {
      final d = distance(a).compareTo(distance(b));
      return d != 0 ? d : order[a]!.compareTo(order[b]!);
    });
    return [...craft, ...mind];
  }

  /// The Craft build that Learn opens in for [year]: the band that holds it, else the nearest band.
  String? learnSlug(int? year) {
    if (bands.isEmpty) return null;
    final y = year ?? bands.first.minYear;
    CraftBand? best;
    var bestD = 1 << 30;
    for (final b in bands) {
      final d = y < b.minYear ? b.minYear - y : (y > b.maxYear ? y - b.maxYear : 0);
      if (d < bestD) {
        bestD = d;
        best = b;
      }
    }
    return best?.slug;
  }
}

/// True when the homepage rule hides game [gameId] of this build ([show], default [shownStates]), so a game page must
/// not offer it (the other-games strip, the move to another game for the next topic). Matched by id, also through
/// [renamedGameIds], and by [kind] when given. A game whose state is not known ([catalog] null: not read yet, or failed;
/// or no matching entry) counts as `backlog`, the same rule as in the menu ([CatalogGame.showState]). The caller keeps the game on screen and Learn itself.
bool hiddenByCatalog(WebCatalog? catalog, String gameId, {Set<String>? show, String? kind}) {
  final shown = show ?? shownStates();
  final id = renamedGameIds[gameId] ?? gameId;
  final known = [
    for (final g in catalog?.games ?? const <CatalogGame>[])
      if ((kind == null || g.kind == kind) && (g.gameId == gameId || (renamedGameIds[g.gameId] ?? g.gameId) == id)) g,
  ];
  if (known.isEmpty) return !shown.contains('backlog');
  return !known.any((g) => g.visibleIn(shown));
}

Future<WebCatalog?>? _catalogOnce;

/// The site's catalog. One read per page, shared by every caller (the bar and the flow both ask); a failed read is
/// tried again on the next call.
Future<WebCatalog?> loadWebCatalog() {
  final cached = _catalogOnce;
  if (cached != null) return cached;
  final read = _readWebCatalog();
  _catalogOnce = read;
  read.then((c) {
    if (c == null && identical(_catalogOnce, read)) _catalogOnce = null;
  });
  return read;
}

Future<WebCatalog?> _readWebCatalog() async {
  try {
    final text = await fetchText('/catalog.json');
    return text == null ? null : WebCatalog.fromJson(jsonDecode(text));
  } on Object {
    return null;
  }
}

/// The public address of a game: `/<slug>/#/...` (the slug of a catalog game is its address; the server picks the build).
String webGameUrl(CatalogGame g, {String? subject, int? year, String? topic}) {
  final tail = (subject != null && year != null && topic != null) ? '/$subject/$year/$topic' : '';
  return g.isCraft ? '/${g.slug}/#/play/${g.gameId}$tail' : '/${g.slug}/#/game/${g.gameId}';
}

/// The address of Learn (the Quick quiz): `/learn/`. [slug] is not used any more (kept so callers do not change).
String webLearnUrl(String slug, {String? subject, int? year, String? topic}) {
  final tail = (subject != null && year != null && topic != null) ? '/$subject/$year/$topic' : '';
  return '/learn/#/learn$tail';
}
