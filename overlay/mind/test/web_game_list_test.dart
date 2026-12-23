// The puzzle builds' own game list follows the homepage rule (owner, 2026-12-24): only approved games for players, or
// the states the saved `amc.show` picks. In tests catalog.json is never read, so every state is unknown (= backlog).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:APP_PKG/ui/game_registry.dart';
import 'package:APP_PKG/web_product/main_web.dart';
import 'package:APP_PKG/web_product/web_catalog.dart';
import 'package:APP_PKG/web_product/web_platform.dart';

void main() {
  final tiles = find.byWidgetPredicate((w) => w is InkWell && '${w.key}'.contains('web.game.'));

  Future<void> open(WidgetTester tester, String? show) async {
    memoryStorage.remove(showStorageKey);
    if (show != null) memoryStorage[showStorageKey] = show;
    addTearDown(() => memoryStorage.remove(showStorageKey));
    await tester.pumpWidget(MaterialApp(home: GameList(title: 'Puzzle games', games: appGames)));
    await tester.pump();
  }

  for (final show in [null, 'prod', 'dev']) {
    testWidgets('a game not known to be in the picked state is not listed (show: $show)', (tester) async {
      await open(tester, show);
      expect(tiles, findsNothing);
      expect(find.byKey(const Key('web.gameList.empty')), findsOneWidget);
      await tester.tap(find.text('All games'));
      expect(navigated.last, '/go/');
    });
  }

  testWidgets('show: all lists the games', (tester) async {
    await open(tester, 'all');
    expect(tiles, findsWidgets);
    expect(find.byKey(const Key('web.gameList.empty')), findsNothing);
  });
}
