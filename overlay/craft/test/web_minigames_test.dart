// Build-time helper (see lib/web_product/list_minigames.dart): writes minigames.json to $MINIGAMES_OUT, with the topics
// each game can play (B-13), and one offers_<year>.json per year to $OFFERS_OUT (lib/web_product/year_offers.dart), all, counted over the same packs the web build plays (all of them open, empty progress).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:game_core/engine/engine.dart';

import '../lib/ui/game_registry.dart';
import '../lib/web_product/list_minigames.dart';
import '../lib/web_product/year_offers.dart';

void main() {
  test('write the minigame list', () {
    final out = Platform.environment['MINIGAMES_OUT'];
    if (out == null || out.isEmpty) return;
    final dir = Directory('assets/content');
    final index = jsonDecode(File('${dir.path}/index.json').readAsStringSync()) as Map<String, dynamic>;
    final packs = <LoadedPack>[];
    final lessons = <int, Map<String, int>>{};
    for (final p in (index['packs'] as List).cast<Map<String, dynamic>>()) {
      if (p['product_id'] != null || (p['status'] ?? 'live') != 'live') continue;
      final f = File('${dir.path}/${(p['file'] as Map)['path']}');
      if (!f.existsSync()) continue;
      packs.add(LoadedPack(ContentPack(jsonDecode(f.readAsStringSync()) as Map<String, dynamic>)));
      final ref = p['lesson'] as Map?;
      final lf = ref == null ? null : File('${dir.path}/${ref['path']}');
      if (lf == null || !lf.existsSync()) continue;
      final json = jsonDecode(lf.readAsStringSync()) as Map<String, dynamic>;
      if (!validateLesson(json).ok) continue; // the app does not show it either
      final lesson = Lesson.fromJson(json);
      if (!lesson.hidden) (lessons[p['year'] as int] ??= {})['${p['subject']}/${p['year']}/${p['topic']}'] = lesson.version;
    }
    final open = OpenItems.compute(packs, const ChildProgress(), fullUnlock: true);
    File(out).writeAsStringSync(minigamesJson(open));
    final offersOut = Platform.environment['OFFERS_OUT'];
    if (offersOut == null || offersOut.isEmpty) return;
    for (final y in {for (final p in open) p.year}) {
      final o = YearOffers.count(y, open, [for (final e in appGames.entries) e.game], quizId: 'quick_quiz', lessons: lessons[y] ?? const {});
      File('$offersOut/offers_$y.json').writeAsStringSync(o.encode());
    }
  });
}
