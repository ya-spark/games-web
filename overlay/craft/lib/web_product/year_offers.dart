// ignore_for_file: depend_on_referenced_packages
// What a year holds, without its questions. The questions of Year 7 or 8 are about 5 MB in 80 to 95 files; a round needs
// one of them. So the build counts, per year, which activity sits in which pack, how many questions of it every game can
// play and which lessons there are, and writes `offers_<year>.json` (a few KB) next to the packs
// (test/web_minigames_test.dart). The shell picks the activity, the difficulty and the menus from these counts, starts
// the round as soon as that one pack is here, and the rest of the year follows in the background (lazy_packs.dart).
import 'dart:convert';

import 'package:game_core/engine/engine.dart';

/// The questions of one activity a game can play: [playable] by the game's own rule (`MiniGame.canPlay`), and those
/// counted for Auto select per difficulty (easy, medium, hard).
class OfferCount {
  const OfferCount(this.playable, this.easy, this.medium, this.hard);
  final int playable;
  final int easy;
  final int medium;
  final int hard;
}

/// Counts what [game] can play of [open] in [year], by topic key. Learn ([isQuiz]) counts for Auto select by question
/// type only (it plays what its types allow); every other game by `canPlay`.
Map<String, OfferCount> countOffers(MiniGame game, int year, Iterable<PoolItem> open, {required bool isQuiz}) {
  final counts = <String, List<int>>{};
  for (final p in open) {
    if (p.year != year) continue;
    final can = game.canPlay(p);
    final auto = isQuiz ? game.itemTypes.contains(p.item.type) : can;
    if (!can && !auto) continue;
    final c = counts['${p.subject}/$year/${p.topic}'] ??= [0, 0, 0, 0];
    if (can) c[0]++;
    final d = auto ? Difficulty.fromItem(p.item.difficulty) : null;
    if (d != null) c[1 + d.index]++;
  }
  return {for (final e in counts.entries) e.key: OfferCount(e.value[0], e.value[1], e.value[2], e.value[3])};
}

class YearOffers {
  const YearOffers({required this.year, required this.packs, required this.lessons, required this.games});

  final int year;

  /// The packs of each topic key.
  final Map<String, List<String>> packs;

  /// The version of the lesson of each topic key that has one.
  final Map<String, int> lessons;

  /// By game id, then topic key.
  final Map<String, Map<String, OfferCount>> games;

  /// Counts [year] of [open]. [games] are the build's games, [quizId] the one that counts by type.
  factory YearOffers.count(int year, List<PoolItem> open, Iterable<MiniGame> games,
      {required String quizId, Map<String, int> lessons = const {}}) {
    final packs = <String, List<String>>{};
    for (final p in open) {
      if (p.year != year) continue;
      final l = packs['${p.subject}/$year/${p.topic}'] ??= [];
      if (!l.contains(p.packId)) l.add(p.packId);
    }
    return YearOffers(year: year, packs: packs, lessons: lessons, games: {
      for (final g in games) g.id: countOffers(g, year, open, isQuiz: g.id == quizId),
    });
  }

  String encode() => jsonEncode({
        'v': 1,
        'year': year,
        'packs': packs,
        'lessons': lessons,
        'games': {
          for (final g in games.entries)
            g.key: {for (final c in g.value.entries) c.key: [c.value.playable, c.value.easy, c.value.medium, c.value.hard]},
        },
      });

  /// Null when [raw] is not a table of [year]: the year is then read whole, as without a table.
  static YearOffers? parse(String raw, int year) {
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      if (j['v'] != 1 || j['year'] != year) return null;
      final packs = (j['packs'] as Map<String, dynamic>).map((k, v) => MapEntry(k, (v as List).cast<String>().toList()));
      if (packs.isEmpty) return null;
      return YearOffers(
        year: year,
        packs: packs,
        lessons: (j['lessons'] as Map<String, dynamic>).map((k, v) => MapEntry(k, v as int)),
        games: (j['games'] as Map<String, dynamic>).map((g, t) => MapEntry(
            g,
            (t as Map<String, dynamic>).map((k, v) {
              final c = (v as List).cast<int>();
              return MapEntry(k, OfferCount(c[0], c[1], c[2], c[3]));
            }))),
      );
    } on Object {
      return null;
    }
  }
}
