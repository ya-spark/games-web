// The full screen button of the top bar (owner, 23 Dec 2026).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:APP_PKG/web_product/web_bar.dart';
import 'package:APP_PKG/web_product/web_fullscreen.dart';
import 'package:APP_PKG/web_product/web_platform_stub.dart';
import 'package:APP_PKG/web_product/web_rules.dart';

class _Game extends StatefulWidget {
  const _Game();
  @override
  State<_Game> createState() => _GameState();
}

class _GameState extends State<_Game> {
  int n = 0;
  @override
  Widget build(BuildContext context) =>
      Center(child: TextButton(key: const Key('game.tap'), onPressed: () => setState(() => n++), child: Text('taps $n')));
}

void main() {
  const button = Key('web.fullscreen.button');

  setUp(() {
    memoryStorage.clear();
    stubFullscreenSupported = true;
    setFullscreen(false);
  });

  Future<void> pump(WidgetTester t, Size size) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: RulesGate(
        gameId: 'door_runner',
        autoOpen: false,
        title: 'Door runner · Multiplying and dividing negative numbers',
        actions: [
          for (final (k, l) in [('game', 'Game: Door runner'), ('year', 'Year 8'), ('flow', 'Practice'), ('topic', 'Activity')])
            BarButton(key: Key('a.$k'), color: BarColors.topic, icon: Icons.list_alt, label: l, onPressed: () {}),
        ],
        child: const _Game(),
      ),
    ));
    await t.pumpAndSettle();
  }

  for (final size in const [Size(320, 640), Size(390, 844), Size(844, 390), Size(768, 1024), Size(1280, 720)]) {
    testWidgets('at ${size.width.toInt()} wide it is on the bar and nothing overflows', (t) async {
      await pump(t, size);
      expect(find.byKey(button), findsOneWidget);
      expect(t.getSize(find.byKey(button)).width, kBarIconSize.width);
      expect(t.getRect(find.byKey(button)).right, lessThanOrEqualTo(size.width));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('goes full screen and back, and follows Esc', (t) async {
    await pump(t, const Size(1280, 720));
    await t.tap(find.byKey(button));
    await t.pumpAndSettle();
    expect(isFullscreen(), isTrue);
    expect(find.byIcon(Icons.fullscreen_exit), findsOneWidget);
    await t.tap(find.byKey(button));
    await t.pumpAndSettle();
    expect(isFullscreen(), isFalse);
    setFullscreen(true);
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.fullscreen_exit), findsOneWidget);
    setFullscreen(false); // what Esc does
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.fullscreen), findsOneWidget);
  });

  testWidgets('not shown where the browser cannot do it (iPhone Safari)', (t) async {
    stubFullscreenSupported = false;
    await pump(t, const Size(390, 844));
    expect(find.byKey(button), findsNothing);
    expect(find.byKey(const Key('web.theme.button')), findsOneWidget);
  });

  testWidgets('on a tablet the two icons leave the pickers all but 80 px of the bar', (t) async {
    await pump(t, const Size(768, 1024));
    expect(t.getRect(find.byKey(const Key('web.bar.actions'))).right, 768 - 2 * kBarIconSize.width);
  });

  testWidgets('the round is kept when full screen crosses the panel width', (t) async {
    await pump(t, const Size(1000, 700));
    await t.tap(find.byKey(const Key('game.tap')));
    await t.pump();
    t.view.physicalSize = const Size(1440, 900);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('web.panel.all')), findsOneWidget);
    expect(find.text('taps 1'), findsOneWidget);
  });
}
