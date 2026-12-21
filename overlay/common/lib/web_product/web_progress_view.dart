// What the side panel shows (W7), read from what the browser already holds. Pure Dart (the reader is passed in), so it is
// unit tested on the VM. Nothing here names a year or a topic: counts only.
//   all games : stars lit (topics mastered, known in `amc.state`), topics started, coins (`amc.coins`, only when present),
//               the five achievements below ("Proved it" went with the "I know this" check, 21 Dec 2026)
//   this game : best score (`amc.best.<gameId>`)
import 'dart:convert';

import 'package:game_core/engine/content/auto_select.dart';

import 'web_state_model.dart';

class Achievement {
  const Achievement(this.id, this.label, this.earned);
  final String id;
  final String label;
  final bool earned;
}

const String bestKeyPrefix = 'amc.best.';
const String coinsKey = 'amc.coins';

/// Auto select and difficulty progress (game_core `AutoProgress`): one JSON blob, this device only.
const String autoKey = 'amc.auto';

/// The difficulty selector (Auto select, easy, medium, hard), saved in this browser.
const String difficultyKey = 'amc.difficulty';

/// Days in a row with a finished round: `{"d":"YYYY-MM-DD","n":3}` (web_flow.dart writes it).
const String streakKey = 'amc.streak';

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

/// The streak in days from `amc.streak`, or 0 when absent, odd, or last played before yesterday.
int readStreak(String? raw, DateTime now) {
  if (raw == null || raw.isEmpty) return 0;
  try {
    final j = jsonDecode(raw);
    if (j is! Map || j['d'] is! String || j['n'] is! int) return 0;
    String day(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final today = DateTime(now.year, now.month, now.day);
    final last = j['d'] as String;
    if (last != day(today) && last != day(today.subtract(const Duration(days: 1)))) return 0;
    final n = j['n'] as int;
    return n > 0 ? n : 0;
  } on Object {
    return 0;
  }
}

class WebProgressView {
  const WebProgressView({
    this.stars = 0,
    this.started = 0,
    this.coins,
    this.fullTopic = false,
    this.yearDone = false,
    this.doneEasy = 0,
    this.doneMedium = 0,
    this.doneHard = 0,
    this.streakDays = 0,
  });

  /// Activities passed at each difficulty (8 of any 10 right in a row), from `amc.auto`.
  final int doneEasy;
  final int doneMedium;
  final int doneHard;

  /// Days in a row with a finished round (0 when none or the streak is older than yesterday).
  final int streakDays;

  /// Topics marked known: one lit star each.
  final int stars;

  /// Topics practised or known (a star lit or half lit); a skipped one is not counted.
  final int started;
  final int? coins;
  final bool fullTopic;
  final bool yearDone;

  /// [yearTopicKeys]: every topic key of the year on screen (empty when the page does not know them).
  factory WebProgressView.read(String? Function(String key) get, {List<String> yearTopicKeys = const []}) {
    final s = WebState.parse(get(WebState.storageKey));
    final known = {for (final e in s.topics.entries) if (e.value == TopicStatus.known) e.key};
    final auto = AutoProgress.parse(get(autoKey)).byActivity.values;
    return WebProgressView(
      doneEasy: auto.where((a) => a.easy.complete).length,
      doneMedium: auto.where((a) => a.medium.complete).length,
      doneHard: auto.where((a) => a.hard.complete).length,
      streakDays: readStreak(get(streakKey), DateTime.now()),
      stars: known.length,
      started: s.topics.values.where((v) => v != TopicStatus.skipped).length,
      coins: parseCoins(get(coinsKey)),
      // a full topic: marked known AND its lesson read to the end
      fullTopic: known.any((k) => (s.lessons[k]?.seen ?? 0) > 0),
      yearDone: yearTopicKeys.isNotEmpty && yearTopicKeys.every(known.contains),
    );
  }

  /// The five derived achievements, in this order (no storage of their own).
  List<Achievement> get achievements => [
        Achievement('first_star', 'First star', stars >= 1),
        Achievement('five_stars', 'Five stars', stars >= 5),
        Achievement('ten_stars', 'Ten stars', stars >= 10),
        Achievement('full_topic', 'A full topic', fullTopic),
        Achievement('year_done', 'A year done', yearDone),
      ];

  int get earned => achievements.where((a) => a.earned).length;
}

/// The star lights (owner, 21 Dec 2026: "passing Easy, Medium and Hard lights the topic star"): every difficulty
/// [offer] offers is settled (passed with 8 of the last 10, or below a passed harder one) and at least one is passed.
/// With no [offer] (the game is not known) all three count, so it is the same as passing hard.
bool activityMastered(ActivityProgress p, ActivityOffer? offer) {
  final offered = [for (final d in Difficulty.values) if (offer == null || offer.offers(d)) d];
  return offered.isNotEmpty && offered.every(p.settled) && offered.any((d) => p.of(d).complete);
}
