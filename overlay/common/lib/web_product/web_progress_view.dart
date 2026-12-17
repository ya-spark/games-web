// What the side panel shows (W7), read from what the browser already holds. Pure Dart (the reader is passed in), so it is
// unit tested on the VM. Nothing here names a year or a topic: counts only.
//   all games : stars lit (topics marked known in `amc.state`), topics started, coins (`amc.coins`, only when present),
//               the six achievements below
//   this game : best score (`amc.best.<gameId>`)
import 'dart:convert';

import 'web_state_model.dart';

class Achievement {
  const Achievement(this.id, this.label, this.earned);
  final String id;
  final String label;
  final bool earned;
}

/// The key of the flag set when the "I know this" check is passed once (the shell writes it).
const String provedKey = 'amc.proved';
const String bestKeyPrefix = 'amc.best.';
const String coinsKey = 'amc.coins';

/// Coins from `amc.coins`: a plain number or `{"v":1,"balance":N}`. Anything else (or absent) is null: no chip, no 0.
int? parseCoins(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  final n = int.tryParse(raw.trim());
  if (n != null) return n < 0 ? null : n;
  try {
    final j = jsonDecode(raw);
    if (j is Map) {
      final b = j['balance'];
      if (b is int && b >= 0) return b;
    }
  } on Object {
    // not ours
  }
  return null;
}

/// The saved best score of [gameId], or null when none (or not a positive whole number).
int? readBest(String? Function(String key) get, String gameId) {
  final v = int.tryParse(get('$bestKeyPrefix$gameId') ?? '');
  return v != null && v > 0 ? v : null;
}

class WebProgressView {
  const WebProgressView({
    this.stars = 0,
    this.started = 0,
    this.coins,
    this.fullTopic = false,
    this.yearDone = false,
    this.proved = false,
  });

  /// Topics marked known: one lit star each.
  final int stars;

  /// Topics practised or known (a star lit or half lit).
  final int started;
  final int? coins;
  final bool fullTopic;
  final bool yearDone;
  final bool proved;

  /// [yearTopicKeys]: every topic key of the year on screen (empty when the page does not know them).
  factory WebProgressView.read(String? Function(String key) get, {List<String> yearTopicKeys = const []}) {
    final s = WebState.parse(get(WebState.storageKey));
    final known = {for (final e in s.topics.entries) if (e.value == TopicStatus.known) e.key};
    return WebProgressView(
      stars: known.length,
      started: s.topics.length,
      coins: parseCoins(get(coinsKey)),
      // a full topic: marked known AND its lesson read to the end
      fullTopic: known.any((k) => (s.lessons[k]?.seen ?? 0) > 0),
      yearDone: yearTopicKeys.isNotEmpty && yearTopicKeys.every(known.contains),
      proved: get(provedKey) == '1',
    );
  }

  /// The six derived achievements, in this order (no storage of their own).
  List<Achievement> get achievements => [
        Achievement('first_star', 'First star', stars >= 1),
        Achievement('five_stars', 'Five stars', stars >= 5),
        Achievement('ten_stars', 'Ten stars', stars >= 10),
        Achievement('full_topic', 'A full topic', fullTopic),
        Achievement('year_done', 'A year done', yearDone),
        Achievement('proved', 'Proved it', proved),
      ];

  int get earned => achievements.where((a) => a.earned).length;
}
