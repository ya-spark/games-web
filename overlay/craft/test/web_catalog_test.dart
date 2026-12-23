// B-13: the catalog hides a Craft game that has nothing to play in the chosen year; and the homepage visibility rule.
import 'package:flutter_test/flutter_test.dart';

import 'package:APP_PKG/web_product/web_catalog.dart';
import 'package:APP_PKG/web_product/web_flow.dart';
import 'package:APP_PKG/web_product/web_platform.dart';

void main() {
  final catalog = WebCatalog.fromJson({
    'games': [
      {
        'slug': 'full-game', 'gameId': 'full', 'title': 'Full', 'from': 'S', 'kind': 'craft',
        'playable': {'3': ['maths/3/a'], '7': ['maths/7/b']},
      },
      {
        'slug': 'full-game', 'gameId': 'y7only', 'title': 'Y7', 'from': 'S', 'kind': 'craft',
        'playable': {'7': ['maths/7/b']},
      },
      {'slug': 'full-game', 'gameId': 'unknown', 'title': 'Unknown', 'from': 'S', 'kind': 'craft'},
      {'slug': 'sudoku', 'gameId': 'puzzle', 'title': 'Puzzle', 'from': 'E', 'kind': 'mind'},
    ],
  });
  List<String> ids(int? y, {String? keep}) =>
      [for (final g in catalog.sorted(y, show: showStates.toSet(), keepSlug: 'full-game', keepGameId: keep)) g.gameId];

  test('a year with no playable topic hides the card; no year, or no data, shows it', () {
    expect(ids(3), ['full', 'unknown', 'puzzle']);
    expect(ids(7), ['full', 'y7only', 'unknown', 'puzzle']);
    expect(ids(null), ['full', 'y7only', 'unknown', 'puzzle']);
  });

  test('the game on screen stays in the menu', () {
    expect(ids(3, keep: 'y7only'), ['full', 'y7only', 'unknown', 'puzzle']);
  });

  group('homepage visibility rule', visibilityTests);
}

// Owner, 2026-12-21: the game page lists only the games the homepage rule shows (site/visibility.js): prod for
// players, or the states the saved `amc.show` picks; the game on screen stays; a game with no state counts as backlog.
void visibilityTests() {
  final catalog = WebCatalog.fromJson({
    'games': [
      {'slug': 'g', 'gameId': 'q', 'title': 'Q', 'from': 'S', 'kind': 'craft', 'state': 'prod'},
      {'slug': 'g', 'gameId': 't', 'title': 'T', 'from': 'S', 'kind': 'craft', 'state': 'dev'},
      {'slug': 'g', 'gameId': 'n', 'title': 'N', 'from': 'S', 'kind': 'craft', 'state': 'backlog'},
      {'slug': 'g', 'gameId': 'none', 'title': 'None', 'from': 'S', 'kind': 'craft'},
      {'slug': 'm', 'gameId': 'mq', 'title': 'MQ', 'from': 'E', 'kind': 'mind', 'state': 'prod'},
      {'slug': 'm', 'gameId': 'mt', 'title': 'MT', 'from': 'E', 'kind': 'mind', 'state': 'dev'},
      {'slug': 'm', 'gameId': 'mx', 'title': 'MX', 'from': 'E', 'kind': 'mind', 'state': 'odd'},
    ],
  });
  List<String> ids({String? saved, String? keepSlug, String? keepId}) {
    memoryStorage.remove(showStorageKey);
    if (saved != null) memoryStorage[showStorageKey] = saved;
    return [for (final g in catalog.sorted(null, keepSlug: keepSlug, keepGameId: keepId)) g.gameId];
  }

  tearDown(() => memoryStorage.remove(showStorageKey));

  test('the player default mirrors site/visibility.js', () {
    expect(playerShowDefault, 'prod');
    expect(showStorageKey, 'amc.show');
  });

  test('parseShow reads one state or all, like the homepage', () {
    expect(parseShow(' Dev '), ['dev']);
    expect(parseShow('prod,dev'), isEmpty);
    expect(parseShow('testing'), isEmpty);
    expect(parseShow('all'), showStates);
    expect(parseShow('reset'), isEmpty);
    expect(parseShow(null), isEmpty);
  });

  test('players see only prod games (a game with no state is hidden)', () {
    expect(ids(), ['q', 'mq']);
    expect(ids(saved: 'prod'), ['q', 'mq']);
    expect(ids(saved: 'nonsense'), ['q', 'mq']);
  });

  test('amc.show=dev shows only the dev games', () {
    expect(ids(saved: 'dev'), ['t', 'mt']);
  });

  test('amc.show=backlog shows backlog and unknown states', () {
    expect(ids(saved: 'backlog'), ['n', 'none', 'mx']);
  });

  test('amc.show=all shows every game', () {
    expect(ids(saved: 'all'), ['q', 't', 'n', 'none', 'mq', 'mt', 'mx']);
  });

  test('a choice saved under the old names still works; an old partial list is the player default', () {
    expect(ids(saved: 'testing'), ids(saved: 'dev'));
    expect(ids(saved: 'notyet'), ids(saved: 'backlog'));
    expect(ids(saved: 'qualified,testing,notyet'), ids(saved: 'all'));
    expect(ids(saved: 'qualified,testing'), ids());
  });

  test('the game on screen stays listed', () {
    expect(ids(keepSlug: 'g', keepId: 'n'), ['q', 'n', 'mq']);
    expect(ids(keepSlug: 'm', keepId: 'mt'), ['q', 'mq', 'mt']);
  });

  test('the next game skips hidden games', () {
    memoryStorage.remove(showStorageKey);
    expect(pickNextGame(catalog, null, 'q')?.gameId, 'mq');
    expect(pickNextGame(catalog, null, 'mq')?.gameId, 'q');
    expect(pickNextGame(catalog, null, 't')?.gameId, 'q');
  });

  // The other-games strip and the move to another game for the next topic (craft_shell `_otherGames`).
  test('hiddenByCatalog follows the rule; no catalog, no entry or no state counts as backlog', () {
    memoryStorage.remove(showStorageKey);
    expect(hiddenByCatalog(catalog, 'q'), isFalse);
    expect(hiddenByCatalog(catalog, 't'), isTrue);
    expect(hiddenByCatalog(catalog, 'n'), isTrue);
    expect(hiddenByCatalog(catalog, 'none'), isTrue);
    expect(hiddenByCatalog(catalog, 'missing'), isTrue);
    expect(hiddenByCatalog(null, 't'), isTrue);
    expect(hiddenByCatalog(catalog, 't', show: {'dev'}), isFalse);
    expect(hiddenByCatalog(catalog, 'q', show: {'dev'}), isTrue);
    memoryStorage[showStorageKey] = 'all';
    expect(hiddenByCatalog(catalog, 'n'), isFalse);
    expect(hiddenByCatalog(null, 't'), isFalse);
  });

  test("without catalog.json the build's own list offers only the game on screen", () {
    memoryStorage.remove(showStorageKey);
    const own = WebCatalog([
      CatalogGame(slug: 'g', gameId: 'a', title: 'A', from: 'S', kind: 'craft'),
      CatalogGame(slug: 'g', gameId: 'b', title: 'B', from: 'S', kind: 'craft'),
    ], []);
    expect([for (final g in own.sorted(3, keepSlug: 'g', keepGameId: 'b')) g.gameId], ['b']);
    expect(pickNextGame(own, 3, 'b'), isNull);
  });

  test('?show= on a game page is saved like on the homepage and leaves the address', () {
    void open(String query) => applyShowFlag(Uri.parse('https://x/door-runner/$query#/play/door_runner'));
    memoryStorage.remove(showStorageKey);
    droppedParams.clear();
    open('');
    open('?a=1');
    expect(memoryStorage.containsKey(showStorageKey), isFalse);
    expect(droppedParams, isEmpty);
    open('?show=Dev');
    expect(shownStates(), {'dev'});
    open('?show=prod,dev'); // not a choice: the saved one stays
    expect(shownStates(), {'dev'});
    open('?show=prod');
    expect(shownStates(), {'prod'});
    open('?show=all');
    expect(shownStates(), showStates.toSet());
    open('?show=reset');
    expect(shownStates(), {'prod'});
    expect(droppedParams, List.filled(5, 'show'));
  });

  test('hiddenByCatalog matches by kind and through renamed ids', () {
    final c = WebCatalog.fromJson({
      'games': [
        {'slug': 'g', 'gameId': 'bridge_builder', 'title': 'B', 'from': 'S', 'kind': 'craft', 'state': 'dev'},
        {'slug': 'm', 'gameId': 'mt', 'title': 'MT', 'from': 'E', 'kind': 'mind', 'state': 'dev'},
      ],
    });
    expect(hiddenByCatalog(c, 'equation_builder', show: {'prod'}), isTrue);
    expect(hiddenByCatalog(c, 'bridge_builder', show: {'prod'}), isTrue);
    expect(hiddenByCatalog(c, 'mt', show: {'dev'}, kind: 'craft'), isTrue); // no Craft game has this id
    expect(hiddenByCatalog(c, 'mt', show: {'dev'}, kind: 'mind'), isFalse);
    expect(hiddenByCatalog(c, 'mt', show: {'prod'}, kind: 'mind'), isTrue);
  });
}
