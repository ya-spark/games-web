// Tests of the struggle ladder in the web shell (owner, 19 Dec 2026): Door runner has no hearts, the run keeps going,
// and after about 20 questions short of a pass the shell offers a lower difficulty, then marks the activity as struggling
// and moves on, each step announced by a toast. build_game.sh copies this file into the app's test folder and replaces
// APP_PKG with the app's package name.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/kit/kit.dart' show GameToastIds, RoundResultIds;

import 'package:APP_PKG/web_product/web_bar.dart' show DifficultyMarks;
import 'package:APP_PKG/web_product/web_catalog.dart';
import 'package:APP_PKG/web_product/web_platform.dart';
import 'package:APP_PKG/core/services.dart';
import 'package:game_core/engine/engine.dart';
import 'package:APP_PKG/web_product/craft_shell.dart';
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

class _Harness extends StatelessWidget {
  const _Harness({required this.services, required this.state, required this.open, required this.launch});
  final Services services;
  final WebState state;
  final List<PoolItem> open;
  final WebLinkLaunch launch;

  @override
  Widget build(BuildContext context) => ServicesScope(
        services: services,
        child: MaterialApp(
          home: CraftShell(
            services: services,
            packs: const [],
            open: open,
            topics: Topics.parse(_yaml),
            years: const [7],
            year: 7,
            onYear: (_) {},
            launch: launch,
            state: state,
          ),
        ),
      );
}

List<PoolItem> _pool() => [
      for (final t in ['alpha', 'beta'])
        for (var d = 1; d <= 3; d++)
          for (var i = 0; i < 25; i++) _item('$t$d.$i', t, d),
    ];

Future<void> _pump(WidgetTester tester, WebLinkLaunch launch, {Map<String, String> seed = const {}, Size size = const Size(1280, 720)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  memoryStorage.clear();
  // The game pages offer only the games the homepage rule shows; these tests switch between all of them.
  memoryStorage[showStorageKey] = 'all';
  memoryStorage.addAll(seed);
  final s = await buildFakeServices(contentEnabled: true);
  await tester.pumpWidget(_Harness(services: s, state: WebState(), open: _pool(), launch: launch));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _run(WidgetTester t, double seconds) async {
  for (var i = 0; i < (seconds * 20).round(); i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

/// One door answer: the first door shows 'a' (the right one) somewhere; every question's right option is "a".
Future<void> _answer(WidgetTester t, {required bool right}) async {
  int doorWith(String label) {
    for (var i = 0; i < 4; i++) {
      final f = find.byKey(Key('door_runner.door.$i'));
      if (f.evaluate().isNotEmpty && find.descendant(of: f, matching: find.text(label)).evaluate().isNotEmpty) return i;
    }
    throw StateError('no door shows $label');
  }

  final good = doorWith('a');
  var door = good;
  if (!right) {
    for (var i = 0; i < 4; i++) {
      if (i != good && find.byKey(Key('door_runner.door.$i')).evaluate().isNotEmpty) {
        door = i;
        break;
      }
    }
  }
  await t.tap(find.byKey(Key('door_runner.door.$door')));
  await _run(t, 0.6);
  await t.pump();
  if (!right && find.byKey(const Key('door_runner.next')).evaluate().isNotEmpty) {
    await t.tap(find.byKey(const Key('door_runner.next')));
    await t.pump();
  } else {
    await _run(t, 1.1);
  }
}

Future<void> _start(WidgetTester t) async {
  await t.tap(find.byKey(const Key('door_runner.start')));
  await t.pump();
  await t.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets('Door runner in Auto select: three wrong answers do not end the run; no hearts; N of last 10', (tester) async {
    await _pump(tester, const WebLinkLaunch(auto: true, gameId: 'door_runner'));
    await _start(tester);
    for (var i = 0; i < 3; i++) {
      await _answer(tester, right: false);
    }
    expect(find.byKey(const Key('door_runner.results')), findsNothing);
    expect(find.byIcon(Icons.favorite), findsNothing);
    expect(find.byKey(const Key('door_runner.progress')), findsOneWidget);
    expect(find.text('0 of last 10'), findsOneWidget);
    expect(find.byKey(const Key('web.auto.bar')), findsOneWidget);
    await _answer(tester, right: true);
    expect(find.text('1 of last 10'), findsOneWidget);
  });

  testWidgets('the run goes past 10 questions and ends at 8 of the last 10, then the next-topic card shows', (tester) async {
    await _pump(tester, const WebLinkLaunch(auto: true, gameId: 'door_runner'));
    await _start(tester);
    for (var i = 0; i < 3; i++) {
      await _answer(tester, right: false);
    }
    var asked = 3;
    while (find.byKey(const Key('door_runner.results')).evaluate().isEmpty && asked < 40) {
      await _answer(tester, right: true);
      asked++;
    }
    expect(asked, 11);
    expect(find.byKey(RoundResultIds.panel), findsOneWidget);
    expect(AutoProgress.parse(memoryStorage['amc.auto']).of('maths/7/alpha').easy.complete, isTrue);
  });

  testWidgets('Auto select: 20 wrong answers at easy mark the activity struggling, a toast says so and the run moves to the next activity', (tester) async {
    await _pump(tester, const WebLinkLaunch(auto: true, gameId: 'door_runner'));
    await _start(tester);
    for (var i = 0; i < kStruggleAfter; i++) {
      await _answer(tester, right: false);
    }
    expect(find.byKey(GameToastIds.toast), findsOneWidget);
    expect(find.text(StruggleWords.comeBackLater), findsOneWidget);
    final p = AutoProgress.parse(memoryStorage['amc.auto']);
    expect(p.isStruggling('maths/7/alpha', Difficulty.easy), isTrue);
    expect(p.of('maths/7/alpha').easy.complete, isFalse);
    expect(find.textContaining('Beta activity'), findsWidgets); // the Auto bar shows the new activity
    // the run is still on (no results), and the toast hides by itself
    expect(find.byKey(const Key('door_runner.results')), findsNothing);
    await tester.pump(const Duration(seconds: 6));
    expect(find.byKey(GameToastIds.toast), findsNothing);
  });

  testWidgets('a student-fixed Hard is only OFFERED a lower difficulty (button on the toast); tapping it sets Medium', (tester) async {
    await _pump(tester, const WebLinkLaunch(gameId: 'door_runner', subject: 'maths', year: 7, topic: 'alpha'), seed: {'amc.difficulty': 'hard'});
    await _start(tester);
    for (var i = 0; i < kStruggleAfter; i++) {
      await _answer(tester, right: false);
    }
    expect(find.byKey(GameToastIds.toast), findsOneWidget);
    expect(find.text(StruggleWords.offerLower(Difficulty.medium)), findsOneWidget);
    expect(memoryStorage['amc.difficulty'], 'hard', reason: 'not forced');
    expect(find.byKey(const Key('door_runner.results')), findsNothing);
    await tester.tap(find.byKey(GameToastIds.action));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(memoryStorage['amc.difficulty'], 'medium');
  });

  testWidgets('a hand-picked topic at Auto difficulty: easy not passed after 20 marks it struggling and keeps the student on it', (tester) async {
    await _pump(tester, const WebLinkLaunch(gameId: 'door_runner', subject: 'maths', year: 7, topic: 'alpha'));
    await _start(tester);
    for (var i = 0; i < kStruggleAfter; i++) {
      await _answer(tester, right: false);
    }
    expect(find.text(StruggleWords.marked), findsOneWidget);
    expect(AutoProgress.parse(memoryStorage['amc.auto']).isStruggling('maths/7/alpha', Difficulty.easy), isTrue);
    expect(find.byKey(const Key('door_runner.results')), findsNothing);
  });

  testWidgets('a struggling difficulty shows amber with an exclamation mark, apart from the green completed ones', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: DifficultyMarks(marks: [true, false, false], struggling: [false, true, false])),
    ));
    expect(find.byKey(const Key('web.mark.easy.done')), findsOneWidget);
    expect(find.byKey(const Key('web.mark.medium.struggling')), findsOneWidget);
    expect(find.byKey(const Key('web.mark.hard.open')), findsOneWidget);
    expect(find.byIcon(Icons.priority_high), findsOneWidget);
    expect(DifficultyMarks.tricky, isNot(DifficultyMarks.done));
  });

  testWidgets('a difficulty below a cleared harder one is greyed out (a dash, struck through), never amber', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: DifficultyMarks(marks: [false, false, true], struggling: [true, false, false], covered: [true, true, false])),
    ));
    expect(find.byKey(const Key('web.mark.easy.covered')), findsOneWidget);
    expect(find.byKey(const Key('web.mark.medium.covered')), findsOneWidget);
    expect(find.byKey(const Key('web.mark.hard.done')), findsOneWidget);
    expect(find.byIcon(Icons.priority_high), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Easy not needed')), findsOneWidget);
    semantics.dispose();
  });
}
