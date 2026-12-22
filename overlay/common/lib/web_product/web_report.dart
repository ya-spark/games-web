// The student report (owner, 21 Dec 2026): what was played, when, and each answer, kept ON THIS DEVICE ONLY in three
// localStorage keys. Nothing is sent anywhere and no name or other personal detail is stored. The page /report.html
// (games-web/site/report.js) reads them; keep the shapes in step with it.
//   amc.log    : list of answers, oldest first, at most [maxLogRecords]:
//                {"t":ms,"g":game,"k":"maths/7/topic","d":1|2|3,"i":item id,"q":question,"a":chosen|null,
//                 "c":right answer|null,"r":1|0,"ms":time to answer|null,"h":1 hinted,"o":1 timed out,"p":1 "I know this" check,
//                 "f":"revise"|"timed" (absent: practice)}
//   amc.active : seconds of active play per local hour {"2026-12-21T09": 840} (see [ActiveClock])
//   amc.activeAct : seconds per local day and activity {"2026-12-21": {"maths/7/topic": 300}}
//   amc.done   : list of completions, oldest first, at most [maxDoneRecords]:
//                {"t":ms,"e":"difficulty"|"known"|"round"|"check","g":game,"k":topic key|null,"d":1|2|3|null,
//                 "n":right,"of":asked,"s":score|null,"st":stars|null,"ok":1|0 (check passed),"f":as above}
// Pure Dart (the storage reader and writer are passed in), so it is unit tested on the VM.
import 'dart:convert';

import 'package:game_core/engine/content/models.dart';
import 'package:game_core/engine/content/progress.dart';

const String reportLogKey = 'amc.log';
const String reportActiveKey = 'amc.active';
const String reportActiveActKey = 'amc.activeAct';
const String reportDoneKey = 'amc.done';

/// Every key of the report (read by the /report page).
const List<String> reportKeys = [reportLogKey, reportActiveKey, reportActiveActKey, reportDoneKey];

const int maxLogRecords = 5000;
const int maxDoneRecords = 2000;

/// Hours and days older than this are dropped from the active time (the report shows 12 months at most).
const int keepActiveDays = 400;

typedef StoreGet = String? Function(String key);
typedef StoreSet = void Function(String key, String value);

String _cut(String s, int max) {
  final t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return t.length <= max ? t : '${t.substring(0, max - 1)}…';
}

String? _cutOrNull(String? s, int max) => s == null || s.trim().isEmpty ? null : _cut(s, max);

/// The question text of [item] as a short line ("{{1}}" gaps of a cloze become "___").
String? promptOf(ContentItem item) {
  final j = item.json;
  final p = j['prompt'] ?? j['text'] ?? j['hint'];
  if (p is! String) return null;
  return _cut(p.replaceAll(RegExp(r'\{\{\s*\w+\s*\}\}'), '___'), 160);
}

/// The right answer of [item] as text, or null when the item type has no short answer (sorting into groups).
String? rightAnswerOf(ContentItem item) {
  final j = item.json;
  try {
    switch (j['type']) {
      case 'mcq':
        final opts = j['options'];
        final c = j['correct'];
        if (opts is! List) return null;
        final idx = c is int ? [c] : (c is List ? c.whereType<int>().toList() : const <int>[]);
        final picked = [for (final i in idx) if (i >= 0 && i < opts.length) '${opts[i]}'];
        return picked.isEmpty ? null : _cut(picked.join(', '), 100);
      case 'numeric':
        final a = j['answer'];
        if (a == null) return null;
        final unit = j['unit'];
        return _cut(unit is String && unit.isNotEmpty ? '$a $unit' : '$a', 100);
      case 'word':
        final a = j['answer'];
        return a is String ? _cut(a, 100) : null;
      case 'series':
        final s = j['steps'];
        return s is List ? _cut(s.join(' → '), 100) : null;
      case 'pairs':
        final p = j['pairs'];
        if (p is! List) return null;
        return _cut([for (final x in p) if (x is Map) '${x['left']} = ${x['right']}'].join('; '), 100);
      case 'cloze':
        final g = j['gaps'];
        if (g is! Map) return null;
        final keys = g.keys.map((k) => '$k').toList()..sort();
        return _cut([
          for (final k in keys) (g[k] is List && (g[k] as List).isNotEmpty) ? '${(g[k] as List).first}' : '${g[k]}',
        ].join(', '), 100);
    }
  } on Object {
    return null;
  }
  return null;
}

List<Map<String, dynamic>> _readList(StoreGet get, String key) {
  try {
    final j = jsonDecode(get(key) ?? '[]');
    if (j is List) return [for (final e in j) if (e is Map<String, dynamic>) e];
  } on Object {
    // odd data: start again
  }
  return [];
}

Map<String, dynamic> _readMap(StoreGet get, String key) {
  try {
    final j = jsonDecode(get(key) ?? '{}');
    if (j is Map<String, dynamic>) return j;
  } on Object {
    // odd data: start again
  }
  return {};
}

void _appendCapped(StoreGet get, StoreSet set, String key, Map<String, dynamic> rec, int max) {
  final l = _readList(get, key)..add(rec);
  final from = l.length > max ? l.length - max : 0;
  set(key, jsonEncode(from == 0 ? l : l.sublist(from)));
}

/// One answer into `amc.log`. [chosen], [shown] and [expected] come from the game when it reports them (game_core
/// `AnswerResult`); otherwise the question and right answer are read from the item and the chosen answer is null.
void logAnswer(
  StoreGet get,
  StoreSet set, {
  required DateTime at,
  required String gameId,
  required PoolItem item,
  required bool correct,
  String? chosen,
  String? shown,
  String? expected,
  int? timeMs,
  bool hinted = false,
  bool timedOut = false,
  bool check = false,
  String? flow,
}) {
  int? d;
  try {
    d = item.item.difficulty;
  } on Object {
    d = null;
  }
  final rec = <String, dynamic>{
    't': at.millisecondsSinceEpoch,
    'g': gameId,
    'k': topicKey(item.subject, item.year, item.topic),
    'd': d,
    'i': item.id,
    'q': _cutOrNull(shown, 160) ?? promptOf(item.item),
    'a': _cutOrNull(chosen, 100),
    'c': _cutOrNull(expected, 100) ?? rightAnswerOf(item.item),
    'r': correct ? 1 : 0,
    'ms': timeMs,
    if (hinted) 'h': 1,
    if (timedOut) 'o': 1,
    if (check) 'p': 1,
    'f': ?flow,
  };
  _appendCapped(get, set, reportLogKey, rec, maxLogRecords);
}

/// Kinds of completion in `amc.done`.
abstract final class DoneKind {
  /// A difficulty of an activity was passed (Auto select's pass rule).
  static const String difficulty = 'difficulty';

  /// A topic was marked known ("I know this").
  static const String known = 'known';

  /// A round was played to its end.
  static const String round = 'round';

  /// The "I know this" check was taken (passed or not).
  static const String check = 'check';
}

void logDone(
  StoreGet get,
  StoreSet set, {
  required DateTime at,
  required String kind,
  required String gameId,
  String? topic,
  int? difficulty,
  int? right,
  int? asked,
  int? score,
  int? stars,
  bool? passed,
  String? flow,
}) {
  final rec = <String, dynamic>{
    't': at.millisecondsSinceEpoch,
    'e': kind,
    'g': gameId,
    'k': topic,
    'd': difficulty,
    'n': right,
    'of': asked,
    's': score,
    'st': stars,
    'ok': passed == null ? null : (passed ? 1 : 0),
    'f': flow,
  }..removeWhere((k, v) => v == null && k != 'k' && k != 'd');
  _appendCapped(get, set, reportDoneKey, rec, maxDoneRecords);
}

String _two(int n) => n.toString().padLeft(2, '0');

/// The local hour bucket of [t]: "YYYY-MM-DDTHH".
String hourKey(DateTime t) => '${t.year}-${_two(t.month)}-${_two(t.day)}T${_two(t.hour)}';

/// The local day of [t]: "YYYY-MM-DD".
String dayKey(DateTime t) => '${t.year}-${_two(t.month)}-${_two(t.day)}';

/// Counts active seconds: only while the page is visible AND there was input (pointer, key, touch) in the last
/// [idle]. Call [tick] every few seconds; it returns the seconds to add (never more than [maxStep] at once, so a
/// sleeping laptop or a throttled background tab adds nothing odd).
class ActiveClock {
  ActiveClock({this.idle = const Duration(seconds: 60), this.maxStep = const Duration(seconds: 15)});
  final Duration idle;
  final Duration maxStep;
  DateTime? _lastTick;
  DateTime? _lastInput;

  void input(DateTime now) => _lastInput = now;

  int tick(DateTime now, {required bool visible}) {
    final prev = _lastTick;
    _lastTick = now;
    final li = _lastInput;
    if (prev == null || !visible || li == null) return 0;
    if (now.difference(li) > idle) return 0;
    final step = now.difference(prev);
    if (step.isNegative || step > maxStep) return 0;
    return step.inSeconds;
  }
}

/// Adds [seconds] at [now] to `amc.active` (by hour) and, when [activity] is known, to `amc.activeAct` (by day). Old
/// hours and days (over [keepActiveDays]) are dropped.
void addActiveSeconds(StoreGet get, StoreSet set, DateTime now, int seconds, {String? activity}) {
  if (seconds <= 0) return;
  final cutDay = dayKey(now.subtract(const Duration(days: keepActiveDays)));
  final h = _readMap(get, reportActiveKey);
  final hk = hourKey(now);
  final cur = h[hk];
  h[hk] = (cur is num ? cur.toInt() : 0) + seconds;
  h.removeWhere((k, _) => k.compareTo(cutDay) < 0);
  set(reportActiveKey, jsonEncode(h));
  if (activity == null || activity.isEmpty) return;
  final a = _readMap(get, reportActiveActKey);
  final dk = dayKey(now);
  final day = a[dk] is Map<String, dynamic> ? a[dk] as Map<String, dynamic> : <String, dynamic>{};
  final v = day[activity];
  day[activity] = (v is num ? v.toInt() : 0) + seconds;
  a[dk] = day;
  a.removeWhere((k, _) => k.compareTo(cutDay) < 0);
  set(reportActiveActKey, jsonEncode(a));
}
