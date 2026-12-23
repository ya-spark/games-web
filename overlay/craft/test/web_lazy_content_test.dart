// Fast start: the shell opens a game with the questions of one activity only; the rest of the year arrives later
// (lib/web_product/year_offers.dart, lazy_packs.dart). build_game.sh copies this file into the app's test folder.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:APP_PKG/ui/game_registry.dart';
import 'package:APP_PKG/web_product/craft_shell.dart';
import 'package:APP_PKG/web_product/lazy_packs.dart';
import 'package:APP_PKG/web_product/web_catalog.dart';
import 'package:APP_PKG/web_product/web_platform.dart';
import 'package:APP_PKG/web_product/web_state_model.dart';
import 'package:APP_PKG/web_product/year_offers.dart';
import 'package:APP_PKG/core/services.dart';
import 'package:game_core/engine/engine.dart';
import 'helpers/fake_services.dart';

PoolItem _item(String topic, int i) => PoolItem(
      item: ContentItem({
        'id': '$topic$i', 'type': 'mcq', 'seq': 1, 'difficulty': 1 + i % 3, 'explanation': 'e',
        'prompt': 'Question $topic$i', 'options': ['a', 'b'], 'correct': 0,
      }),
      packId: 'pk_$topic',
      subject: 'maths',
      year: 3,
      topic: topic,
    );

final _all = [for (final t in ['alpha', 'beta', 'gamma']) for (var i = 0; i < 66; i++) _item(t, i)];
final _games = [for (final e in appGames.entries) e.game];

class _Host extends StatefulWidget {
  const _Host({super.key, required this.services, required this.launch, required this.state});
  final Services services;
  final WebLinkLaunch launch;
  final WebState state;
  @override
  State<_Host> createState() => _HostState();
}

/// Plays the part of main_web.dart, with reads the test finishes by hand.
class _HostState extends State<_Host> {
  final offers = YearOffers.count(3, _all, _games, quizId: 'quick_quiz');
  final have = <String>{};
  final asked = <String>[];
  final gates = <String, Completer<void>>{};
  bool full = false;

  Future<void> arrive(String key) async {
    if (key == 'year') {
      full = true;
    } else {
      have.add(key);
    }
    setState(() {});
    gates.remove(key)!.complete();
  }

  void finishYear() => setState(() => full = true);

  Future<void> _ask(String key) {
    asked.add(key);
    return (gates[key] ??= Completer<void>()).future;
  }

  @override
  Widget build(BuildContext context) => ServicesScope(
        services: widget.services,
        child: MaterialApp(
          home: CraftShell(
            services: widget.services,
            packs: const [],
            open: full ? _all : [for (final p in _all) if (have.contains('maths/3/${p.topic}')) p],
            topics: Topics.parse('maths:\n  3:\n    alpha: Alpha topic\n    beta: Beta topic\n    gamma: Gamma topic\n'),
            years: const [3],
            year: 3,
            onYear: (_) {},
            launch: widget.launch,
            state: widget.state,
            lessonFor: (_) async => null,
            offers: offers,
            yearLoaded: full,
            topicLoaded: have.contains,
            loadTopic: _ask,
            loadYear: () => _ask('year'),
          ),
        ),
      );
}

Future<_HostState> _pump(WidgetTester tester, WebLinkLaunch launch, {WebState? state}) async {
  memoryStorage.clear();
  memoryStorage[showStorageKey] = 'all';
  tester.view.physicalSize = const Size(1600, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final s = await buildFakeServices(contentEnabled: true);
  await tester.pumpWidget(_Host(key: UniqueKey(), services: s, launch: launch, state: state ?? WebState()));
  await _settle(tester);
  return tester.state(find.byType(_Host));
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Uint8List _bytes(Object j) => Uint8List.fromList(utf8.encode(jsonEncode(j)));

/// A built-in source of [n] packs in year 3 that notes every file it is asked for.
({ContentRepository repo, List<String> reads, Set<String> broken}) _repo(int n) {
  final files = <String, Uint8List>{};
  final entries = <Map<String, Object?>>[];
  for (var i = 0; i < n; i++) {
    final id = 'maths_3_t$i';
    final b = _bytes({
      'id': id, 'version': 1, 'subject': 'maths', 'year': 3, 'topic': 't$i', 'title': 'T$i',
      'items': [for (var k = 0; k < 4; k++) {'id': '$id.$k', 'type': 'mcq', 'seq': k, 'difficulty': 1, 'explanation': 'e', 'prompt': 'p', 'options': ['a', 'b'], 'correct': 0}],
    });
    files['packs/$id.json'] = b;
    entries.add({'id': id, 'version': 1, 'subject': 'maths', 'year': 3, 'topic': 't$i', 'title': 'T$i', 'product_id': null,
      'status': 'live', 'items': 4, 'file': {'path': 'packs/$id.json', 'sha256': sha256Hex(b), 'size': b.length}, 'assets': []});
  }
  files['index.json'] = _bytes({'format': indexFormat, 'app': 'x', 'version': 1, 'packs': entries});
  final reads = <String>[];
  final broken = <String>{};
  final repo = ContentRepository(
    builtIn: BuiltInContentSource((p) async {
      final f = p.replaceFirst('assets/content/', '');
      reads.add(f);
      return broken.contains(f) ? null : files[f];
    }, appId: 'x'),
    isOwned: (_) => false,
  );
  return (repo: repo, reads: reads, broken: broken);
}

String _table(int n) => jsonEncode({
      'v': 1, 'year': 3, 'lessons': {}, 'games': {},
      'packs': {for (var i = 0; i < n; i++) 'maths/3/t$i': ['maths_3_t$i']},
    });

void main() {
  group('table', () {
    test('survives a round trip; a wrong year or a broken file is no table', () {
      final o = YearOffers.count(3, _all, _games, quizId: 'quick_quiz', lessons: {'maths/3/alpha': 4});
      final b = YearOffers.parse(o.encode(), 3)!;
      expect(b.encode(), o.encode());
      expect(b.packs['maths/3/beta'], ['pk_beta']);
      expect(b.lessons['maths/3/alpha'], 4);
      expect(b.games['quick_quiz']!['maths/3/alpha']!.easy, 22);
      expect(YearOffers.parse(o.encode(), 4), isNull);
      expect(YearOffers.parse('<html>', 3), isNull);
    });
  });

  group('packs', () {
    test('a year with a table reads one pack for a topic, then the rest once each', () async {
      final r = _repo(20);
      final lazy = LazyYearPacks(r.repo, readOffers: (_) async => _table(20));
      expect(await lazy.loadYears(), [3]);
      await lazy.prepareYear(3);
      expect(r.reads, ['index.json']);
      await lazy.ensureTopic(3, 'maths/3/t7');
      expect(r.reads, ['index.json', 'packs/maths_3_t7.json']);
      expect(lazy.open.length, 4);
      expect(lazy.hasTopic(3, 'maths/3/t7'), isTrue);
      expect(lazy.isLoaded(3), isFalse);
      await lazy.ensureYear(3, gentle: true);
      expect(lazy.isLoaded(3), isTrue);
      expect(lazy.packs.length, 20);
      expect(lazy.open.length, 80);
      expect(r.reads.length, 21, reason: 'no file is read twice');
    });

    test('no table: the whole year is read first, as before', () async {
      final r = _repo(5);
      final lazy = LazyYearPacks(r.repo, readOffers: (_) async => throw StateError('404'));
      await lazy.loadYears();
      await lazy.prepareYear(3);
      expect(lazy.isLoaded(3), isTrue);
      expect(lazy.offersOf(3), isNull);
    });

    test('a file that does not arrive leaves the year unfinished and is asked for again', () async {
      final r = _repo(8);
      final lazy = LazyYearPacks(r.repo, readOffers: (_) async => _table(8));
      await lazy.loadYears();
      await lazy.prepareYear(3);
      r.broken.add('packs/maths_3_t2.json');
      await lazy.ensureTopic(3, 'maths/3/t2');
      expect(lazy.hasTopic(3, 'maths/3/t2'), isFalse);
      await expectLater(lazy.ensureYear(3, gentle: true), throwsStateError);
      expect(lazy.isLoaded(3), isFalse);
      r.broken.clear();
      await lazy.ensureYear(3, gentle: true);
      expect(lazy.packs.length, 8);
    });
  });

  group('shell', () {
    testWidgets('a linked activity starts with only its own questions', (tester) async {
      final h = await _pump(tester, const WebLinkLaunch(gameId: 'quick_quiz', subject: 'maths', year: 3, topic: 'beta'));
      expect(h.asked, ['maths/3/beta']);
      expect(find.byKey(const Key('quiz.screen')), findsNothing);
      h.arrive('maths/3/beta');
      await _settle(tester);
      expect(find.byKey(const Key('quiz.screen')), findsOneWidget);
      expect(h.asked, ['maths/3/beta'], reason: 'nothing else was needed');
      // the rest of the year arriving does not disturb the round
      final before = tester.element(find.byKey(const Key('quiz.screen')));
      h.finishYear();
      await _settle(tester);
      expect(tester.element(find.byKey(const Key('quiz.screen'))), same(before));
    });

    testWidgets('no activity in the address: the first one not done, from the table', (tester) async {
      final state = WebState()..setStatus('maths/3/alpha', TopicStatus.known);
      final h = await _pump(tester, const WebLinkLaunch(gameId: 'quick_quiz'), state: state);
      expect(h.asked, ['maths/3/beta']);
      h.arrive('maths/3/beta');
      await _settle(tester);
      expect(state.lastTopic, 'maths/3/beta');
    });

    testWidgets('Auto select picks from the table and reads only that activity', (tester) async {
      final h = await _pump(tester, const WebLinkLaunch(auto: true, gameId: 'quick_quiz'));
      expect(h.asked, ['maths/3/alpha']);
      h.arrive('maths/3/alpha');
      await _settle(tester);
      expect(find.byKey(const Key('web.auto.bar')), findsOneWidget);
    });

    testWidgets('a mixed round reads the whole year', (tester) async {
      final h = await _pump(tester, const WebLinkLaunch(gameId: 'quick_quiz', subject: 'maths', year: 3, topic: 'all'));
      expect(h.asked, ['year']);
      h.arrive('year');
      await _settle(tester);
      expect(find.byKey(const Key('quiz.screen')), findsOneWidget);
    });

    testWidgets('a read that brings nothing ends in the empty screen, not in a loop', (tester) async {
      final h = await _pump(tester, const WebLinkLaunch(gameId: 'quick_quiz', subject: 'maths', year: 3, topic: 'beta'));
      h.gates.remove('maths/3/beta')!.completeError(StateError('offline'));
      await _settle(tester);
      expect(h.asked, ['maths/3/beta', 'year']);
      h.gates.remove('year')!.completeError(StateError('offline'));
      await _settle(tester);
      expect(find.text('Nothing to play here yet'), findsOneWidget);
      expect(h.asked.length, 2);
    });

    testWidgets('the menu lists every activity of the year before its questions are here', (tester) async {
      final h = await _pump(tester, const WebLinkLaunch(gameId: 'quick_quiz', subject: 'maths', year: 3, topic: 'beta'));
      h.arrive('maths/3/beta');
      await _settle(tester);
      if (find.byKey(const Key('web.bar.topic')).evaluate().isEmpty) {
        await tester.tap(find.byKey(const Key('web.bar.more')));
        await _settle(tester);
      }
      await tester.tap(find.byKey(const Key('web.bar.topic')));
      await _settle(tester);
      expect(find.textContaining('Gamma topic'), findsWidgets);
      expect(h.full, isFalse);
    });
  });
}
