// The top bar's More menu (owner, 23 Dec 2026): buttons that do not fit are in it, and nothing is cut off.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/engine/engine.dart' show DifficultyMode, PlayFlow;
import 'package:APP_PKG/web_product/web_bar.dart';
import 'package:APP_PKG/web_product/web_catalog.dart';
import 'package:APP_PKG/web_product/web_platform_stub.dart';
import 'package:APP_PKG/web_product/web_rules.dart';
import 'package:APP_PKG/web_product/web_state_model.dart';

void main() {
  const more = Key('web.bar.more');
  const keys = ['web.bar.game', 'web.rules.button', 'web.bar.year', 'web.flow.button', 'web.bar.topic', 'web.bar.difficulty', 'web.bar.lesson', 'web.bar.known', 'web.bar.learn'];
  final log = <String>[];

  setUp(() {
    memoryStorage.clear();
    log.clear();
  });

  Future<void> pump(WidgetTester t, double width, {String topic = 'Multiplying and dividing negative numbers', bool dot = false}) async {
    t.view.physicalSize = Size(width, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final ref = TopicRef('maths', 8, 'x', topic);
    await t.pumpWidget(MaterialApp(
      home: RulesGate(
        gameId: 'door_runner',
        autoOpen: false,
        actions: [
          GameMenuButton(catalog: const WebCatalog([], []), year: 8, currentSlug: 's', currentGameId: 'door_runner', currentTitle: 'Door runner', onPick: (_) {}),
          YearButton(year: 8, years: const [7, 8], onPick: (y) => log.add('year $y')),
          FlowButton(flow: PlayFlow.practice, timedAvailable: false, onPick: (f) => log.add(f.name)),
          TopicButton(topics: [ref], state: WebState(), current: ref, onOpen: (_) {}, onToggleKnown: (_) {}),
          DifficultyButton(mode: DifficultyMode.auto, onPick: (m) => log.add(m.name)),
          for (final (k, l) in [('lesson', 'Lesson'), ('known', 'I know this'), ('learn', 'Learn')])
            BarButton(key: Key('web.bar.$k'), color: BarColors.learn, icon: Icons.menu_book, label: l, dot: dot && k == 'lesson', onPressed: () => log.add(k)),
        ],
        child: const SizedBox.expand(),
      ),
    ));
    await t.pumpAndSettle();
  }

  Set<String> onBar() => {for (final k in keys) if (find.byKey(Key(k)).evaluate().isNotEmpty) k};

  for (final width in const [700.0, 768.0, 1024.0, 1100.0, 1280.0, 1440.0, 1920.0, 3000.0]) {
    testWidgets('at ${width.toInt()} wide every button is whole on the bar or in the More menu', (t) async {
      await pump(t, width);
      expect(t.takeException(), isNull);
      final bar = t.getRect(find.byKey(const Key('web.bar.actions')));
      final seen = onBar();
      expect(seen, containsAll(['web.bar.game', 'web.bar.topic']));
      var x = bar.left;
      for (final k in keys.where(seen.contains)) {
        final r = t.getRect(find.byKey(Key(k)));
        expect(r.left, greaterThanOrEqualTo(x - 0.01), reason: k);
        expect(r.right, lessThanOrEqualTo(bar.right + 0.01), reason: k);
        x = r.right;
      }
      if (seen.length == keys.length) {
        expect(find.byKey(more), findsNothing);
        return;
      }
      expect(t.getRect(find.byKey(more)).right, lessThanOrEqualTo(bar.right + 0.01));
      await t.tap(find.byKey(more));
      await t.pumpAndSettle();
      expect(onBar(), keys.toSet());
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('no More button when everything fits', (t) async {
    await pump(t, 3000);
    expect(find.byKey(more), findsNothing);
    expect(onBar(), keys.toSet());
  });

  testWidgets('a button in the menu acts, and the menu closes', (t) async {
    await pump(t, 768);
    expect(onBar(), isNot(contains('web.bar.learn')));
    await t.tap(find.byKey(more));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('web.bar.learn')));
    await t.pumpAndSettle();
    expect(log, ['learn']);
    expect(find.byKey(const Key('web.bar.learn')), findsNothing);
  });

  testWidgets('a picker in the menu opens its dialog and the choice counts', (t) async {
    await pump(t, 768);
    expect(onBar(), isNot(contains('web.bar.difficulty')));
    await t.tap(find.byKey(more));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('web.bar.difficulty')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('web.bar.difficulty')), findsNothing); // the menu closed under the dialog
    await t.tap(find.byKey(const Key('web.difficulty.hard')));
    await t.pumpAndSettle();
    expect(log, ['hard']);
    expect(t.takeException(), isNull);
  });

  testWidgets('the menu works from the keyboard, and Tab never stops on a button that is not on the bar', (t) async {
    await pump(t, 768);
    final button = t.getRect(find.byKey(more));
    var reached = false;
    for (var i = 0; i < 20 && !reached; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      final f = FocusManager.instance.primaryFocus!;
      reached = f.rect.overlaps(button) && f.rect.width <= button.width;
      final hidden = f.context!.findAncestorWidgetOfExactType<BarButton>()?.key;
      if (hidden != null) expect(find.byKey(hidden), findsOneWidget);
    }
    expect(reached, isTrue);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(onBar(), keys.toSet());
  });

  testWidgets('the More button carries the dot of a Lesson button in its menu', (t) async {
    bool dotted() => t.widget<Badge>(find.descendant(of: find.byKey(more), matching: find.byType(Badge))).isLabelVisible;
    await pump(t, 768);
    expect(dotted(), isFalse);
    await pump(t, 768, dot: true);
    expect(onBar(), isNot(contains('web.bar.lesson')));
    expect(dotted(), isTrue);
  });

  testWidgets('widening the window brings the buttons back', (t) async {
    await pump(t, 768);
    expect(find.byKey(more), findsOneWidget);
    t.view.physicalSize = const Size(3000, 800);
    await t.pumpAndSettle();
    expect(find.byKey(more), findsNothing);
    expect(onBar(), keys.toSet());
  });
}
