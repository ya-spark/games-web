// The student report's storage (web_report.dart): answers, completions and active time, on this device only.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/engine/engine.dart';
import 'package:APP_PKG/web_product/web_report.dart';

PoolItem _item(Map<String, dynamic> extra) => PoolItem(
      item: ContentItem({'id': 'q.1', 'seq': 1, 'difficulty': 2, 'explanation': 'e', ...extra}),
      packId: 'p',
      subject: 'maths',
      year: 7,
      topic: 'ratios',
    );

void main() {
  late Map<String, String> store;
  String? get(String k) => store[k];
  void set(String k, String v) => store[k] = v;
  setUp(() => store = {});

  test('an answer is logged with the question, both answers, the time and the activity', () {
    final p = _item({'type': 'mcq', 'prompt': 'What is 2 + 2?', 'options': ['3', '4'], 'correct': 1});
    logAnswer(get, set, at: DateTime.fromMillisecondsSinceEpoch(1000), gameId: 'door_runner', item: p, correct: false, chosen: '3', timeMs: 4200, timedOut: true);
    final l = jsonDecode(store[reportLogKey]!) as List;
    expect(l, hasLength(1));
    expect(l.single, {
      't': 1000, 'g': 'door_runner', 'k': 'maths/7/ratios', 'd': 2, 'i': 'q.1', 'q': 'What is 2 + 2?', 'a': '3', 'c': '4',
      'r': 0, 'ms': 4200, 'o': 1,
    });
  });

  test('a game that shows its own question and answer (Judge bot) wins over the item', () {
    final p = _item({'type': 'mcq', 'prompt': 'What is 2 + 2?', 'options': ['3', '4'], 'correct': 1});
    logAnswer(get, set, at: DateTime(2026), gameId: 'judge_bot', item: p, correct: true, chosen: 'True', shown: '2 + 2 = 4?', expected: 'True');
    final r = (jsonDecode(store[reportLogKey]!) as List).single as Map;
    expect([r['q'], r['a'], r['c'], r['ms']], ['2 + 2 = 4?', 'True', 'True', null]);
  });

  test('the log keeps the newest records only', () {
    store[reportLogKey] = jsonEncode([for (var i = 0; i < maxLogRecords; i++) {'t': i}]);
    logAnswer(get, set, at: DateTime(2026), gameId: 'g', item: _item({'type': 'word', 'answer': 'cat', 'hint': 'pet'}), correct: true);
    final l = jsonDecode(store[reportLogKey]!) as List;
    expect(l, hasLength(maxLogRecords));
    expect((l.first as Map)['t'], 1);
    expect((l.last as Map)['c'], 'cat');
  });

  test('odd stored data starts a fresh log', () {
    store[reportLogKey] = '{nope';
    logAnswer(get, set, at: DateTime(2026), gameId: 'g', item: _item({'type': 'numeric', 'prompt': 'p', 'answer': 5, 'unit': 'cm'}), correct: true);
    expect(((jsonDecode(store[reportLogKey]!) as List).single as Map)['c'], '5 cm');
  });

  test('right answers of each item type', () {
    expect(rightAnswerOf(_item({'type': 'mcq', 'options': ['a', 'b', 'c'], 'correct': [0, 2]}).item), 'a, c');
    expect(rightAnswerOf(_item({'type': 'series', 'steps': ['1', '2']}).item), '1 → 2');
    expect(rightAnswerOf(_item({'type': 'pairs', 'pairs': [{'left': 'a', 'right': 'b'}]}).item), 'a = b');
    expect(rightAnswerOf(_item({'type': 'cloze', 'text': 'x {{1}}', 'gaps': {'1': ['is', 'was']}}).item), 'is');
    expect(rightAnswerOf(_item({'type': 'category', 'prompt': 'p'}).item), isNull);
    expect(promptOf(_item({'type': 'cloze', 'text': 'The cat {{1}} here.'}).item), 'The cat ___ here.');
  });

  test('completions keep their kind, topic and score', () {
    logDone(get, set, at: DateTime.fromMillisecondsSinceEpoch(5), kind: DoneKind.round, gameId: 'quick_quiz', topic: 'maths/7/a', right: 8, asked: 10, score: 120, stars: 2);
    logDone(get, set, at: DateTime.fromMillisecondsSinceEpoch(6), kind: DoneKind.known, gameId: 'quick_quiz', topic: 'maths/7/a');
    final l = jsonDecode(store[reportDoneKey]!) as List;
    expect(l[0], {'t': 5, 'e': 'round', 'g': 'quick_quiz', 'k': 'maths/7/a', 'd': null, 'n': 8, 'of': 10, 's': 120, 'st': 2});
    expect(l[1], {'t': 6, 'e': 'known', 'g': 'quick_quiz', 'k': 'maths/7/a', 'd': null});
  });

  test('active time counts only while visible with input in the last minute', () {
    final c = ActiveClock();
    final t0 = DateTime(2026, 12, 21, 9);
    expect(c.tick(t0, visible: true), 0); // first tick, no input yet
    c.input(t0);
    expect(c.tick(t0.add(const Duration(seconds: 5)), visible: true), 5);
    expect(c.tick(t0.add(const Duration(seconds: 10)), visible: false), 0); // hidden tab
    expect(c.tick(t0.add(const Duration(seconds: 15)), visible: true), 5);
    expect(c.tick(t0.add(const Duration(seconds: 65)), visible: true), 0); // idle over 60 s (and a long gap)
    expect(c.tick(t0.add(const Duration(seconds: 70)), visible: true), 0); // still idle
    c.input(t0.add(const Duration(seconds: 71)));
    expect(c.tick(t0.add(const Duration(seconds: 75)), visible: true), 5);
    expect(c.tick(t0.add(const Duration(minutes: 5)), visible: true), 0); // a sleeping laptop adds nothing
  });

  test('active seconds go into the local hour and the activity of the day; old ones are dropped', () {
    store[reportActiveKey] = jsonEncode({'2020-01-01T10': 50});
    final t = DateTime(2026, 12, 21, 9, 30);
    addActiveSeconds(get, set, t, 5, activity: 'maths/7/a');
    addActiveSeconds(get, set, t, 5, activity: 'maths/7/a');
    addActiveSeconds(get, set, t, 5);
    expect(jsonDecode(store[reportActiveKey]!), {'2026-12-21T09': 15});
    expect(jsonDecode(store[reportActiveActKey]!), {'2026-12-21': {'maths/7/a': 10}});
    expect(hourKey(DateTime(2026, 1, 2, 3)), '2026-01-02T03');
    expect(reportKeys, containsAll(['amc.log', 'amc.active', 'amc.activeAct', 'amc.done']));
  });
}
