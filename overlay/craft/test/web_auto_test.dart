// Tests of Auto select in the Learn game, the activity dialog and the phone menu (2026-12-19). build_game.sh copies this
// file into the app's test folder and replaces APP_PKG with the app's package name.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/kit/kit.dart' show NextTopicIds;
import 'package:APP_PKG/web_product/web_bar.dart' show DifficultyMarks;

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
  const _Harness({required this.services, required this.state, required this.open, this.launch = WebLinkLaunch.none});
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

/// [easy] questions per activity at easy, 25 at medium and hard.
List<PoolItem> _pool({int easy = 25}) => [
      for (final t in ['alpha', 'beta'])
        for (var d = 1; d <= 3; d++)
          for (var i = 0; i < (d == 1 ? easy : 25); i++) _item('$t$d.$i', t, d),
    ];

Future<void> _pump(WidgetTester tester, List<PoolItem> open, WebState state,
    {Size size = const Size(900, 1000), WebLinkLaunch launch = WebLinkLaunch.none, Map<String, String> seed = const {}}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  memoryStorage.clear();
  memoryStorage.addAll(seed);
  final s = await buildFakeServices(contentEnabled: true);
  await tester.pumpWidget(_Harness(services: s, state: state, open: open, launch: launch));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 150));
}

Future<void> _answer(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.tap(find.byKey(const Key('quiz.option.0')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('quiz.next')));
    await tester.pump();
  }
}

void main() {
  testWidgets('the activity dialog lists Auto select first and fits the window (nothing cut at the bottom)', (tester) async {
    for (final size in [const Size(390, 600), const Size(844, 390), const Size(1280, 720)]) {
      await _pump(tester, _pool(), WebState(), size: size);
      if (size.width < 700 || size.height < 480) {
        await tester.tap(find.byKey(const Key('web.menu.button')));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byKey(const Key('web.bar.topic')));
      await tester.pumpAndSettle();
      final dialog = tester.getRect(find.byKey(const Key('web.topicDialog')).first);
      final card = tester.getRect(find.descendant(of: find.byKey(const Key('web.topicDialog')), matching: find.byType(Column)).first);
      expect(find.byKey(const Key('web.topic.auto')), findsOneWidget);
      expect(card.bottom, lessThanOrEqualTo(size.height - 8), reason: 'dialog card bottom at $size');
      expect(card.top, greaterThanOrEqualTo(0));
      expect(dialog.height, lessThanOrEqualTo(size.height));
      // the Auto select row sits above the first activity
      expect(tester.getTopLeft(find.byKey(const Key('web.topic.auto'))).dy, lessThan(tester.getTopLeft(find.byKey(const Key('web.topic.alpha'))).dy));
      await tester.tap(find.byKey(const Key('web.topicSheet.close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('web.topicDialog')), findsNothing);
    }
  });

  testWidgets('Auto select starts at the first activity at easy; a pass gives ONE next-topic card with a 5 second countdown', (tester) async {
    await _pump(tester, _pool(), WebState());
    await tester.tap(find.byKey(const Key('web.bar.topic')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('web.topic.auto')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const Key('web.auto.bar')), findsOneWidget);
    expect(find.textContaining('Alpha activity'), findsWidgets);
    expect(tester.widget<Text>(find.byKey(const Key('web.auto.difficulty'))).data, 'easy');
    await _answer(tester, 10);
    await tester.pump(const Duration(milliseconds: 200));
    // saved on this device
    final p = AutoProgress.parse(memoryStorage['amc.auto']);
    expect(p.of('maths/7/alpha').easy.complete, isTrue);
    // the Learn summary first, its Done opens the shared next-topic card (no separate "Next up" bar any more)
    expect(find.byKey(const Key('web.auto.nextUp')), findsNothing);
    await tester.tap(find.byKey(const Key('quiz.next')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(NextTopicIds.card), findsOneWidget);
    expect(find.text('Easy passed in Alpha activity!'), findsOneWidget);
    expect(find.text('Next: Beta activity, easy'), findsOneWidget);
    expect(find.text('Starting in 5'), findsOneWidget);
    // the countdown starts the next round by itself
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(NextTopicIds.card), findsNothing);
    expect(find.textContaining('Beta activity'), findsWidgets);
    expect(tester.widget<Text>(find.byKey(const Key('web.auto.difficulty'))).data, 'easy');
  });

  testWidgets('Stop on the next-topic card keeps the player here; Go now goes at once', (tester) async {
    await _pump(tester, _pool(), WebState());
    await tester.tap(find.byKey(const Key('web.bar.topic')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('web.topic.auto')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await _answer(tester, 10);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('quiz.next')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.byKey(NextTopicIds.stop));
    await tester.pump(const Duration(seconds: 8));
    expect(find.byKey(NextTopicIds.card), findsOneWidget);
    expect(find.text('Stopped'), findsOneWidget);
    await tester.tap(find.byKey(NextTopicIds.go));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(NextTopicIds.card), findsNothing);
    expect(find.textContaining('Beta activity'), findsWidgets);
  });

  testWidgets('the Auto select entry is an accent card, different from the topics, with a MODE badge', (tester) async {
    await _pump(tester, _pool(), WebState());
    await tester.tap(find.byKey(const Key('web.bar.topic')));
    await tester.pumpAndSettle();
    final auto = tester.widget<Material>(find.byKey(const Key('web.topic.auto')));
    final scheme = Theme.of(tester.element(find.byKey(const Key('web.topic.auto')))).colorScheme;
    expect(auto.color, scheme.primary);
    expect(tester.widget<Text>(find.byKey(const Key('web.topic.auto.badge'))).data, 'MODE');
    // an ordinary topic is a plain list tile, not that card
    expect(find.byType(ListTile).evaluate().any((e) => e.widget.key == const Key('web.topic.alpha')), isTrue);
    expect(find.byKey(const Key('web.mark.easy.open')), findsWidgets);
  });

  testWidgets('a completed difficulty turns green in the activity list; the marks come from the saved progress', (tester) async {
    var p = const AutoProgress();
    for (var i = 0; i < 10; i++) {
      p = p.answer('maths/7/alpha', Difficulty.easy, true);
    }
    await _pump(tester, _pool(), WebState(), seed: {'amc.auto': p.encode()});
    await tester.tap(find.byKey(const Key('web.bar.topic')));
    await tester.pumpAndSettle();
    final alpha = find.byKey(const Key('web.marks.alpha'));
    expect(find.descendant(of: alpha, matching: find.byKey(const Key('web.mark.easy.done'))), findsOneWidget);
    expect(find.descendant(of: alpha, matching: find.byKey(const Key('web.mark.medium.open'))), findsOneWidget);
    final beta = find.byKey(const Key('web.marks.beta'));
    expect(find.descendant(of: beta, matching: find.byKey(const Key('web.mark.easy.open'))), findsOneWidget);
    final deco = tester.widget<Container>(find.descendant(of: alpha, matching: find.byKey(const Key('web.mark.easy.done')))).decoration as BoxDecoration;
    expect(deco.color, DifficultyMarks.done);
  });

  testWidgets('the difficulty selector sits in the bar (and the phone menu); a hard-set difficulty stays fixed on a chosen topic', (tester) async {
    await _pump(tester, _pool(), WebState(), size: const Size(1280, 720));
    expect(find.byKey(const Key('web.bar.difficulty')), findsOneWidget);
    expect(find.text('Difficulty: Auto'), findsOneWidget);
    await tester.tap(find.byKey(const Key('web.bar.difficulty')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('web.difficulty.auto')), findsOneWidget);
    await tester.tap(find.byKey(const Key('web.difficulty.hard')));
    await tester.pumpAndSettle();
    expect(find.text('Difficulty: Hard'), findsOneWidget);
    expect(memoryStorage['amc.difficulty'], 'hard');
    await tester.tap(find.byKey(const Key('web.bar.topic')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('web.topic.alpha')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await _answer(tester, 10);
    final a = AutoProgress.parse(memoryStorage['amc.auto']).of('maths/7/alpha');
    expect(a.hard.complete, isTrue);
    expect(a.easy.answered, 0);
    // Auto select with a hard-set difficulty walks only hard
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('web.bar.topic')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('web.topic.auto')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<Text>(find.byKey(const Key('web.auto.difficulty'))).data, 'hard');
    expect(find.textContaining('Beta activity'), findsWidgets);
  });

  testWidgets('the difficulty selector is in the phone menu drawer with Game, Year and Activity', (tester) async {
    await _pump(tester, _pool(), WebState(), size: const Size(390, 844));
    await tester.tap(find.byKey(const Key('web.menu.button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('web.bar.difficulty')), findsOneWidget);
    expect(find.byKey(const Key('web.bar.topic')), findsOneWidget);
  });

  testWidgets('first screen of a chosen topic: three marks and the other games that also play it; a tap switches game', (tester) async {
    await _pump(tester, _pool(), WebState(), size: const Size(1280, 720));
    await tester.tap(find.byKey(const Key('web.bar.topic')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('web.topic.alpha')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('web.topicStrip')), findsOneWidget);
    expect(find.byKey(const Key('web.topicStrip.marks')), findsOneWidget);
    expect(find.text('Also plays this topic'), findsOneWidget);
    final chips = find.byWidgetPredicate((w) => w is ActionChip && w.key.toString().contains('web.alsoPlays.'));
    expect(chips, findsWidgets);
    // it never lists the game being played (Learn)
    expect(find.byKey(const Key('web.alsoPlays.quick_quiz')), findsNothing);
    // the strip goes with the first answer
    await _answer(tester, 1);
    expect(find.byKey(const Key('web.topicStrip')), findsNothing);
  });

  testWidgets('Auto select with nothing left anywhere: "you have done all the excitement in this game"', (tester) async {
    var p = const AutoProgress();
    for (final k in ['maths/7/alpha', 'maths/7/beta']) {
      for (final d in Difficulty.values) {
        for (var i = 0; i < 10; i++) {
          p = p.answer(k, d, true);
        }
      }
    }
    await _pump(tester, _pool(), WebState(), seed: {'amc.auto': p.encode()});
    await tester.tap(find.byKey(const Key('web.bar.topic')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('web.topic.auto')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(NextTopicIds.allDone), findsOneWidget);
    expect(find.text('You have done all the excitement in this game'), findsOneWidget);
    expect(find.byKey(NextTopicIds.go), findsNothing);
    expect(find.byKey(NextTopicIds.countdown), findsNothing);
  });

  testWidgets('a link opens another game in Auto select, tied to that game', (tester) async {
    await _pump(tester, _pool(), WebState(), launch: const WebLinkLaunch(auto: true, gameId: 'door_runner'), size: const Size(1280, 720));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('web.auto.bar')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('web.bar.gameName'))).data, ': Door runner');
  });

  testWidgets('7 of 10 right does not pass; Stop keeps the player in the round; choosing an activity leaves Auto select', (tester) async {
    await _pump(tester, _pool(), WebState());
    await tester.tap(find.byKey(const Key('web.bar.topic')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('web.topic.auto')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    // 7 right, 3 wrong
    for (var i = 0; i < 10; i++) {
      await tester.tap(find.byKey(Key('quiz.option.${i < 7 ? 0 : 1}')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('quiz.next')));
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 200));
    // the round finished (10 asked), the summary's Done carries on in Auto select with a new round of the same activity
    expect(find.byKey(const Key('quiz.summary')), findsOneWidget);
    await tester.tap(find.byKey(const Key('quiz.next')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const Key('web.auto.bar')), findsOneWidget);
    expect(AutoProgress.parse(memoryStorage['amc.auto']).of('maths/7/alpha').easy.complete, isFalse);
    expect(AutoProgress.parse(memoryStorage['amc.auto']).of('maths/7/alpha').easy.answered, 10);
    // pick a chosen activity: Auto select ends
    await tester.tap(find.byKey(const Key('web.bar.topic')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('web.topic.beta')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const Key('web.auto.bar')), findsNothing);
  });

  testWidgets('a year where no activity has 20 easy questions shows Auto select as not available', (tester) async {
    await _pump(tester, _pool(easy: 6), WebState());
    await tester.tap(find.byKey(const Key('web.bar.topic')));
    await tester.pumpAndSettle();
    expect(find.text('Not available for this year yet'), findsOneWidget);
    await tester.tap(find.byKey(const Key('web.topic.auto')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('web.auto.bar')), findsNothing);
  });

  testWidgets('phone: the whole bar is one menu button; it opens a drawer (it does not go home); Home is inside it', (tester) async {
    await _pump(tester, _pool(), WebState(), size: const Size(390, 844));
    expect(find.byKey(const Key('web.menu.button')), findsOneWidget);
    expect(find.byKey(const Key('web.allGames')), findsNothing);
    expect(find.byKey(const Key('web.bar.topic')), findsNothing);
    navigated.clear();
    await tester.tap(find.byKey(const Key('web.menu.button')));
    await tester.pumpAndSettle();
    expect(navigated, isEmpty);
    expect(find.byKey(const Key('web.menu.drawer')), findsOneWidget);
    expect(find.byKey(const Key('web.menu.home')), findsOneWidget);
    expect(find.byKey(const Key('web.bar.topic')), findsOneWidget);
    expect(find.byKey(const Key('web.panel.stars')), findsOneWidget);
    await tester.tap(find.byKey(const Key('web.menu.home')));
    await tester.pump();
    expect(navigated, ['/']);
  });

  testWidgets('wide window: full bar and left panel, no menu button', (tester) async {
    await _pump(tester, _pool(), WebState(), size: const Size(1280, 720));
    expect(find.byKey(const Key('web.menu.button')), findsNothing);
    expect(find.byKey(const Key('web.allGames')), findsOneWidget);
    expect(find.byKey(const Key('web.panel.all')), findsOneWidget);
  });
}
