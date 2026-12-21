// Tests of the W7 side panel numbers and layout. build_game.sh copies this file into the app's test folder.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:game_core/engine/content/auto_select.dart';
import 'package:game_core/kit/kit.dart' show GameScoreChip;

import '../lib/web_product/web_build_info.dart';
import '../lib/web_product/web_platform.dart';
import '../lib/web_product/web_progress_view.dart';
import '../lib/web_product/web_shell_layout.dart';

void main() {
  test('coins are read tolerantly and absent means no chip', () {
    expect(parseCoins(null), isNull);
    expect(parseCoins('x'), isNull);
    expect(parseCoins('12'), 12);
    expect(parseCoins('{"v":1,"balance":30}'), 30);
    expect(parseCoins('{"balance":-3}'), isNull);
  });

  test('achievements come from the saved state', () {
    final store = <String, String>{
      'amc.state': '{"v":1,"topics":{"maths/3/a":"known","maths/3/b":"practising","maths/3/c":"skipped"},"lessons":{"maths/3/a":{"v":1}}}',
    };
    final v = WebProgressView.read((k) => store[k], yearTopicKeys: ['maths/3/a']);
    expect(v.stars, 1);
    expect(v.started, 2);
    expect(v.coins, isNull);
    expect([for (final a in v.achievements) a.earned], [true, false, false, true, true]);
    expect(WebProgressView.read((k) => null).earned, 0);
  });

  test('the star lights when every offered difficulty is passed (owner, 21 Dec 2026)', () {
    DifficultyRecord done() => const DifficultyRecord(complete: true);
    final easyOnly = ActivityProgress(easy: done());
    final all = ActivityProgress(easy: done(), medium: done(), hard: done());
    final hardOnly = ActivityProgress(hard: done()); // played hard-set: easy and medium are covered by it
    const offerAll = ActivityOffer('k', easy: 20, medium: 20, hard: 20);
    const offerTwo = ActivityOffer('k', easy: 20, medium: 20, hard: 5); // hard has too few questions in this game
    expect(activityMastered(easyOnly, offerAll), isFalse);
    expect(activityMastered(all, offerAll), isTrue);
    expect(activityMastered(hardOnly, offerAll), isTrue);
    expect(activityMastered(hardOnly, null), isTrue);
    expect(activityMastered(ActivityProgress(easy: done(), medium: done()), offerTwo), isTrue);
    expect(activityMastered(ActivityProgress(easy: done(), medium: done()), null), isFalse);
    expect(activityMastered(const ActivityProgress(), const ActivityOffer('k', easy: 3, medium: 0, hard: 0)), isFalse);
  });

  test('difficulty medals and the streak come from what is saved; an old streak is 0', () {
    final store = <String, String>{
      'amc.auto': '{"v":1,"a":{"a":{"e":{"r":"1111111100","c":true,"n":10},"m":{"r":"1","n":1}},"b":{"e":{"r":"1111111111","c":true,"n":10},"m":{"r":"1111111111","c":true,"n":10}}}}',
      'amc.streak': '{"d":"2026-12-19","n":4}',
    };
    final v = WebProgressView.read((k) => store[k]);
    expect((v.doneEasy, v.doneMedium, v.doneHard), (2, 1, 0));
    expect(readStreak('{"d":"2026-12-19","n":4}', DateTime(2026, 12, 19, 9)), 4);
    expect(readStreak('{"d":"2026-12-18","n":4}', DateTime(2026, 12, 19)), 4);
    expect(readStreak('{"d":"2026-12-10","n":4}', DateTime(2026, 12, 19)), 0);
    expect(readStreak('nope', DateTime(2026, 12, 19)), 0);
  });

  test('the versions come from build-info.json, seven characters each, unknown left out', () {
    final i = WebBuildInfo.parse('{"appCommit":"4b7e5c4a13b929b63a63f6ceec0bc56e6662fcbb","gamesCommit":"00ea1bcfc672877da1352c57f338ba96058cdc67","gamesWebCommit":"unknown"}');
    expect((i.app, i.games, i.site), ('4b7e5c4', '00ea1bc', null));
    expect(WebBuildInfo.parse('x').isEmpty, isTrue);
    expect(WebBuildInfo.parse(null).isEmpty, isTrue);
  });

  testWidgets('wide: panel with two blocks, no year or topic; narrow: no panel', (tester) async {
    memoryStorage['amc.state'] = '{"v":1,"year":3,"topics":{"maths/3/a":"known"}}';
    Future<void> pump(Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: WebPanelsLayout(gameId: 'sudoku', child: SizedBox.expand(key: Key('game')))),
      ));
    }

    await pump(const Size(1280, 720));
    expect(find.byKey(const Key('web.panel.all')), findsOneWidget);
    expect(find.byKey(const Key('web.panel.stars')), findsOneWidget);
    expect(find.byKey(const Key('web.panel.ladder')), findsOneWidget);
    expect(find.byKey(const Key('web.panel.badges')), findsOneWidget);
    expect(find.text('Achievements  1 of 6'), findsOneWidget);
    // no separate "Score, Best" strip above the game any more: nothing but the game in its column
    expect(find.byType(GameScoreChip), findsNothing);
    expect(find.textContaining('Year'), findsNothing);
    expect(tester.getSize(find.byKey(const Key('game'))).width, lessThanOrEqualTo(1000));
    // the student report sits next to My stars and opens in a new tab (owner, 21 Dec 2026)
    await tester.ensureVisible(find.byKey(const Key('web.panel.report')));
    await tester.tap(find.byKey(const Key('web.panel.report')));
    expect(openedInNewTab.last, '/report.html');
    await pump(const Size(1099, 720));
    expect(find.byKey(const Key('web.panel.all')), findsNothing);
    await pump(const Size(390, 844));
    expect(find.byKey(const Key('web.sidePanel')), findsNothing);
    expect(find.byKey(const Key('web.progressStrip')), findsOneWidget);
    expect(find.byKey(const Key('web.strip.report')), findsOneWidget);
  });
}
