// ignore_for_file: depend_on_referenced_packages
// Content packs of the web build, read only when they are needed. The index (a few dozen KB) says which years exist.
// A year starts from its small table of counts ([YearOffers]): the shell picks the activity from it and only the pack of
// that activity is read before the round starts; the other packs of the year follow a few at a time in the background.
// Without a table (an older build, a failed read) the whole year is read first, as before. Other years are read when
// picked, or when a game proposes the years that can play it.

import 'package:game_core/engine/engine.dart';

import 'year_offers.dart';

class LazyYearPacks {
  LazyYearPacks(this._repo, {this.readOffers});

  final ContentRepository? _repo;

  /// Reads the raw `offers_<year>.json`; throws when there is none.
  final Future<String> Function(int year)? readOffers;

  /// How many packs the background read asks for at a time: each is parsed on the page's only thread, so a year in one
  /// go would stop the game on screen for a moment.
  static const int gentleBatch = 6;

  final Map<int, Future<void>> _loading = {};
  final Set<int> _loaded = {};
  final Map<int, YearOffers> _offers = {};
  final Set<String> _topics = {};
  List<int> _years = const [];
  List<LoadedPack> _packs = const [];
  List<PoolItem> _open = const [];

  /// The packs read so far, in the order of the full catalog (by id).
  List<LoadedPack> get packs => _packs;

  /// Every item of [packs], all open (the web has no unlock).
  List<PoolItem> get open => _open;

  /// Every year the index lists (live built-in packs), lowest first. Reads only the index.
  List<int> get years => _years;

  bool isLoaded(int year) => _loaded.contains(year);
  bool get allLoaded => _years.every(_loaded.contains);

  /// The counts of [year], once read by [loadOffers].
  YearOffers? offersOf(int year) => _offers[year];

  /// The questions of this topic are here.
  bool hasTopic(int year, String key) => _loaded.contains(year) || _topics.contains(key);

  /// Reads the index and returns the years.
  Future<List<int>> loadYears() async {
    final repo = _repo;
    if (repo == null) return _years;
    try {
      final entries = [for (final c in await repo.catalog()) if (c.entry.isLive) c.entry];
      _years = ({for (final e in entries) e.year}.toList()..sort());
    } on Object {
      _years = const [];
    }
    return _years;
  }

  /// Makes [year] ready to be shown: its table of counts, or (when there is none) all its packs.
  Future<void> prepareYear(int year) async {
    if (_loaded.contains(year) || _offers.containsKey(year)) return;
    final read = readOffers;
    if (read != null) {
      try {
        final o = YearOffers.parse(await read(year), year);
        if (o != null) {
          _offers[year] = o;
          return;
        }
      } on Object {
        // no table: the whole year below
      }
    }
    await ensureYear(year);
  }

  /// Reads the pack of one topic of [year] (the table says which).
  Future<void> ensureTopic(int year, String key) async {
    if (hasTopic(year, key)) return;
    final ids = _offers[year]?.packs[key]?.toSet();
    final repo = _repo;
    if (ids == null || repo == null) return ensureYear(year);
    final got = await repo.loadAllForPlay(where: (e) => ids.contains(e.id));
    if (got.length < ids.length) return; // a dropped connection: asked for again next time
    _merge(got);
    _topics.add(key);
  }

  /// Reads the packs of [year] once; later and concurrent calls share that read. A failed read is tried again next time.
  /// [gentle]: a few at a time, for the background.
  Future<void> ensureYear(int year, {bool gentle = false}) {
    if (_loaded.contains(year)) return Future.value();
    return _loading[year] ??= _read(year, gentle: gentle).whenComplete(() {
      _loading.remove(year); // no value returned: a returned future would be waited for
    });
  }

  /// Reads every year not read yet.
  Future<void> ensureAll() async {
    for (final y in _years) {
      await ensureYear(y);
    }
  }

  Future<void> _read(int year, {required bool gentle}) async {
    final repo = _repo;
    if (repo == null) return;
    if (!gentle) {
      _merge(await repo.loadAllForPlay(where: (e) => e.year == year));
    } else {
      final ids = [for (final c in await repo.catalog()) if (c.entry.year == year) c.id];
      final got = <({ContentPack pack, bool previewOnly})>[];
      for (var i = 0; i < ids.length; i += gentleBatch) {
        final batch = ids.skip(i).take(gentleBatch).toSet();
        got.addAll(await repo.loadAllForPlay(where: (e) => batch.contains(e.id)));
      }
      // A file that did not arrive leaves the year unfinished (it still plays by topic), so it is asked for again.
      final want = {for (final l in _offers[year]?.packs.values ?? const <List<String>>[]) ...l};
      final have = {for (final l in got) l.pack.id};
      if (!have.containsAll(want)) throw StateError('some packs of year $year did not arrive');
      _merge(got);
    }
    _loaded.add(year);
  }

  void _merge(List<({ContentPack pack, bool previewOnly})> got) {
    final byId = {for (final p in _packs) p.pack.id: p};
    for (final l in got) {
      byId.putIfAbsent(l.pack.id, () => LoadedPack(l.pack, previewOnly: l.previewOnly));
    }
    final merged = byId.values.toList()..sort((a, b) => a.pack.id.compareTo(b.pack.id));
    _packs = merged;
    _open = OpenItems.compute(merged, const ChildProgress(), fullUnlock: true);
  }
}
