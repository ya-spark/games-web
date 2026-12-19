// ignore_for_file: depend_on_referenced_packages
// Content packs of the web build, read one year at a time. The index (a few dozen KB) says which years exist; the
// packs of a year are read when that year is first needed (the saved or linked year at start, a year the player picks
// later, or every year at once only when a game proposes the years that can play it). Before this the build read every
// pack of every year at start (hundreds of files, over 13 MB) before the first screen.

import 'package:game_core/engine/engine.dart';

class LazyYearPacks {
  LazyYearPacks(this._repo);

  final ContentRepository? _repo;
  final Map<int, Future<void>> _loading = {};
  final Set<int> _loaded = {};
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

  /// Reads the packs of [year] once; later and concurrent calls share that read. A failed read is tried again next time.
  Future<void> ensureYear(int year) {
    if (_loaded.contains(year)) return Future.value();
    return _loading[year] ??= _read(year).whenComplete(() {
      _loading.remove(year); // no value returned: a returned future would be waited for
    });
  }

  /// Reads every year not read yet.
  Future<void> ensureAll() async {
    for (final y in _years) {
      await ensureYear(y);
    }
  }

  Future<void> _read(int year) async {
    final repo = _repo;
    if (repo == null) return;
    final got = await repo.loadAllForPlay(where: (e) => e.year == year);
    final merged = [
      ..._packs,
      for (final l in got) LoadedPack(l.pack, previewOnly: l.previewOnly),
    ]..sort((a, b) => a.pack.id.compareTo(b.pack.id));
    _packs = merged;
    _open = OpenItems.compute(merged, const ChildProgress(), fullUnlock: true);
    _loaded.add(year);
  }
}
