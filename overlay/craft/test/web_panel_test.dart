// Tests of the W7 side panel numbers and layout. build_game.sh copies this file into the app's test folder.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
      'amc.state': '{"v":1,"topics":{"maths/3/a":"known","maths/3/b":"practising"},"lessons":{"maths/3/a":{"v":1}}}',
      'amc.proved': '1',
    };
    final v = WebProgressView.read((k) => store[k], yearTopicKeys: ['maths/3/a']);
    expect(v.stars, 1);
    expect(v.started, 2);
    expect(v.coins, isNull);
    expect([for (final a in v.achievements) a.earned], [true, false, false, true, true, true]);
    expect(WebProgressView.read((k) => null).earned, 0);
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
    expect(find.byKey(const Key('web.panel.game')), findsOneWidget);
    expect(find.text('All games'), findsOneWidget);
    expect(find.text('This game'), findsOneWidget);
    expect(find.textContaining('Year'), findsNothing);
    expect(tester.getSize(find.byKey(const Key('game'))).width, lessThanOrEqualTo(1000));
    await pump(const Size(1099, 720));
    expect(find.byKey(const Key('web.panel.all')), findsNothing);
    await pump(const Size(390, 844));
    expect(find.byKey(const Key('web.sidePanel')), findsNothing);
    expect(find.byKey(const Key('web.progressStrip')), findsOneWidget);
  });
}
