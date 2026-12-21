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
      [for (final g in catalog.sorted(y, keepSlug: 'full-game', keepGameId: keep)) g.gameId];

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

// Owner, 2026-12-21: the game page lists only the games the homepage rule shows (site/visibility.js): qualified for
// players, or the states the saved `amc.show` picks; the game on screen stays; a game with no state is shown.
void visibilityTests() {
  final catalog = WebCatalog.fromJson({
    'games': [
      {'slug': 'g', 'gameId': 'q', 'title': 'Q', 'from': 'S', 'kind': 'craft', 'state': 'qualified'},
      {'slug': 'g', 'gameId': 't', 'title': 'T', 'from': 'S', 'kind': 'craft', 'state': 'testing'},
      {'slug': 'g', 'gameId': 'n', 'title': 'N', 'from': 'S', 'kind': 'craft', 'state': 'not_yet'},
      {'slug': 'g', 'gameId': 'none', 'title': 'None', 'from': 'S', 'kind': 'craft'},
      {'slug': 'm', 'gameId': 'mq', 'title': 'MQ', 'from': 'E', 'kind': 'mind', 'state': 'qualified'},
      {'slug': 'm', 'gameId': 'mt', 'title': 'MT', 'from': 'E', 'kind': 'mind', 'state': 'testing'},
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
    expect(playerShowDefault, 'qualified');
    expect(showStorageKey, 'amc.show');
  });

  test('parseShow reads a comma list like the homepage', () {
    expect(parseShow('qualified,testing'), ['qualified', 'testing']);
    expect(parseShow(' Testing , testing,bogus'), ['testing']);
    expect(parseShow('all'), showStates);
    expect(parseShow('reset'), isEmpty);
    expect(parseShow(null), isEmpty);
  });

  test('players see only qualified games (and games with no state)', () {
    expect(ids(), ['q', 'none', 'mq']);
    expect(ids(saved: 'nonsense'), ['q', 'none', 'mq']);
  });

  test('amc.show=testing shows the testing games', () {
    expect(ids(saved: 'testing'), ['t', 'none', 'mt']);
    expect(ids(saved: 'qualified,testing'), ['q', 't', 'none', 'mq', 'mt']);
  });

  test('amc.show=notyet shows not_yet and unknown states', () {
    expect(ids(saved: 'notyet'), ['n', 'none', 'mx']);
  });

  test('amc.show=all shows every game', () {
    expect(ids(saved: 'all'), ['q', 't', 'n', 'none', 'mq', 'mt', 'mx']);
  });

  test('the game on screen stays listed', () {
    expect(ids(keepSlug: 'g', keepId: 'n'), ['q', 'n', 'none', 'mq']);
    expect(ids(keepSlug: 'm', keepId: 'mt'), ['q', 'none', 'mq', 'mt']);
  });

  test('the next game skips hidden games', () {
    memoryStorage.remove(showStorageKey);
    expect(pickNextGame(catalog, null, 'q')?.gameId, 'none');
    expect(pickNextGame(catalog, null, 'mq')?.gameId, 'q');
    expect(pickNextGame(catalog, null, 't')?.gameId, 'q');
  });

  // The other-games strip and the move to another game for the next topic (craft_shell `_otherGames`).
  test('hiddenByCatalog follows the rule; no catalog, no entry or no state keeps the game', () {
    memoryStorage.remove(showStorageKey);
    expect(hiddenByCatalog(catalog, 'q'), isFalse);
    expect(hiddenByCatalog(catalog, 't'), isTrue);
    expect(hiddenByCatalog(catalog, 'n'), isTrue);
    expect(hiddenByCatalog(catalog, 'none'), isFalse);
    expect(hiddenByCatalog(catalog, 'missing'), isFalse);
    expect(hiddenByCatalog(null, 't'), isFalse);
    expect(hiddenByCatalog(catalog, 't', show: {'testing'}), isFalse);
    expect(hiddenByCatalog(catalog, 'q', show: {'testing'}), isTrue);
    memoryStorage[showStorageKey] = 'all';
    expect(hiddenByCatalog(catalog, 'n'), isFalse);
  });

  test('hiddenByCatalog matches by kind and through renamed ids', () {
    final c = WebCatalog.fromJson({
      'games': [
        {'slug': 'g', 'gameId': 'bridge_builder', 'title': 'B', 'from': 'S', 'kind': 'craft', 'state': 'testing'},
        {'slug': 'm', 'gameId': 'mt', 'title': 'MT', 'from': 'E', 'kind': 'mind', 'state': 'testing'},
      ],
    });
    expect(hiddenByCatalog(c, 'equation_builder', show: {'qualified'}), isTrue);
    expect(hiddenByCatalog(c, 'bridge_builder', show: {'qualified'}), isTrue);
    expect(hiddenByCatalog(c, 'mt', show: {'qualified'}, kind: 'craft'), isFalse);
    expect(hiddenByCatalog(c, 'mt', show: {'qualified'}, kind: 'mind'), isTrue);
  });
}
