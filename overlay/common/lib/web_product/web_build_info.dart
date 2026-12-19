// The versions shown at the bottom of the left panel (owner, 2026-12-19): app, games and site commits of this build,
// read from the build's own `build-info.json` (written by scripts/build_game.sh next to index.html). Replaces the small
// fixed badge that was drawn over the page corner. Pure parsing here; the one fetch is cached for the page's life.
import 'dart:convert';

import 'web_platform.dart';

class WebBuildInfo {
  const WebBuildInfo({this.app, this.games, this.site});

  /// Seven-character commit ids (null when unknown).
  final String? app;
  final String? games;
  final String? site;

  bool get isEmpty => app == null && games == null && site == null;

  factory WebBuildInfo.parse(String? raw) {
    if (raw == null || raw.isEmpty) return const WebBuildInfo();
    try {
      final j = jsonDecode(raw);
      if (j is! Map) return const WebBuildInfo();
      String? short(Object? v) => v is String && v.isNotEmpty && v != 'unknown' ? (v.length > 7 ? v.substring(0, 7) : v) : null;
      return WebBuildInfo(app: short(j['appCommit']), games: short(j['gamesCommit']), site: short(j['gamesWebCommit']));
    } on Object {
      return const WebBuildInfo();
    }
  }

  static Future<WebBuildInfo>? _cached;

  /// The info of this build (relative to the page's base address, so each game reads its own). Empty when unreadable.
  static Future<WebBuildInfo> load() => _cached ??= fetchText('build-info.json').then(WebBuildInfo.parse);
}
