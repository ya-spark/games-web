// What the web product remembers in the browser (W6). Pure Dart (no browser imports) so it can be unit tested; the
// browser read and write is in web_state.dart. The same JSON is read and written by site/progress.js on the landing
// page, so keep the two in step:
//   {"v":1,"year":3,"topics":{"maths/3/money":"known","english/3/spelling":"practising"},
//    "last":{"game":"memory_match","topic":"maths/3/money"},"byGame":{"memory_match":"maths/3/money"},
//    "lessons":{"maths/7/fractions_ratios":{"v":1,"s":true,"l":3}}}   (version read to the end, skipped, last section)
// Every read is tolerant: bad JSON, a wrong version or an odd value gives an empty state, never an error, and topic
// ids that a build does not know are simply never looked up.
import 'dart:convert';

/// Game ids that were renamed (owner, 2026-11-22: a game's id is its name): old id to new id. Kept in step with
/// `renamedGameIds` in game_core (this file stays free of imports so every family can use it). A saved state under an
/// old id is read as the new one; the new id wins when both are present. The next save writes the new id only.
const Map<String, String> renamedGameIds = {
  'equation_builder': 'bridge_builder',
  'series_builder': 'domino_chain',
  'snake': 'parcel_train',
  'runner': 'wind_up_dash',
  'true_false': 'judge_bot',
};

/// fresh: never opened; practising: opened in a game; known: mastered, the star is lit (every difficulty the game offers
/// passed, 8 of the last 10 each: [activityMastered]); skipped: the student ticked "I know this" (a plain tick, no
/// questions, no star, no achievement; Auto select leaves it out until it is unticked). Owner, 21 Dec 2026.
enum TopicStatus { fresh, practising, known, skipped }

String topicKey(String subject, int year, String topic) => '$subject/$year/$topic';

/// What this browser did with one topic's lesson. Reading a lesson earns nothing; a topic opens its lesson first until
/// it was read to the end or skipped once.
class LessonMark {
  LessonMark({this.seen = 0, this.skipped = false, this.last = 0});
  int seen;
  bool skipped;
  int last;
  bool get opensFirst => seen == 0 && !skipped;

  /// Read to the end before, and the lesson has changed since: a small "Lesson updated" dot (it never forces it open).
  bool updatedFor(int version) => seen > 0 && version > seen;
}

/// A topic of the active year, in teaching order.
class TopicRef {
  const TopicRef(this.subject, this.year, this.id, this.title);
  final String subject;
  final int year;
  final String id;
  final String title;
  String get key => topicKey(subject, year, id);
}

class WebState {
  WebState({
    this.year,
    Map<String, TopicStatus>? topics,
    Map<String, String>? byGame,
    this.lastGame,
    this.lastTopic,
    Map<String, LessonMark>? lessons,
  })  : topics = topics ?? <String, TopicStatus>{},
        byGame = byGame ?? <String, String>{},
        lessons = lessons ?? <String, LessonMark>{};

  static const int version = 1;
  static const String storageKey = 'amc.state';

  /// The active year (0 = Foundation, 1 to 12), or null until the person has chosen one.
  int? year;
  final Map<String, TopicStatus> topics;

  /// The last topic key played in each game, by game id.
  final Map<String, String> byGame;

  /// Lesson state by topic key. A topic with no entry has never had its lesson opened.
  final Map<String, LessonMark> lessons;
  String? lastGame;
  String? lastTopic;

  factory WebState.parse(String? raw) {
    if (raw == null || raw.isEmpty) return WebState();
    try {
      final j = jsonDecode(raw);
      if (j is! Map || j['v'] != version) return WebState();
      final s = WebState();
      final y = j['year'];
      if (y is int && y >= 0 && y <= 12) s.year = y;
      final t = j['topics'];
      if (t is Map) {
        t.forEach((k, v) {
          if (k is String && v == 'known') s.topics[k] = TopicStatus.known;
          if (k is String && v == 'practising') s.topics[k] = TopicStatus.practising;
          if (k is String && v == 'skipped') s.topics[k] = TopicStatus.skipped;
        });
      }
      final b = j['byGame'];
      if (b is Map) {
        b.forEach((k, v) {
          if (k is String && v is String && !renamedGameIds.containsKey(k)) s.byGame[k] = v;
        });
        // renamed games: the old entry only fills in when the new id has none
        b.forEach((k, v) {
          final to = k is String ? renamedGameIds[k] : null;
          if (to != null && v is String) s.byGame.putIfAbsent(to, () => v);
        });
      }
      final ls = j['lessons'];
      if (ls is Map) {
        ls.forEach((k, v) {
          if (k is! String || v is! Map) return;
          int n(Object? x) => x is int && x >= 0 ? x : 0;
          s.lessons[k] = LessonMark(seen: n(v['v']), skipped: v['s'] == true, last: n(v['l']));
        });
      }
      final l = j['last'];
      if (l is Map) {
        if (l['game'] is String) s.lastGame = renamedGameIds[l['game']] ?? l['game'] as String;
        if (l['topic'] is String) s.lastTopic = l['topic'] as String;
      }
      return s;
    } on Object {
      return WebState();
    }
  }

  String encode() => jsonEncode({
        'v': version,
        if (year != null) 'year': year,
        'topics': {
          for (final e in topics.entries)
            if (e.value != TopicStatus.fresh) e.key: e.value.name,
        },
        if (lastGame != null || lastTopic != null)
          'last': {
            if (lastGame != null) 'game': lastGame,
            if (lastTopic != null) 'topic': lastTopic,
          },
        'byGame': byGame,
        if (lessons.isNotEmpty)
          'lessons': {
            for (final e in lessons.entries)
              e.key: {'v': e.value.seen, if (e.value.skipped) 's': true, 'l': e.value.last},
          },
      });

  TopicStatus statusOf(String key) => topics[key] ?? TopicStatus.fresh;

  /// Nothing left to do here for now: known (mastered) or skipped ("I know this").
  bool isDone(String key) => statusOf(key) == TopicStatus.known || statusOf(key) == TopicStatus.skipped;

  void setStatus(String key, TopicStatus status) {
    if (status == TopicStatus.fresh) {
      topics.remove(key);
    } else {
      topics[key] = status;
    }
  }

  /// Records that [topic] was opened in [game]: a fresh topic becomes `practising` (known and skipped stay as they are).
  void played(String game, String topic) {
    lastGame = game;
    lastTopic = topic;
    byGame[game] = topic;
    if (statusOf(topic) == TopicStatus.fresh) topics[topic] = TopicStatus.practising;
  }
}

/// The topic to open when none is asked for: the one this game was last played with if it is still listed and not
/// known or skipped, else the first such topic. Null when every topic is known or skipped (or there are none).
TopicRef? defaultTopic(List<TopicRef> ordered, WebState s, {String? game}) {
  final byKey = {for (final t in ordered) t.key: t};
  final mine = game == null ? null : byKey[s.byGame[game]];
  if (mine != null && !s.isDone(mine.key)) return mine;
  for (final t in ordered) {
    if (!s.isDone(t.key)) return t;
  }
  return null;
}

/// The next topic after [key] that is not known or skipped, or null when there is none after it (it wraps to the start).
TopicRef? nextTopic(List<TopicRef> ordered, String key, WebState s) {
  final i = ordered.indexWhere((t) => t.key == key);
  for (var n = 1; n <= ordered.length; n++) {
    final t = ordered[(i + n) % ordered.length];
    if (t.key != key && !s.isDone(t.key)) return t;
  }
  return null;
}

/// Every topic is known or skipped: nothing left to open.
bool allKnown(List<TopicRef> ordered, WebState s) => ordered.isNotEmpty && ordered.every((t) => s.isDone(t.key));

/// "Topic 3 of 12": the 1-based position of [key] in [ordered], or null if it is not listed.
String? topicPosition(List<TopicRef> ordered, String? key) {
  final i = ordered.indexWhere((t) => t.key == key);
  return i < 0 ? null : 'Topic ${i + 1} of ${ordered.length}';
}
