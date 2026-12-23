// Tests of Auto select in the Learn game, the activity dialog and the phone menu (2026-12-19). build_game.sh copies this
// file into the app's test folder and replaces APP_PKG with the app's package name.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/kit/kit.dart' show NextTopicIds;
import 'package:APP_PKG/web_product/web_bar.dart' show DifficultyMarks;
import 'package:APP_PKG/ui/kit/ds_art.dart' show DsGameArt;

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
  const _Harness({required this.services, required this.state, required this.open, this.launch = WebLinkLaunch.none, this.lessonFor});
  final Future<Lesson?> Function(TopicRef)? lessonFor;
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
            lessonFor: lessonFor,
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
    {Size size = const Size(900, 1000), WebLinkLaunch launch = WebLinkLaunch.none, Map<String, String> seed = const {}, Future<Lesson?> Function(TopicRef)? lessonFor}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  memoryStorage.clear();
  // The game pages offer only the games the homepage rule shows; these tests switch between all of them.
  memoryStorage[showStorageKey] = 'all';
  memoryStorage.addAll(seed);
  final s = await buildFakeServices(contentEnabled: true);
  await tester.pumpWidget(_Harness(services: s, state: state, open: open, launch: launch, lessonFor: lessonFor));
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

Lesson _betaLesson() => Lesson.fromJson({
      'id': 'p.lesson',
      'pack': 'p',
      'version': 2,
      'title': 'Beta lesson',
      'summary': 'A short lesson for the test.',
      'readMinutes': 2,
      'sections': [
        {'type': 'explain', 'heading': 'Explain it', 'text': ['This is the explanation of the beta topic.']},
        {'type': 'try', 'text': 'Ready to try it?', 'count': 4},
      ],
    });

Future<Lesson?> _lessonOfBeta(TopicRef t) async => t.id == 'beta' ? _betaLesson() : null;

Future<void> _flash(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.tap(find.byKey(const Key('flash_review.flip')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('flash_review.knew')));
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
    // the student report (this device only): every answer, and the passed difficulty once
    final log = jsonDecode(memoryStorage['amc.log']!) as List;
    expect(log, hasLength(10));
    expect(log.every((e) => e['k'] == 'maths/7/alpha' && e['g'] == 'quick_quiz' && e['i'] is String && e['ms'] is int), isTrue);
    final done = jsonDecode(memoryStorage['amc.done']!) as List;
    expect(done.where((e) => e['e'] == 'difficulty' && e['k'] == 'maths/7/alpha' && e['d'] == 1), hasLength(1));
    // the shared next-topic card shows by itself (no separate "Next up" bar any more)
    expect(find.byKey(const Key('web.auto.nextUp')), findsNothing);
    await tester.pump(const Duration(milliseconds: 1200));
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
    await tester.pump(const Duration(milliseconds: 1800));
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
    await _pump(tester, _pool(), WebState(), size: const Size(2400, 1000));
    // Very wide: the test font is about twice as wide as the real one, and a full bar puts it in the More menu.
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

  testWidgets('hard cleared in an activity: its easy and medium grey out, and Auto select does not send the player back to them', (tester) async {
    var p = const AutoProgress();
    for (var i = 0; i < 10; i++) {
      p = p.answer('maths/7/alpha', Difficulty.hard, true);
    }
    await _pump(tester, _pool(), WebState(), seed: {'amc.auto': p.encode()});
    await tester.tap(find.byKey(const Key('web.bar.topic')));
    await tester.pumpAndSettle();
    final alpha = find.byKey(const Key('web.marks.alpha'));
    expect(find.descendant(of: alpha, matching: find.byKey(const Key('web.mark.easy.covered'))), findsOneWidget);
    expect(find.descendant(of: alpha, matching: find.byKey(const Key('web.mark.medium.covered'))), findsOneWidget);
    expect(find.descendant(of: alpha, matching: find.byKey(const Key('web.mark.hard.done'))), findsOneWidget);
    final beta = find.byKey(const Key('web.marks.beta'));
    expect(find.descendant(of: beta, matching: find.byKey(const Key('web.mark.easy.open'))), findsOneWidget);
    // Auto select (difficulty Auto) starts at Beta easy, not Alpha easy
    await tester.tap(find.byKey(const Key('web.topic.auto')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<Text>(find.byKey(const Key('web.auto.difficulty'))).data, 'easy');
    expect(find.textContaining('Beta activity'), findsWidgets);
  });

  testWidgets('medium cleared: a hand-picked activity starts at hard, not easy', (tester) async {
    var p = const AutoProgress();
    for (var i = 0; i < 10; i++) {
      p = p.answer('maths/7/alpha', Difficulty.medium, true);
    }
    await _pump(tester, _pool(), WebState(), seed: {'amc.auto': p.encode()});
    await tester.tap(find.byKey(const Key('web.bar.topic')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('web.topic.alpha')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await _answer(tester, 3);
    final a = AutoProgress.parse(memoryStorage['amc.auto']).of('maths/7/alpha');
    expect(a.hard.answered, 3);
    expect(a.easy.answered, 0);
  });

  testWidgets('a fixed difficulty is honoured where the game has too few questions to count it: no easy questions', (tester) async {
    // Beta has only 5 hard questions (fewer than 20): hard is not counted there, but the round still plays hard.
    final open = [
      for (final p in _pool())
        if (!(p.topic == 'beta' && p.item.difficulty == 3)) p,
      for (var i = 0; i < 5; i++) _item('beta3.$i', 'beta', 3),
    ];
    await _pump(tester, open, WebState(), seed: {'amc.difficulty': 'hard'});
    await tester.tap(find.byKey(const Key('web.bar.topic')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('web.topic.beta')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Question beta3.'), findsWidgets);
    expect(find.textContaining('Question beta1.'), findsNothing);
    expect(find.textContaining('Question beta2.'), findsNothing);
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
    // a dropdown (not a row of buttons): closed, it lists nothing
    expect(find.textContaining('Also plays this topic'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is ActionChip), findsNothing);
    expect(find.byWidgetPredicate((w) => w is PopupMenuItem && w.key.toString().contains('web.alsoPlays.')), findsNothing);
    await tester.tap(find.byKey(const Key('web.alsoPlays')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final items = find.byWidgetPredicate((w) => w is PopupMenuItem && w.key.toString().contains('web.alsoPlays.'));
    expect(items, findsWidgets);
    // each game has its icon
    expect(find.descendant(of: items.first, matching: find.byType(DsGameArt)), findsOneWidget);
    // it never lists the game being played (Learn)
    expect(find.byKey(const Key('web.alsoPlays.quick_quiz')), findsNothing);
    // close it again without picking
    await tester.tapAt(const Offset(5, 700));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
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
    expect(navigated, ['/go/']);
  });

  testWidgets('wide window: full bar and left panel, no menu button', (tester) async {
    await _pump(tester, _pool(), WebState(), size: const Size(1280, 720));
    expect(find.byKey(const Key('web.menu.button')), findsNothing);
    expect(find.byKey(const Key('web.allGames')), findsOneWidget);
    expect(find.byKey(const Key('web.panel.all')), findsOneWidget);
  });

  // ---- "no action always leads to the next round" (owner, 19 Dec 2026) ----------------------------------------------
  // After a pass the countdown (5 seconds) must start the next round by itself, whatever game, wherever the pass was
  // made; Stop is the only thing that cancels it.

  AutoProgress about(String key, Difficulty d, {int right = 9}) {
    var p = const AutoProgress();
    for (var i = 0; i < right; i++) {
      p = p.answer(key, d, true);
    }
    return p;
  }

  Future<void> startAuto(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('web.bar.topic')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('web.topic.auto')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('Learn: a pass in the middle of a round (first answer of 10) shows the card 1.1 s later and the countdown starts the next round', (tester) async {
    await _pump(tester, _pool(), WebState(), seed: {'amc.auto': about('maths/7/alpha', Difficulty.easy).encode()});
    await startAuto(tester);
    expect(find.byKey(NextTopicIds.card), findsNothing);
    await _answer(tester, 1);
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.byKey(NextTopicIds.card), findsNothing, reason: 'the answer feedback is seen first');
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(NextTopicIds.card), findsOneWidget);
    expect(find.text('Starting in 5'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 4900));
    expect(find.byKey(NextTopicIds.card), findsOneWidget, reason: 'not before 5 seconds');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(NextTopicIds.card), findsNothing);
    expect(find.byKey(const Key('web.auto.bar')), findsOneWidget);
    expect(find.textContaining('Beta activity'), findsWidgets);
    expect(find.byKey(const Key('quiz.option.0')), findsOneWidget, reason: 'the next round is on its first question');
    // and nothing else fires later (no double start, no second card)
    await tester.pump(const Duration(seconds: 20));
    expect(find.byKey(NextTopicIds.card), findsNothing);
    expect(find.byKey(const Key('quiz.option.0')), findsOneWidget);
  });

  testWidgets('Learn: the passing answer is the last of the round (the summary is on screen), the card still takes over and goes on', (tester) async {
    await _pump(tester, _pool(), WebState());
    await startAuto(tester);
    await _answer(tester, 10);
    await tester.pump(const Duration(milliseconds: 1200));
    expect(find.byKey(NextTopicIds.card), findsOneWidget);
    await tester.pump(const Duration(seconds: 5, milliseconds: 400));
    expect(find.byKey(NextTopicIds.card), findsNothing);
    expect(find.byKey(const Key('quiz.option.0')), findsOneWidget);
    expect(find.textContaining('Beta activity'), findsWidgets);
  });

  testWidgets('Learn: the player hits Done on the summary within the 1.1 s of the passing answer; the card shows by itself and goes on', (tester) async {
    await _pump(tester, _pool(), WebState());
    await startAuto(tester);
    await _answer(tester, 10);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('quiz.summary')), findsOneWidget);
    await tester.tap(find.byKey(const Key('quiz.next')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(NextTopicIds.card), findsOneWidget);
    expect(find.text('Starting in 5'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    expect(find.byKey(NextTopicIds.card), findsNothing);
    expect(find.textContaining('Beta activity'), findsWidgets);
    expect(find.byKey(const Key('quiz.option.0')), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('the tab loses focus (hidden, paused) while the card counts down: the round still starts', (tester) async {
    await _pump(tester, _pool(), WebState(), seed: {'amc.auto': about('maths/7/alpha', Difficulty.easy).encode()});
    await startAuto(tester);
    await _answer(tester, 1);
    await tester.pump(const Duration(milliseconds: 1300));
    expect(find.byKey(NextTopicIds.card), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 8));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(NextTopicIds.card), findsNothing);
    expect(find.textContaining('Beta activity'), findsWidgets);
  });

  testWidgets('a real-time game (shared results): a pass in the middle of the round shows the card at the round end and the countdown starts the next round', (tester) async {
    await _pump(tester, _pool(), WebState(),
        launch: const WebLinkLaunch(auto: true, gameId: 'flash_review'),
        size: const Size(1280, 720),
        seed: {'amc.auto': about('maths/7/alpha', Difficulty.easy).encode()});
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('flash_review.start')), findsOneWidget);
    await tester.tap(find.byKey(const Key('flash_review.start')));
    await tester.pump();
    await _flash(tester, 1);
    // the pass happened (first answer); the round is NOT cut short: no card yet
    expect(AutoProgress.parse(memoryStorage['amc.auto']).of('maths/7/alpha').easy.complete, isTrue);
    await tester.pump(const Duration(seconds: 3));
    expect(find.byKey(NextTopicIds.card), findsNothing);
    await _flash(tester, 9);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.byKey(NextTopicIds.card), findsOneWidget);
    expect(find.text('Starting in 5'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5, milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 100)); // the post-frame start of the new round
    expect(find.byKey(NextTopicIds.card), findsNothing);
    expect(find.byKey(const Key('flash_review.flip')), findsOneWidget, reason: 'the next round of this game starts at once (no Start screen in between)');
    expect(find.textContaining('Beta activity'), findsWidgets);
    await tester.pump(const Duration(seconds: 20));
    expect(find.byKey(const Key('flash_review.flip')), findsOneWidget);
    expect(find.byKey(NextTopicIds.card), findsNothing);
  });

  testWidgets('a real-time game: the pass is the last answer of the round, the card is on the results and goes on', (tester) async {
    await _pump(tester, _pool(), WebState(),
        launch: const WebLinkLaunch(auto: true, gameId: 'flash_review'), size: const Size(390, 844));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.byKey(const Key('flash_review.start')));
    await tester.pump();
    await _flash(tester, 10);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.byKey(NextTopicIds.card), findsOneWidget);
    await tester.pump(const Duration(seconds: 5, milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(NextTopicIds.card), findsNothing);
    expect(find.byKey(const Key('flash_review.start')), findsNothing, reason: 'no Start screen: the round began by itself');
    expect(find.byKey(const Key('flash_review.flip')), findsOneWidget);
    expect(find.textContaining('Beta activity'), findsWidgets);
  });

  testWidgets('a real-time game: the player leaves the round (X) after the pass, before the end: the shell card counts down and goes on', (tester) async {
    await _pump(tester, _pool(), WebState(),
        launch: const WebLinkLaunch(auto: true, gameId: 'flash_review'),
        size: const Size(1280, 720),
        seed: {'amc.auto': about('maths/7/alpha', Difficulty.easy).encode()});
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.byKey(const Key('flash_review.start')));
    await tester.pump();
    await _flash(tester, 1);
    await tester.tap(find.byKey(const Key('flash_review.exit')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.byKey(NextTopicIds.card), findsOneWidget);
    await tester.pump(const Duration(seconds: 5, milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(NextTopicIds.card), findsNothing);
    expect(find.byKey(const Key('flash_review.start')), findsNothing, reason: 'no Start screen: the round began by itself');
    expect(find.byKey(const Key('flash_review.flip')), findsOneWidget);
    expect(find.textContaining('Beta activity'), findsWidgets);
  });

  testWidgets('Stop on the results card (shared results), then Go now: starts once; the countdown never restarts after Stop', (tester) async {
    await _pump(tester, _pool(), WebState(),
        launch: const WebLinkLaunch(auto: true, gameId: 'flash_review'), size: const Size(1280, 720));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.byKey(const Key('flash_review.start')));
    await tester.pump();
    await _flash(tester, 10);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.byKey(NextTopicIds.stop));
    await tester.pump(const Duration(seconds: 40));
    expect(find.byKey(NextTopicIds.card), findsOneWidget);
    expect(find.text('Stopped'), findsOneWidget);
    await tester.tap(find.byKey(NextTopicIds.go));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(NextTopicIds.card), findsNothing);
    expect(find.byKey(const Key('flash_review.start')), findsNothing, reason: 'no Start screen: the round began by itself');
    expect(find.byKey(const Key('flash_review.flip')), findsOneWidget);
    expect(find.textContaining('Beta activity'), findsWidgets);
  });

  testWidgets('the last difficulty of the last activity: the "all done" card has no countdown and no timer is left running', (tester) async {
    var p = const AutoProgress();
    for (final k in ['maths/7/alpha', 'maths/7/beta']) {
      for (final d in Difficulty.values) {
        if (k == 'maths/7/beta' && d == Difficulty.hard) continue;
        for (var i = 0; i < 10; i++) {
          p = p.answer(k, d, true);
        }
      }
    }
    for (var i = 0; i < 9; i++) {
      p = p.answer('maths/7/beta', Difficulty.hard, true);
    }
    await _pump(tester, _pool(), WebState(), seed: {'amc.auto': p.encode()});
    await startAuto(tester);
    expect(tester.widget<Text>(find.byKey(const Key('web.auto.difficulty'))).data, 'hard');
    await _answer(tester, 1);
    await tester.pump(const Duration(milliseconds: 1300));
    expect(find.byKey(NextTopicIds.card), findsOneWidget);
    expect(find.byKey(NextTopicIds.countdown), findsNothing);
    expect(find.byKey(NextTopicIds.go), findsNothing);
    await tester.pump(const Duration(seconds: 30));
    expect(find.byKey(NextTopicIds.card), findsOneWidget, reason: 'nothing to go to: it stays until the player picks a topic');
  });

  testWidgets('the next topic has a lesson the player has not read: the countdown still starts the round (the lesson is not put in between)', (tester) async {
    await _pump(tester, _pool(), WebState(), lessonFor: _lessonOfBeta, seed: {'amc.auto': about('maths/7/alpha', Difficulty.easy).encode()});
    await startAuto(tester);
    expect(find.byKey(const Key('lesson.screen')), findsNothing, reason: 'alpha has no lesson');
    await _answer(tester, 1);
    await tester.pump(const Duration(milliseconds: 1300));
    expect(find.byKey(NextTopicIds.card), findsOneWidget);
    await tester.pump(const Duration(seconds: 5, milliseconds: 400));
    expect(find.byKey(const Key('lesson.screen')), findsNothing);
    expect(find.byKey(const Key('quiz.option.0')), findsOneWidget);
    expect(find.textContaining('Beta activity'), findsWidgets);
  });
}
