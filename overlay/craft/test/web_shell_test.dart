// Tests of the Craft web shell (W6): year gate, default topic, all-done screen, topic sheet and undo. build_game.sh
// copies this file into the app's test folder with the overlay and replaces APP_PKG with the app's package name
// (the three Craft apps have different ones).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:APP_PKG/core/services.dart';
import 'package:game_core/engine/engine.dart';
import 'package:APP_PKG/ui/game_registry.dart';
import 'package:APP_PKG/ui/kit/ds_art.dart' show DsGameArt;
import 'package:APP_PKG/ui/quick_quiz_screen.dart';
import 'package:APP_PKG/web_product/craft_shell.dart';
import 'package:APP_PKG/web_product/web_catalog.dart';
import 'package:APP_PKG/web_product/web_platform.dart';
import 'package:APP_PKG/web_product/web_rules.dart' show RulesGate;
import 'package:APP_PKG/web_product/web_state_model.dart';
import 'helpers/fake_services.dart';

PoolItem _item(String id, String subject, int year, String topic, [String type = 'mcq']) => PoolItem(
      item: ContentItem({
        'id': id,
        'type': type,
        'seq': 1,
        'difficulty': 1,
        'explanation': 'e',
        'prompt': 'Question $id',
        'options': ['a', 'b'],
        'correct': 0,
      }),
      packId: 'pk',
      subject: subject,
      year: year,
      topic: topic,
    );

const _yaml = '''
maths:
  3:
    alpha: Alpha topic
    beta: Beta topic
  4:
    gamma: Gamma topic
''';

const _extraYaml = '''
english:
  3:
    zeta: Zeta topic
''';

/// Opens the bar's More menu when there is one.
Future<void> _openMore(WidgetTester tester) async {
  final more = find.byKey(const Key('web.bar.more'));
  if (more.evaluate().isEmpty) return;
  await tester.tap(more);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// Taps a top bar button, inside the More menu when it does not fit the bar (the test font is about twice as wide as the
/// real one, so the bar is often full here).
Future<void> _tapBar(WidgetTester tester, String key) async {
  if (find.byKey(Key(key)).evaluate().isEmpty) await _openMore(tester);
  await tester.tap(find.byKey(Key(key)));
}

class _Harness extends StatefulWidget {
  const _Harness({required this.services, required this.state, this.year, this.launch = WebLinkLaunch.none, this.extra = const [], this.lessonFor});
  final Future<Lesson?> Function(TopicRef)? lessonFor;
  final List<PoolItem> extra;
  final WebLinkLaunch launch;
  final Services services;
  final WebState state;
  final int? year;
  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  late int? year = widget.year;
  @override
  Widget build(BuildContext context) {
    final open = [
      for (final t in ['alpha', 'beta'])
        for (var i = 0; i < 6; i++) _item('$t$i', 'maths', 3, t),
      for (var i = 0; i < 6; i++) _item('g$i', 'maths', 4, 'gamma'),
      ...widget.extra,
    ];
    return ServicesScope(
      services: widget.services,
      child: MaterialApp(
        home: CraftShell(
          services: widget.services,
          packs: const [],
          open: open,
          topics: Topics.parse(_yaml + (widget.extra.isEmpty ? '' : _extraYaml)),
          years: const [3, 4],
          year: year,
          onYear: (y) => setState(() => year = y),
          launch: widget.launch,
          state: widget.state,
          lessonFor: widget.lessonFor,
        ),
      ),
    );
  }
}

Future<void> _pump(WidgetTester tester, WebState state,
    {int? year, WebLinkLaunch launch = WebLinkLaunch.none, List<PoolItem> extra = const [], Size size = const Size(900, 1400), String show = 'all', Future<Lesson?> Function(TopicRef)? lessonFor}) async {
  // The game pages offer only the games the homepage rule shows; these tests switch between all of them.
  memoryStorage[showStorageKey] = show;
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final s = await buildFakeServices(contentEnabled: true);
  await tester.pumpWidget(_Harness(services: s, state: state, year: year, launch: launch, extra: extra, lessonFor: lessonFor));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

Lesson _lesson() => Lesson.fromJson({
      'id': 'p.lesson',
      'pack': 'p',
      'version': 2,
      'title': 'Alpha lesson',
      'summary': 'A short lesson for the test.',
      'readMinutes': 2,
      'sections': [
        {'type': 'explain', 'heading': 'Explain it', 'text': ['This is the explanation of the alpha topic.']},
        {
          'type': 'example',
          'heading': 'Example',
          'problem': 'What is 1 + 1?',
          'steps': [
            {'text': 'Add the numbers.'},
            {'text': 'The answer is 2.'},
          ],
          'answer': '2',
        },
        {'type': 'try', 'text': 'Ready to try it?', 'count': 4},
      ],
    });

Future<Lesson?> _alphaLesson(TopicRef t) async => t.id == 'alpha' ? _lesson() : null;

/// A few frames: the screen under a lesson may show a spinner, so `pumpAndSettle` would never settle.
Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
}

void main() {
  group('lessons', () {
    testWidgets('first visit opens the lesson with Skip; Skip starts the questions and is remembered', (tester) async {
      final state = WebState();
      await _pump(tester, state, year: 3, lessonFor: _alphaLesson);
      expect(find.byKey(const Key('lesson.screen')), findsOneWidget);
      expect(find.byKey(const Key('lesson.skip')), findsOneWidget);
      await tester.tap(find.byKey(const Key('lesson.skip')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const Key('lesson.screen')), findsNothing);
      expect(find.byKey(const Key('quiz.screen')), findsOneWidget);
      expect(state.lessons['maths/3/alpha']!.skipped, isTrue);
      expect(state.lessons['maths/3/alpha']!.opensFirst, isFalse);
      expect(WebState.parse(state.encode()).lessons['maths/3/alpha']!.skipped, isTrue);
    });

    testWidgets('reading to the end remembers the version; the next visit goes straight to the quiz', (tester) async {
      final state = WebState();
      await _pump(tester, state, year: 3, lessonFor: _alphaLesson);
      for (var i = 0; i < 8 && tester.any(find.byKey(const Key('lesson.next'))); i++) {
        await tester.tap(find.byKey(const Key('lesson.next')));
        await _settle(tester);
      }
      await tester.tap(find.byKey(const Key('lesson.try')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(state.lessons['maths/3/alpha']!.seen, 2);
      expect(find.byKey(const Key('quiz.screen')), findsOneWidget);
      // a later visit: the quiz opens directly and the bar has a Lesson button
      await _pump(tester, state, year: 3, lessonFor: _alphaLesson);
      expect(find.byKey(const Key('lesson.screen')), findsNothing);
      expect(find.byKey(const Key('quiz.screen')), findsOneWidget);
      await _openMore(tester);
      expect(find.byKey(const Key('web.bar.lesson')), findsOneWidget);
    });

    testWidgets('the Lesson button reopens it, and Back to questions returns to the same question', (tester) async {
      final state = WebState()..lessons['maths/3/alpha'] = LessonMark(seen: 2);
      await _pump(tester, state, year: 3, lessonFor: _alphaLesson);
      expect(find.byKey(const Key('lesson.screen')), findsNothing);
      final prompt = tester.widget<Text>(find.byKey(const Key('quiz.prompt'))).data;
      await _tapBar(tester, 'web.bar.lesson');
      await _settle(tester);
      expect(find.byKey(const Key('lesson.screen')), findsOneWidget);
      expect(find.text('Back to questions'), findsOneWidget);
      await tester.tap(find.byKey(const Key('lesson.skip')));
      await _settle(tester);
      expect(find.byKey(const Key('lesson.screen')), findsNothing);
      expect(tester.widget<Text>(find.byKey(const Key('quiz.prompt'))).data, prompt);
      expect(state.lessons['maths/3/alpha']!.seen, 2); // reopening changes nothing
    });

    testWidgets('a skipped lesson stays one tap away above the questions, on a phone too', (tester) async {
      final state = WebState()..lessons['maths/3/alpha'] = LessonMark(skipped: true);
      await _pump(tester, state, year: 3, size: const Size(390, 844), lessonFor: _alphaLesson);
      expect(find.byKey(const Key('lesson.screen')), findsNothing);
      expect(find.byKey(const Key('web.strip.lesson')).hitTestable(), findsOneWidget);
      await tester.tap(find.byKey(const Key('web.strip.lesson')));
      await _settle(tester);
      expect(find.byKey(const Key('lesson.screen')), findsOneWidget);
      await tester.tap(find.byKey(const Key('lesson.skip')));
      await _settle(tester);
      expect(find.byKey(const Key('quiz.screen')), findsOneWidget);
    });

    testWidgets('a game offers the lesson before its first answer, and Back returns to the game', (tester) async {
      final state = WebState();
      await _pump(tester, state, year: 3, size: const Size(390, 844), lessonFor: _alphaLesson,
          launch: const WebLinkLaunch(gameId: 'door_runner', subject: 'maths', year: 3, topic: 'alpha'));
      await _settle(tester);
      expect(find.byKey(const Key('web.topicStrip')), findsOneWidget);
      await tester.tap(find.byKey(const Key('web.strip.lesson')));
      await _settle(tester);
      expect(find.byKey(const Key('lesson.screen')), findsOneWidget);
      await tester.tap(find.text('Back to the game'));
      await _settle(tester);
      expect(find.byKey(const Key('lesson.screen')), findsNothing);
      expect(find.byKey(const Key('quiz.screen')), findsNothing); // the game, not Learn
      expect(find.byKey(const Key('web.topicStrip')), findsOneWidget);
      expect(state.lessons['maths/3/alpha']?.opensFirst ?? true, isTrue); // Learn still offers it first
    });

    testWidgets('a topic with no lesson opens the quiz at once and has no Lesson button', (tester) async {
      final state = WebState()..setStatus('maths/3/alpha', TopicStatus.known);
      await _pump(tester, state, year: 3, lessonFor: _alphaLesson);
      expect(find.byKey(const Key('lesson.screen')), findsNothing);
      expect(find.byKey(const Key('quiz.screen')), findsOneWidget);
      expect(find.byKey(const Key('web.bar.lesson')), findsNothing);
    });

    testWidgets('lesson link opens the lesson, with the quiz underneath', (tester) async {
      final state = WebState();
      await _pump(tester, state, year: 3,
          launch: const WebLinkLaunch(lesson: true, subject: 'maths', year: 3, topic: 'alpha'), lessonFor: _alphaLesson);
      expect(find.byKey(const Key('lesson.screen')), findsOneWidget);
      expect(find.text('Skip to questions'), findsOneWidget); // not read yet: the first visit
    });

    testWidgets('a lesson link to a lesson already read only reopens it', (tester) async {
      await _pump(tester, WebState()..lessons['maths/3/alpha'] = LessonMark(seen: 2), year: 3,
          launch: const WebLinkLaunch(lesson: true, subject: 'maths', year: 3, topic: 'alpha'), lessonFor: _alphaLesson);
      expect(find.text('Back to questions'), findsOneWidget);
    });

    testWidgets('finishing the lesson asks the number of questions on its last card', (tester) async {
      final state = WebState();
      await _pump(tester, state, year: 3, lessonFor: _alphaLesson);
      for (var i = 0; i < 8 && tester.any(find.byKey(const Key('lesson.next'))); i++) {
        await tester.tap(find.byKey(const Key('lesson.next')));
        await _settle(tester);
      }
      expect(find.text('Try 4 questions'), findsOneWidget);
      await tester.tap(find.byKey(const Key('lesson.try')));
      await _settle(tester);
      expect(find.text('Question 1 of 4'), findsOneWidget);
    });

    testWidgets('topic page link: Read the lesson and Start the questions', (tester) async {
      final state = WebState()..lessons['maths/3/alpha'] = LessonMark(seen: 2);
      await _pump(tester, state, year: 3,
          launch: const WebLinkLaunch(topicPage: true, subject: 'maths', year: 3, topic: 'alpha'), lessonFor: _alphaLesson);
      await _settle(tester);
      expect(find.byKey(const Key('topic.page')), findsOneWidget);
      expect(find.text('Alpha topic'), findsWidgets);
      expect(find.textContaining('Read the lesson (about 2 min)'), findsOneWidget);
      expect(find.byKey(const Key('lesson.updated')), findsNothing);
      await tester.tap(find.byKey(const Key('topic.start')));
      await _settle(tester);
      expect(find.byKey(const Key('topic.page')), findsNothing);
      expect(find.byKey(const Key('quiz.screen')), findsOneWidget);
    });

    testWidgets('topic page: reading the lesson to the end is remembered and starts the questions', (tester) async {
      final state = WebState()..lessons['maths/3/alpha'] = LessonMark(seen: 1);
      await _pump(tester, state, year: 3,
          launch: const WebLinkLaunch(topicPage: true, subject: 'maths', year: 3, topic: 'alpha'), lessonFor: _alphaLesson);
      await _settle(tester);
      // version 2 is newer than the 1 that was read: the page says so
      expect(find.byKey(const Key('lesson.updated')), findsOneWidget);
      expect(find.text('Lesson updated'), findsOneWidget);
      await tester.tap(find.byKey(const Key('topic.read')));
      await _settle(tester);
      expect(find.byKey(const Key('lesson.screen')), findsOneWidget);
      for (var i = 0; i < 8 && tester.any(find.byKey(const Key('lesson.next'))); i++) {
        await tester.tap(find.byKey(const Key('lesson.next')));
        await _settle(tester);
      }
      await tester.tap(find.byKey(const Key('lesson.try')));
      await _settle(tester);
      expect(state.lessons['maths/3/alpha']!.seen, 2); // the dot is gone now
      expect(find.text('Question 1 of 4'), findsOneWidget);
    });

    testWidgets('the Lesson button shows a dot when the lesson changed since it was read', (tester) async {
      final state = WebState()..lessons['maths/3/alpha'] = LessonMark(seen: 1);
      await _pump(tester, state, year: 3, lessonFor: _alphaLesson);
      await _settle(tester);
      await _openMore(tester);
      expect(find.descendant(of: find.byKey(const Key('web.bar.lesson')), matching: find.byType(Badge)), findsOneWidget);
      final fresh = WebState()..lessons['maths/3/alpha'] = LessonMark(seen: 2);
      await _pump(tester, fresh, year: 3, lessonFor: _alphaLesson);
      await _settle(tester);
      await _openMore(tester);
      expect(find.descendant(of: find.byKey(const Key('web.bar.lesson')), matching: find.byType(Badge)), findsNothing);
    });

    testWidgets('the topic list marks topics with a lesson and its Lesson button opens the topic page', (tester) async {
      final state = WebState()..lessons['maths/3/alpha'] = LessonMark(seen: 2);
      await _pump(tester, state, year: 3, lessonFor: _alphaLesson);
      await _settle(tester);
      await _tapBar(tester, 'web.bar.topic');
      await _settle(tester);
      expect(find.byKey(const Key('web.lesson.alpha')), findsOneWidget);
      expect(find.byKey(const Key('web.lesson.beta')), findsNothing);
      await tester.tap(find.byKey(const Key('web.lesson.alpha')));
      await _settle(tester);
      expect(find.byKey(const Key('topic.page')), findsOneWidget);
    });

    testWidgets('a round under 60 percent offers Read the lesson again; at 60 percent or more it does not', (tester) async {
      Future<void> dismissRules() async {
        if (tester.any(find.textContaining('Got it'))) {
          await tester.tap(find.textContaining('Got it'));
          await _settle(tester);
        }
      }

      Future<void> play(List<bool> right) async {
        await dismissRules();
        for (final r in right) {
          await tester.tap(find.byKey(Key('quiz.option.${r ? 0 : 1}')));
          await tester.pump();
          await tester.tap(find.byKey(const Key('quiz.next')));
          await tester.pump();
        }
      }

      final state = WebState()..lessons['maths/3/alpha'] = LessonMark(seen: 2);
      await _pump(tester, state, year: 3, lessonFor: _alphaLesson);
      await _settle(tester);
      // a lesson read to the end asks 4 questions through the last card; this round has the default 10 (capped by the pool of 6)
      final total = int.parse(RegExp(r'of (\d+)').firstMatch(tester.widget<Text>(find.textContaining('Question 1 of')).data!)!.group(1)!);
      await play([for (var i = 0; i < total; i++) false]);
      expect(find.byKey(const Key('quiz.summary')), findsOneWidget);
      await tester.tap(find.byKey(const Key('quiz.next'))); // Done
      await _settle(tester);
      expect(find.text('Round finished'), findsOneWidget);
      expect(find.byKey(const Key('quiz.readAgain')), findsOneWidget);
      await tester.tap(find.byKey(const Key('quiz.readAgain')));
      await _settle(tester);
      expect(find.byKey(const Key('lesson.screen')), findsOneWidget);
      expect(find.text('Back to questions'), findsOneWidget);
      await tester.tap(find.byKey(const Key('lesson.skip')));
      await _settle(tester);
      expect(find.text('Round finished'), findsOneWidget); // back on the result, nothing lost

      final state2 = WebState()..lessons['maths/3/alpha'] = LessonMark(seen: 2);
      await tester.pumpWidget(const SizedBox()); // a fresh shell
      await _pump(tester, state2, year: 3, lessonFor: _alphaLesson);
      await _settle(tester);
      await play([for (var i = 0; i < total; i++) true]);
      expect(find.byKey(const Key('quiz.summary')), findsOneWidget);
      expect(find.byKey(const Key('quiz.readAgain')), findsNothing);
    });

    testWidgets('lesson state survives a save and a read, and old saves have none', (tester) async {
      expect(WebState.parse('{"v":1,"year":3}').lessons, isEmpty);
      final s = WebState()..lessons['a/1/b'] = LessonMark(seen: 1, skipped: true, last: 2);
      final back = WebState.parse(s.encode()).lessons['a/1/b']!;
      expect((back.seen, back.skipped, back.last), (1, true, 2));
    });
  });

  testWidgets('no year: asks once, then plays the first topic and marks it practising', (tester) async {
    final state = WebState();
    await _pump(tester, state);
    expect(find.byKey(const Key('web.year.3')), findsOneWidget);
    await tester.tap(find.byKey(const Key('web.year.3')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('web.year.3')), findsNothing);
    expect(state.statusOf('maths/3/alpha'), TopicStatus.practising);
    expect(find.text('Alpha topic'), findsWidgets); // the Topic button names the topic
  });

  testWidgets('default topic skips a known one', (tester) async {
    final state = WebState()..setStatus('maths/3/alpha', TopicStatus.known);
    await _pump(tester, state, year: 3);
    expect(state.statusOf('maths/3/beta'), TopicStatus.practising);
  });

  testWidgets('all topics known: all done, with a way to the next year', (tester) async {
    final state = WebState()
      ..setStatus('maths/3/alpha', TopicStatus.known)
      ..setStatus('maths/3/beta', TopicStatus.known);
    await _pump(tester, state, year: 3);
    expect(find.text('All done in Year 3'), findsOneWidget);
    await tester.tap(find.byKey(const Key('web.nextYear')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('All done in Year 3'), findsNothing);
    expect(state.statusOf('maths/4/gamma'), TopicStatus.practising);
  });

  testWidgets('topic sheet lists the topics; Undo moves a skipped topic back to practising; a completed one has no tick', (tester) async {
    final state = WebState()
      ..setStatus('maths/3/beta', TopicStatus.skipped)
      ..setStatus('maths/3/alpha', TopicStatus.known);
    await _pump(tester, state, year: 3);
    await tester.tap(find.byKey(const Key('web.bar.topic')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('web.topic.alpha')), findsOneWidget);
    expect(find.byKey(const Key('web.topic.beta')), findsOneWidget);
    expect(find.text('Skipped'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.byKey(const Key('web.known.alpha')), findsNothing);
    await tester.tap(find.byKey(const Key('web.known.beta')));
    await tester.pumpAndSettle();
    expect(state.statusOf('maths/3/beta'), TopicStatus.practising);
  });

  testWidgets('I know this is a plain tick: skipped at once, no questions, never known', (tester) async {
    final state = WebState();
    await _pump(tester, state, year: 3);
    await _tapBar(tester, 'web.bar.known');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('web.prove.intro')), findsNothing);
    expect(state.statusOf('maths/3/alpha'), TopicStatus.skipped);
  });

  testWidgets('a game with no questions for the topic proposes other games, not the Quick quiz', (tester) async {
    // The test topics hold only multiple-choice items, so a free game that does not play them cannot run.
    final blocked = appGames.entries.firstWhere((e) =>
        e.game.access != GameAccess.coins &&
        e.game.id != quickQuizGame.id &&
        !e.game.itemTypes.contains(ItemType.mcq));
    final state = WebState();
    await _pump(tester, state,
        year: 3, launch: WebLinkLaunch(gameId: blocked.game.id, subject: 'maths', year: 3, topic: 'alpha'));
    expect(find.text('This game has no questions yet'), findsOneWidget); // plays nothing in any year
    expect(find.byKey(const Key('web.note')), findsNothing);
    expect(find.byType(Card), findsWidgets); // the proposals are cards with art, like the home page
    expect(state.statusOf('maths/3/alpha'), TopicStatus.fresh); // nothing was played
  });

  testWidgets('the unsupported screen shows only the games when the game plays no topic of the year', (tester) async {
    // A game that plays only types the test topics lack cannot run alpha; it plays no topic here, so only the games show.
    final blocked = appGames.entries.firstWhere((e) =>
        e.game.access != GameAccess.coins &&
        e.game.id != quickQuizGame.id &&
        !e.game.itemTypes.contains(ItemType.mcq));
    final state = WebState();
    await _pump(tester, state,
        year: 3, launch: WebLinkLaunch(gameId: blocked.game.id, subject: 'maths', year: 3, topic: 'alpha'));
    expect(find.byKey(const Key('web.supported.title')), findsNothing);
    expect(find.byKey(const Key('web.supported.list')), findsNothing);
    // Nothing in any year: no year buttons, a plain message and the games below.
    expect(find.textContaining('has no topics for'), findsNothing);
    expect(find.text('This game has no questions yet'), findsOneWidget);
    expect(find.text('Try one of the games below.'), findsOneWidget);
    expect(find.byKey(const Key('web.years.title')), findsNothing);
    expect(find.byKey(const Key('web.years.4')), findsNothing);
  });

  testWidgets('the unsupported screen lists the playable topics of this year only, in order, and a tap opens the game on it',
      (tester) async {
    final blocked = appGames.entries.firstWhere((e) =>
        e.game.access != GameAccess.coins &&
        e.game.id != quickQuizGame.id &&
        !e.game.itemTypes.contains(ItemType.mcq));
    final type = blocked.game.itemTypes.first.name;
    // The game plays items of its own type: English (listed first on purpose) and a Maths topic of Year 3, and a Year 4 one.
    final extra = [
      for (var i = 0; i < 40; i++) _item('z$i', 'english', 3, 'zeta', type),
      for (var i = 0; i < 40; i++) _item('d$i', 'maths', 3, 'delta', type),
      for (var i = 0; i < 40; i++) _item('y$i', 'maths', 4, 'gamma', type),
    ];
    final state = WebState();
    await _pump(tester, state,
        year: 3,
        launch: WebLinkLaunch(gameId: blocked.game.id, subject: 'maths', year: 3, topic: 'alpha'),
        extra: extra);
    expect(find.textContaining('has no questions for Alpha topic yet'), findsOneWidget);
    expect(find.byKey(const Key('web.supported.title')), findsOneWidget);
    expect(find.text('This game plays these topics'), findsOneWidget);
    final delta = find.byKey(const Key('web.supported.maths.delta'));
    final zeta = find.byKey(const Key('web.supported.english.zeta'));
    expect(delta, findsOneWidget);
    expect(zeta, findsOneWidget);
    expect(find.byKey(const Key('web.supported.maths.alpha')), findsNothing); // the unsupported topic itself
    expect(find.byKey(const Key('web.supported.maths.beta')), findsNothing); // no items of the game's type
    expect(find.byKey(const Key('web.supported.maths.gamma')), findsNothing); // another year
    final dp = tester.getTopLeft(delta), zp = tester.getTopLeft(zeta);
    expect(dp.dy < zp.dy || (dp.dy == zp.dy && dp.dx < zp.dx), isTrue); // Maths then English
    expect(find.text('Maths'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    // Topics come first, the games row (with its label) after them.
    expect(tester.getTopLeft(find.byKey(const Key('web.supported.title'))).dy,
        lessThan(tester.getTopLeft(find.byKey(const Key('web.alt.title'))).dy));
    expect(find.text('Try one of these games instead'), findsOneWidget);
    expect(tester.getSize(delta).height, greaterThanOrEqualTo(44));
    // The rows are ListTiles (focusable, Enter and Space activate them, visible focus); a tap opens this game on the topic.
    await tester.ensureVisible(delta);
    await tester.tap(delta);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    tester.takeException(); // the game opens on the bare test items (no real fields), so its own build may complain
    expect(find.byKey(const Key('web.supported.title')), findsNothing);
    expect(state.statusOf('maths/3/delta'), TopicStatus.practising);
    expect(state.byGame[blocked.game.id], isNotNull);
  });

  testWidgets('B-13: a game lists and starts on only the topics it can play; the catalog knows its years', (tester) async {
    final blocked = appGames.entries.firstWhere((e) =>
        e.game.access != GameAccess.coins &&
        e.game.id != quickQuizGame.id &&
        !e.game.itemTypes.contains(ItemType.mcq));
    final type = blocked.game.itemTypes.first.name;
    final extra = [
      for (var i = 0; i < 40; i++) _item('d$i', 'maths', 3, 'delta', type),
      for (var i = 0; i < 40; i++) _item('z$i', 'english', 3, 'zeta', type),
    ];
    final state = WebState();
    // No topic in the address: the game starts on the first topic it can play, not on alpha (which it cannot).
    await _pump(tester, state, year: 3, launch: WebLinkLaunch(gameId: blocked.game.id), extra: extra);
    tester.takeException();
    expect(state.statusOf('maths/3/alpha'), TopicStatus.fresh);
    expect(state.statusOf('maths/3/delta'), TopicStatus.practising);
    await tester.tap(find.byKey(const Key('web.bar.topic')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('web.topic.delta')), findsOneWidget);
    expect(find.byKey(const Key('web.topic.zeta')), findsOneWidget);
    expect(find.byKey(const Key('web.topic.alpha')), findsNothing);
    expect(find.byKey(const Key('web.topic.beta')), findsNothing);
  });

  testWidgets('the Game button shows "Game: <name>" for the game on screen', (tester) async {
    final state = WebState();
    await _pump(tester, state, year: 3);
    expect(find.byKey(const Key('web.bar.gameLabel')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('web.bar.gameName'))).data, ': Learn');
  });

  testWidgets('the Game menu shows each game with its icon', (tester) async {
    final state = WebState();
    await _pump(tester, state, year: 3);
    await tester.tap(find.byKey(const Key('web.bar.game')));
    await tester.pumpAndSettle();
    final icons = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('web.bar.game.icon.'));
    expect(icons, findsWidgets);
    expect(find.descendant(of: icons.first, matching: find.byType(DsGameArt)), findsOneWidget);
  });

  testWidgets('a game with no topic this year but one in another year: message, year buttons, a tap switches the year and opens its first topic',
      (tester) async {
    final blocked = appGames.entries.firstWhere((e) =>
        e.game.access != GameAccess.coins &&
        e.game.id != quickQuizGame.id &&
        !e.game.itemTypes.contains(ItemType.mcq));
    final type = blocked.game.itemTypes.first.name;
    // Only Year 4 has items of the game's type: it plays nothing in Year 3 (the Word grid / Year 7 case).
    final extra = [for (var i = 0; i < 40; i++) _item('y$i', 'maths', 4, 'gamma', type)];
    final state = WebState();
    await _pump(tester, state,
        year: 3,
        launch: WebLinkLaunch(gameId: blocked.game.id, subject: 'maths', year: 3, topic: 'alpha'),
        extra: extra);
    expect(find.text('${blocked.game.title} has no topics for Year 3'), findsOneWidget);
    expect(find.byKey(const Key('web.years.title')), findsOneWidget);
    expect(find.text('It plays these years'), findsOneWidget);
    expect(find.byKey(const Key('web.supported.title')), findsNothing);
    final y4 = find.byKey(const Key('web.years.4'));
    expect(y4, findsOneWidget);
    expect(find.byKey(const Key('web.years.3')), findsNothing); // this year is not offered
    expect(find.bySemanticsLabel(RegExp('Play .* in Year 4, starting with Gamma topic')), findsOneWidget);
    expect(tester.getSize(y4).height, greaterThanOrEqualTo(44));
    expect(find.byKey(const Key('web.shortcut.1')), findsWidgets); // the key is shown on the button
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1); // the first button: the only year
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    tester.takeException();
    expect(find.byKey(const Key('web.years.title')), findsNothing);
    expect(state.statusOf('maths/4/gamma'), TopicStatus.practising);
    expect(state.byGame[blocked.game.id], isNotNull);
  });

  testWidgets('fits 1280x720 without scrolling: five topics and many games', (tester) async {
    final blocked = appGames.entries.firstWhere((e) =>
        e.game.access != GameAccess.coins &&
        e.game.id != quickQuizGame.id &&
        !e.game.itemTypes.contains(ItemType.mcq));
    final type = blocked.game.itemTypes.first.name;
    final extra = [
      for (final t in ['t1', 't2', 't3', 't4', 't5'])
        for (var i = 0; i < 40; i++) _item('$t$i', 'maths', 3, t, type),
    ];
    final state = WebState();
    await _pump(tester, state,
        year: 3,
        launch: WebLinkLaunch(gameId: blocked.game.id, subject: 'maths', year: 3, topic: 'alpha'),
        extra: extra,
        size: const Size(1280, 720));
    expect(find.byKey(const Key('web.supported.list')), findsOneWidget);
    final cards = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('web.alt.') && (w.key as ValueKey<String>).value != 'web.alt.title');
    expect(cards.evaluate().length, greaterThanOrEqualTo(5));
    final vertical = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
    expect(vertical, findsOneWidget);
    expect(tester.state<ScrollableState>(vertical).position.maxScrollExtent, 0);
  });

  // Owner, 2026-12-24: only approved games show to players, also before the catalog is read (here it never is).
  testWidgets('without the catalog the Game menu offers players no other game', (tester) async {
    await _pump(tester, WebState(), year: 3, size: const Size(1280, 720), show: ''); // a player: no flag
    await tester.tap(find.byKey(const Key('web.bar.game')));
    await _settle(tester);
    for (final e in appGames.entries) {
      if (e.game.id != quickQuizGame.id) expect(find.byKey(Key('web.bar.game.icon.${e.game.id}')), findsNothing, reason: e.game.id);
    }
  });

  // The phone menu slides away just after the tap on Game, so its button is gone when the player picks (owner, 23 Dec 2026).
  for (final size in const [Size(390, 844), Size(844, 390), Size(1280, 720)]) {
    testWidgets('picking another game in the Game menu opens it at ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      final state = WebState();
      await _pump(tester, state, year: 3, size: size);
      final menu = find.byKey(const Key('web.menu.button'));
      final phone = size.width < 1100;
      expect(menu, phone ? findsOneWidget : findsNothing);
      if (phone) {
        await tester.tap(menu);
        await _settle(tester);
      }
      await tester.tap(find.byKey(const Key('web.bar.game')));
      await _settle(tester);
      await _settle(tester);
      expect(find.byKey(const Key('web.menu.drawer')), findsNothing); // the phone menu has closed under the list
      final other = appGames.entries.firstWhere((e) =>
          e.game.id != quickQuizGame.id && find.byKey(Key('web.bar.game.icon.${e.game.id}')).evaluate().isNotEmpty);
      final row = find.byKey(Key('web.bar.game.icon.${other.game.id}'));
      await tester.ensureVisible(row);
      await tester.pump();
      await tester.tap(row);
      await _settle(tester);
      tester.takeException();
      expect(tester.widget<RulesGate>(find.byType(RulesGate)).gameId, other.game.id);
    });
  }
}
