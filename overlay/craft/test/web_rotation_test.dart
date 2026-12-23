// Tests of the question draw in the web shell (owner, 19 Dec 2026): a small pool (12 multiple-choice questions) must not
// show the same few questions round after round. build_game.sh copies this file into the app's test folder and replaces
// APP_PKG with the app's package name.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/kit/kit.dart' show RoundResultIds;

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

/// 12 playable questions in one activity (5 easy, 5 medium, 2 hard), the size of Year 7 Decimals and percentages.
List<PoolItem> _small() => [
      for (var i = 0; i < 12; i++) _item('alpha.$i', 'alpha', i < 5 ? 1 : (i < 10 ? 2 : 3)),
    ];

Future<void> _pumpSmall(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  memoryStorage.clear();
  // The game pages offer only the games the homepage rule shows; these tests switch between all of them.
  memoryStorage[showStorageKey] = 'all';
  final s = await buildFakeServices(contentEnabled: true);
  await tester.pumpWidget(_Harness(
    services: s,
    state: WebState(),
    open: _small(),
    launch: const WebLinkLaunch(gameId: 'door_runner', subject: 'maths', year: 7, topic: 'alpha'),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _run(WidgetTester t, double seconds) async {
  for (var i = 0; i < (seconds * 20).round(); i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

/// The question on screen ("Question alpha.3" is the id of the item).
String _asked(WidgetTester t) {
  final label = t.getSemantics(find.byKey(const Key('door_runner.question'))).label;
  final m = RegExp(r'alpha\.(\d+)').firstMatch(label);
  if (m == null) throw StateError('no question in "$label"');
  return m.group(1)!;
}

Future<void> _rightDoor(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    final f = find.byKey(Key('door_runner.door.$i'));
    if (f.evaluate().isNotEmpty && find.descendant(of: f, matching: find.text('a')).evaluate().isNotEmpty) {
      await t.tap(f);
      break;
    }
  }
  await _run(t, 0.6);
  await t.pump();
  await _run(t, 1.1);
}

void main() {
  testWidgets('a pool of 12 over five rounds: the rounds differ, every question is met, none twice in a row', (tester) async {
    await _pumpSmall(tester);
    final rounds = <List<String>>[];
    for (var round = 0; round < 5; round++) {
      await tester.tap(find.byKey(const Key('door_runner.start')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final seq = <String>[];
      for (var q = 0; q < 10; q++) {
        seq.add(_asked(tester));
        await _rightDoor(tester);
      }
      rounds.add(seq);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(RoundResultIds.again), findsOneWidget);
      await tester.tap(find.byKey(RoundResultIds.again));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }
    for (final r in rounds) {
      expect(r.toSet().length, 10, reason: 'no repeat inside a round: $r');
    }
    // Between rounds: the questions the student has not met for longest come first, so all 12 are met within two rounds
    // and the second round is not the same ten as the first.
    expect({...rounds[0], ...rounds[1]}.length, 12, reason: '$rounds');
    expect(rounds[1].toSet().difference(rounds[0].toSet()).length, greaterThanOrEqualTo(2), reason: '$rounds');
    // Fair rotation: a question left out of one round is always in the next (the longest unseen come first), and over
    // 50 answers every question is asked 3 to 5 times. A fresh random draw each round misses this often.
    for (var i = 1; i < rounds.length; i++) {
      for (var q = 0; q < 12; q++) {
        expect(rounds[i - 1].contains('$q') || rounds[i].contains('$q'), isTrue, reason: 'question $q missing twice: $rounds');
      }
    }
    final counts = <String, int>{};
    for (final r in rounds) {
      for (final id in r) {
        counts[id] = (counts[id] ?? 0) + 1;
      }
    }
    expect(counts.length, 12);
    expect(counts.values.every((c) => c >= 3 && c <= 5), isTrue, reason: '$counts');
    expect(rounds[2].first, isNot(rounds[1].last));
  });
}
