// Tests of the three play flows (owner, 22 Dec 2026): the picker, Revise (completed work only), the Timed test of Exam
// desk, their own stars in the student report, and Exam desk's endless Practice. build_game.sh copies this file into the
// app's test folder and replaces APP_PKG with the app's package name.
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_exam_desk/exam_desk.dart';

import 'package:APP_PKG/web_product/web_catalog.dart';
import 'package:APP_PKG/web_product/web_platform.dart';
import 'package:APP_PKG/core/services.dart';
import 'package:game_core/engine/engine.dart';
import 'package:APP_PKG/web_product/craft_shell.dart';
import 'package:APP_PKG/web_product/web_play_flows.dart';
import 'package:APP_PKG/web_product/web_state_model.dart';
import 'helpers/fake_services.dart';

PoolItem _item(String id, String topic, int difficulty) => PoolItem(
      item: ContentItem({
        'id': id,
        'type': 'mcq',
        'seq': 1,
        'difficulty': difficulty,
        'explanation': 'e',
        'prompt': 'Question $id',
        'options': ['a', 'b', 'c', 'd'],
        'correct': 0,
      }),
      packId: 'pk',
      subject: 'maths',
      year: 7,
      topic: topic,
    );

const _yaml = '''
maths:
  7:
    alpha: Alpha activity
    beta: Beta activity
''';

List<PoolItem> _pool() => [
      for (final t in ['alpha', 'beta'])
        for (var d = 1; d <= 3; d++)
          for (var i = 0; i < 25; i++) _item('$t$d.$i', t, d),
    ];

/// `amc.auto` with the given (activity, difficulty) pairs passed.
String _passed(List<(String, Difficulty)> pairs) {
  var p = const AutoProgress();
  for (final (topic, d) in pairs) {
    for (var i = 0; i < 10; i++) {
      p = p.answer('maths/7/$topic', d, true);
    }
  }
  return p.encode();
}

Future<WebState> _pump(WidgetTester tester, {WebLinkLaunch launch = WebLinkLaunch.none, Map<String, String> seed = const {}, Size size = const Size(1280, 720)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final clock = QuizSession.clock;
  QuizSession.clock = () => tester.binding.clock.now();
  addTearDown(() => QuizSession.clock = clock);
  await tester.pumpWidget(const SizedBox()); // a fresh shell, not the one before
  memoryStorage.clear();
  // The game pages offer only the games the homepage rule shows; these tests switch between all of them.
  memoryStorage[showStorageKey] = 'all';
  memoryStorage.addAll(seed);
  final s = await buildFakeServices(contentEnabled: true);
  final state = WebState();
  await tester.pumpWidget(ServicesScope(
    services: s,
    child: MaterialApp(
      home: CraftShell(
        services: s,
        packs: const [],
        open: _pool(),
        topics: Topics.parse(_yaml),
        years: const [7],
        year: 7,
        onYear: (_) {},
        launch: launch,
        state: state,
      ),
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  return state;
}

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
}

/// Opens the phone menu when there is one (the bar controls live in it).
Future<void> _menu(WidgetTester t) async {
  final menu = find.byKey(const Key('web.menu.button'));
  if (menu.evaluate().isNotEmpty) {
    await t.tap(menu);
    await _settle(t);
  }
}

Future<void> _openFlows(WidgetTester t) async {
  await _menu(t);
  await t.ensureVisible(find.byKey(const Key('web.flow.button')));
  await t.tap(find.byKey(const Key('web.flow.button')));
  await _settle(t);
}

Future<void> _pickFlow(WidgetTester t, String name) async {
  await _openFlows(t);
  await t.tap(find.byKey(Key('web.flow.option.$name')));
  await _settle(t);
  await _settle(t);
}

Future<void> _tap(WidgetTester t, String key) async {
  await t.tap(find.byKey(Key(key)));
  await _settle(t);
}

Future<void> _answerQuiz(WidgetTester t, int n) async {
  for (var i = 0; i < n; i++) {
    await t.tap(find.byKey(const Key('quiz.option.0')));
    await t.pump();
    await t.tap(find.byKey(const Key('quiz.next')));
    await t.pump();
  }
}

List<Map<String, dynamic>> _list(String key) => [
      for (final e in jsonDecode(memoryStorage[key] ?? '[]') as List) e as Map<String, dynamic>,
    ];

const _examLaunch = WebLinkLaunch(auto: true, gameId: 'exam_desk');

ExamDeskScreen _exam(WidgetTester t) => t.widget<ExamDeskScreen>(find.byType(ExamDeskScreen));

void main() {
  testWidgets('the picker: Practice by default, Revise everywhere, Timed test only in Exam desk', (tester) async {
    await _pump(tester);
    expect(find.descendant(of: find.byKey(const Key('web.flow.button')), matching: find.text('Practice')), findsOneWidget);
    await _openFlows(tester);
    expect(find.byKey(const Key('web.flow.option.practice')), findsOneWidget);
    expect(find.byKey(const Key('web.flow.option.revise')), findsOneWidget);
    expect(find.byKey(const Key('web.flow.option.timed')), findsNothing);

    await _pump(tester, launch: _examLaunch);
    await _openFlows(tester);
    expect(find.byKey(const Key('web.flow.option.timed')), findsOneWidget);
  });

  testWidgets('nothing completed: a friendly empty state with a way back to Practice', (tester) async {
    for (final flow in ['revise', 'timed']) {
      await _pump(tester, launch: _examLaunch);
      await _pickFlow(tester, flow);
      expect(find.text('Complete a topic in Practice first'), findsOneWidget);
      expect(find.byKey(const Key('web.flow.start')), findsNothing);
      await _tap(tester, 'web.flow.backToPractice');
      expect(find.byType(ExamDeskScreen), findsOneWidget);
      expect(_exam(tester).flow, PlayFlow.practice);
      expect(find.byKey(const Key('web.auto.bar')), findsOneWidget);
    }
  });

  test('completed pool: passed and covered difficulties only; spread over activities', () {
    final open = _pool();
    final progress = AutoProgress.parse(_passed([('alpha', Difficulty.medium), ('beta', Difficulty.easy)]));
    final pool = completedPool(open, examDeskGame, 7, progress);
    expect(pool.length, 75); // alpha easy (covered) and medium, beta easy
    expect(pool.any((p) => p.topic == 'alpha' && p.item.difficulty == 3), isFalse);
    expect(pool.any((p) => p.topic == 'beta' && p.item.difficulty != 1), isFalse);
    final picked = spreadPick(pool, 9, asked: const [], random: Random(1));
    final groups = <String, int>{};
    for (final p in picked) {
      groups['${p.topic}${p.item.difficulty}'] = (groups['${p.topic}${p.item.difficulty}'] ?? 0) + 1;
    }
    expect(groups, {'alpha1': 3, 'alpha2': 3, 'beta1': 3});
  });

  testWidgets('Revise asks completed questions only, and its stars stay apart from Practice', (tester) async {
    final auto = _passed([('alpha', Difficulty.easy)]);
    final state = await _pump(tester, seed: {'amc.auto': auto});
    final topicsBefore = Map.of(state.topics);
    await _pickFlow(tester, 'revise');
    expect(find.byKey(const Key('web.bar.topic')), findsNothing);
    expect(find.byKey(const Key('web.bar.known')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('web.flow.topicField.null.1')));
    await _settle(tester);
    expect(find.byKey(const Key('web.flow.topic.alpha')), findsWidgets);
    expect(find.byKey(const Key('web.flow.topic.beta')), findsNothing);
    await tester.tap(find.byKey(const Key('web.flow.topic.alpha')).last);
    await _settle(tester);
    expect(find.byKey(const Key('web.flow.difficulty.easy')), findsOneWidget);
    expect(find.byKey(const Key('web.flow.difficulty.medium')), findsNothing);
    await _tap(tester, 'web.flow.start');
    await _answerQuiz(tester, 10);
    await _settle(tester);

    final log = _list('amc.log');
    expect(log, hasLength(10));
    expect(log.every((r) => (r['i'] as String).startsWith('alpha1.') && r['f'] == 'revise'), isTrue);
    expect(log.map((r) => r['i']).toSet(), hasLength(10));
    final done = _list('amc.done');
    expect(done, hasLength(1));
    expect(done.single['f'], 'revise');
    expect(done.single['of'], 10);
    expect(done.single['st'], isNotNull);
    expect(done.single['k'], 'maths/7/alpha');
    expect(memoryStorage.keys.where((k) => k.startsWith('amc.stars.') || k.startsWith('amc.best.') || k == 'amc.streak'), isEmpty);
    expect(memoryStorage['amc.auto'], auto);
    expect(state.topics, topicsBefore);
  });

  testWidgets('Timed test: the setup passes the flow and the time limit; the closed test is recorded apart', (tester) async {
    final auto = _passed([('alpha', Difficulty.easy), ('beta', Difficulty.easy)]);
    final state = await _pump(tester, launch: _examLaunch, seed: {'amc.auto': auto});
    final topicsBefore = Map.of(state.topics);
    await _pickFlow(tester, 'timed');
    expect(find.byKey(const Key('web.timed.note')), findsOneWidget);
    expect(find.text('8 questions from your completed work'), findsOneWidget);
    await _tap(tester, 'web.timed.length.20');
    expect(find.text('15 questions from your completed work'), findsOneWidget);
    await _tap(tester, 'web.flow.start');
    final screen = _exam(tester);
    expect(screen.flow, PlayFlow.timed);
    expect(screen.timeLimit, const Duration(minutes: 20));
    expect(screen.session.items, hasLength(15));
    expect(screen.session.endless, isFalse);
    // At zero the test closes and is scored.
    await tester.pump(const Duration(minutes: 20, seconds: 1));
    await _settle(tester);
    final done = _list('amc.done');
    expect(done, hasLength(1));
    expect(done.single['f'], 'timed');
    expect(done.single['of'], 15);
    expect(done.single['n'], 0);
    expect(done.single['st'], 1);
    expect(_list('amc.log').every((r) => r['f'] == 'timed'), isTrue);
    expect(memoryStorage.keys.where((k) => k.startsWith('amc.stars.') || k.startsWith('amc.best.') || k == 'amc.streak'), isEmpty);
    expect(memoryStorage['amc.auto'], auto);
    expect(state.topics, topicsBefore);
  });

  testWidgets('leaving the Timed test for another game goes back to Practice', (tester) async {
    await _pump(tester, launch: _examLaunch, seed: {'amc.auto': _passed([('alpha', Difficulty.easy)])});
    await _pickFlow(tester, 'timed');
    await _tap(tester, 'web.bar.learn');
    await _settle(tester);
    expect(find.byKey(const Key('web.flow.setup')), findsNothing);
    expect(find.descendant(of: find.byKey(const Key('web.flow.button')), matching: find.text('Practice')), findsOneWidget);
  });

  testWidgets('Exam desk Practice is an endless run, not a 20-question test', (tester) async {
    await _pump(tester, launch: _examLaunch);
    final screen = _exam(tester);
    expect(screen.flow, PlayFlow.practice);
    expect(screen.timeLimit, isNull);
    expect(screen.session.endless, isTrue);
    expect(screen.session.items.length, lessThan(20));
  });

  testWidgets('the setup screens fit phones and laptops without scrolling', (tester) async {
    final seed = {'amc.auto': _passed([for (final d in Difficulty.values) ('alpha', d)])};
    for (final size in [const Size(390, 844), const Size(844, 390), const Size(1280, 720)]) {
      for (final flow in ['revise', 'timed']) {
        await _pump(tester, launch: _examLaunch, seed: seed, size: size);
        await _pickFlow(tester, flow);
        // The phone menu closes by itself after a pick.
        await tester.pumpAndSettle();
        if (find.byKey(const Key('web.menu.drawer')).evaluate().isNotEmpty) {
          await tester.tap(find.byKey(const Key('web.menu.close')));
          await tester.pumpAndSettle();
        }
        final scroll = tester.state<ScrollableState>(
            find.descendant(of: find.byKey(const Key('web.flow.setup')), matching: find.byType(Scrollable)).first);
        expect(scroll.position.maxScrollExtent, 0, reason: '$flow at $size');
        expect(find.byKey(const Key('web.flow.start')).hitTestable(), findsOneWidget, reason: '$flow at $size');
      }
    }
  });
}
