// The right column: how to play during a round, an ad only after a round and only when ads may show.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/web_product/web_ads.dart';
import '../lib/web_product/web_platform.dart';

void main() {
  tearDown(() {
    stubAdPlaces.clear();
    webRoundOver.value = false;
  });

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: SizedBox(width: 240, height: 700, child: WebRightColumn(gameId: 'door_runner')))),
      );

  testWidgets('no ad during a round, even when ads are on', (tester) async {
    stubAdPlaces.add('side');
    await pump(tester);
    expect(find.byKey(const Key('web.howTo')), findsOneWidget);
    expect(find.text('Advertisement'), findsNothing);
  });

  testWidgets('after a round the ad shows, labelled; a new round brings the card back', (tester) async {
    stubAdPlaces.add('side');
    await pump(tester);
    setWebRoundOver(true);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('web.ad.side')), findsOneWidget);
    expect(find.text('Advertisement'), findsOneWidget);
    setWebRoundOver(false);
    await tester.pumpAndSettle();
    expect(find.text('Advertisement'), findsNothing);
    expect(find.byKey(const Key('web.howTo')), findsOneWidget);
  });

  testWidgets('with ads off the card stays after a round', (tester) async {
    await pump(tester);
    setWebRoundOver(true);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('web.howTo')), findsOneWidget);
    expect(find.text('Advertisement'), findsNothing);
  });
}
