// The web side of the results screen (B-20 point 5): which game comes next for the child's year, and where the stars of a
// finished round are kept. Shared by the Craft and Mind shells; a game only sees the RoundFlow of game_core.
//
// What is written in the browser (plain keys, this device only, nothing is sent):
//   amc.stars.<gameId>  best star count of the game, 1 to 3
//   amc.best.<gameId>   best score of the game (same key and meaning as BrowserProgress.bestPrefix)
//   amc.streak          {"d":"YYYY-MM-DD","n":3}  days in a row with a finished round
// The landing cards and My stars read these. The old id of a renamed game is written too when the catalog still uses it.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:game_core/engine/engine.dart' show NextTopicProposal;
import 'package:game_core/kit/kit.dart' show RoundFlow;

import 'web_ads.dart';
import 'web_catalog.dart';
import 'web_platform.dart';
import 'web_state_model.dart' show renamedGameIds;

/// Keeps one finished round. Pure apart from [storageGet] and [storageSet]. Returns the streak line.
String? recordWebRound({required String gameId, required int stars, int? score, DateTime? now, Iterable<String> alsoIds = const []}) {
  final ids = {gameId, ...alsoIds};
  for (final id in ids) {
    final oldStars = int.tryParse(storageGet('amc.stars.$id') ?? '') ?? 0;
    if (stars > oldStars) storageSet('amc.stars.$id', '$stars');
    if (score != null) {
      final oldBest = int.tryParse(storageGet('amc.best.$id') ?? '') ?? 0;
      if (score > oldBest) storageSet('amc.best.$id', '$score');
    }
  }
  return _touchStreak(now ?? DateTime.now());
}

String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String? _touchStreak(DateTime now) {
  var n = 1;
  final today = _day(now);
  try {
    final raw = storageGet('amc.streak');
    if (raw != null) {
      final j = jsonDecode(raw);
      if (j is Map && j['d'] is String && j['n'] is int) {
        final last = j['d'] as String;
        final yesterday = _day(DateTime(now.year, now.month, now.day).subtract(const Duration(days: 1)));
        if (last == today) {
          n = j['n'] as int;
        } else if (last == yesterday) {
          n = (j['n'] as int) + 1;
        }
      }
    }
  } on Object {
    n = 1;
  }
  storageSet('amc.streak', jsonEncode({'d': today, 'n': n}));
  return n >= 2 ? 'Streak: $n days in a row' : 'Day 1 of your streak. Come back tomorrow!';
}

/// The game after [currentId] in [catalog] order for [year] (games with nothing for the year, and games the homepage rule
/// hides, are not in the list: [WebCatalog.sorted]), or null.
CatalogGame? pickNextGame(WebCatalog catalog, int? year, String currentId) {
  final cur = renamedGameIds[currentId] ?? currentId;
  final list = catalog.sorted(year);
  if (list.isEmpty) return null;
  bool same(CatalogGame g) => g.gameId == currentId || (renamedGameIds[g.gameId] ?? g.gameId) == cur;
  final i = list.indexWhere(same);
  for (var n = 1; n <= list.length; n++) {
    final g = list[(i + n) % list.length];
    if (!same(g)) return g;
  }
  return null;
}

class WebRoundFlow extends RoundFlow {
  WebRoundFlow({
    required this.currentGameId,
    required this.year,
    required this.onOpen,
    this.onAgain,
    this.proposalOf,
    this.onProposalGo,
    this.onProposalStop,
    this.onProposalShown,
    this.startAtOnce = false,
    this.keepsStars = true,
    this.onRoundNotKept,
    this.fallback = const [],
  }) {
    loadWebCatalog().then((c) {
      _catalog = c ?? WebCatalog(fallback, const []);
      _next = pickNextGame(_catalog!, year(), currentGameId);
      notifyListeners();
    });
  }

  /// False for Revise and Timed test rounds: they never touch the stars, best score or streak; the shell records them
  /// in the student report instead ([onRoundNotKept]).
  final bool keepsStars;
  final VoidCallback? onRoundNotKept;

  final String currentGameId;
  final int? Function() year;

  /// Opens the next game (the shell switches in place or opens the other page).
  final void Function(CatalogGame game) onOpen;

  /// Starts another round of the same game; null when the game restarts itself.
  final VoidCallback? onAgain;
  final List<CatalogGame> fallback;

  /// The one next-topic proposal of the round on screen (game_core `planNextTopic`), or null while no difficulty was
  /// passed. Null callbacks: the shell has no topics (the puzzle games).
  final NextTopicProposal? Function()? proposalOf;
  final VoidCallback? onProposalGo;
  final VoidCallback? onProposalStop;
  final VoidCallback? onProposalShown;

  /// The round was started by the next-topic countdown: the game skips its intro ([RoundFlow.startAtOnce]).
  @override
  final bool startAtOnce;

  WebCatalog? _catalog;
  CatalogGame? _next;

  @override
  String? get nextGameTitle => _next?.title;

  @override
  NextTopicProposal? get proposal => proposalOf?.call();

  @override
  void proposalGo() => onProposalGo?.call();

  @override
  void proposalStop() => onProposalStop?.call();

  @override
  void proposalShown() => onProposalShown?.call();

  @override
  bool get canPlayAgain => onAgain != null;

  @override
  void playNext() {
    final g = _next;
    if (g != null) onOpen(g);
  }

  @override
  void playAgain() => onAgain?.call();

  @override
  void resultsClosed() => setWebRoundOver(false);

  @override
  String? recordRound({required String gameId, required int stars, int? score}) {
    setWebRoundOver(true);
    if (!keepsStars) {
      onRoundNotKept?.call();
      return null;
    }
    final also = <String>[];
    for (final g in _catalog?.games ?? const <CatalogGame>[]) {
      if (g.gameId != gameId && (renamedGameIds[g.gameId] ?? g.gameId) == (renamedGameIds[gameId] ?? gameId)) also.add(g.gameId);
    }
    return recordWebRound(gameId: gameId, stars: stars, score: score, alsoIds: also);
  }
}
