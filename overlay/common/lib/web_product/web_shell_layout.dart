// W7: the web layout around every game, built once (RulesGate wraps it; no game draws its own). Under the thin top bar:
//   wide (1100 px and up): [left panel 240] [game column, 1000 at most] [right column 240: how to play, or an ad]   gaps 16
//   narrower: the game column fills the width; a one-line strip of stars and coins above it when the window is tall
// The game column is the game and nothing else: it gets exactly the remaining height and never scrolls the page. The
// shared score chip row (game_core GameScoreChip, a separate "Score, Best" strip above the game) is gone (owner,
// 2026-12-19): the best score and stars sit in the left panel (wide) or in the top bar and menu (phone).
// The right column shows how to play during a round and one child-directed ad after it (owner, 24 Dec 2026; web_ads.dart).
// The web shows no app names and no year or topic names in the panel. On a phone the panel lives in the menu drawer
// (web_rules.dart); the versions of app, games and site are its last block, so they hide with it.
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:game_core/host/game_host.dart';
import 'package:game_core/kit/kit.dart' show GameScoreBoard;

import 'web_ads.dart';
import 'web_build_info.dart';
import 'web_platform.dart';
import 'web_progress_view.dart';

const double kWebPanelHideBelow = 1100;

/// Under this width (or a short landscape phone) the whole top bar collapses into one menu button (web_rules.dart).
const double kWebCompactBelow = 700;

/// True on a phone-sized window: narrow, or short and not wide enough for the left panel (a landscape phone).
bool webCompact(Size size) => size.width < kWebCompactBelow || (size.height < 480 && size.width < kWebPanelHideBelow);
const double kWebPanelWidth = 240;
const double kWebColumnMax = 1000;
const double kWebPanelGap = 16;

/// The container side of the games on the web: no speech, no ads, and the shared score board.
class WebGameHost extends GameHost {
  const WebGameHost(this.board);
  final GameScoreBoard board;
  @override
  GameReadAloud? readAloud(BuildContext context) => null;
  @override
  bool autoRead(BuildContext context) => false;
  @override
  bool reduceMotion(BuildContext context) => false;
  @override
  Widget banner(BuildContext context, GameBannerSlot slot) => const SizedBox.shrink();
  @override
  GameScoreBoard? scoreBoard(BuildContext context) => board;
}

/// Clears the round's numbers when a new round of a game starts (put it inside the keyed round of the game).
class ScoreRoundReset extends StatefulWidget {
  const ScoreRoundReset({super.key, required this.child});
  final Widget child;

  @override
  State<ScoreRoundReset> createState() => _ScoreRoundResetState();
}

class _ScoreRoundResetState extends State<ScoreRoundReset> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) GameHostScope.of(context).scoreBoard(context)?.newRound();
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// A finished round's score reaches the best only (the game shows its own running score).
void reportFinalScore(BuildContext context, int score) {
  final b = GameHostScope.of(context).scoreBoard(context);
  if (b != null && score > (b.best ?? 0)) b.report(best: score);
}


class WebPanelsLayout extends StatefulWidget {
  const WebPanelsLayout({
    super.key,
    this.gameId,
    this.yearTopicKeys = const [],
    this.showStrip = true,
    this.keepBest = true,
    this.bestOut,
    required this.child,
  });

  /// The game on screen, or null on a list page (then there is no best score).
  final String? gameId;

  /// Every topic key of the year on screen, for the "A year done" achievement (empty when unknown).
  final List<String> yearTopicKeys;

  /// The one-line strip of stars above the game on a narrow, tall window. The top bar's menu turns it off on a phone
  /// (the same numbers are in the menu's panel).
  final bool showStrip;

  /// False while a Revise or Timed test round plays: its score is never kept as the best.
  final bool keepBest;

  /// Told the best score of [gameId] whenever it changes (the phone top bar shows it).
  final ValueNotifier<int?>? bestOut;
  final Widget child;

  @override
  State<WebPanelsLayout> createState() => _WebPanelsLayoutState();
}

class _WebPanelsLayoutState extends State<WebPanelsLayout> {
  final GameScoreBoard _board = GameScoreBoard();

  /// Keeps the round when the window crosses a layout width (going full screen does): the game moves, it is not rebuilt.
  final GlobalKey _game = GlobalKey();

  @override
  void initState() {
    super.initState();
    _loadBest();
    _board.addListener(_keepBest);
  }

  @override
  void didUpdateWidget(WebPanelsLayout old) {
    super.didUpdateWidget(old);
    if (old.gameId != widget.gameId) {
      _board.clear();
      _loadBest();
    }
  }

  void _loadBest() {
    final id = widget.gameId;
    final b = id == null ? null : readBest(storageGet, id);
    if (b != null) _board.report(best: b);
    _publishBest();
  }

  /// The best of a game is the highest score seen: kept on this device (`amc.best.<id>`), shown in the panel and the bar.
  void _keepBest() {
    final id = widget.gameId;
    if (id == null || !widget.keepBest) return;
    final cand = math.max(_board.score ?? 0, _board.best ?? 0);
    if (cand <= 0) return;
    if ((readBest(storageGet, id) ?? 0) < cand) storageSet('$bestKeyPrefix$id', '$cand');
    if (cand != _board.best) _board.report(best: cand);
    _publishBest();
  }

  /// After the frame: the listener may sit in a widget that already built, and must not rebuild during a build.
  void _publishBest() {
    final out = widget.bestOut;
    if (out == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && out.value != _board.best) out.value = _board.best;
    });
  }

  @override
  void dispose() {
    _board.removeListener(_keepBest);
    _board.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = RepaintBoundary(key: _game, child: ClipRect(child: widget.child));
    return GameHostScope(
      host: WebGameHost(_board),
      // Material under the panels: plain Text needs one (no debug underline), and it paints nothing.
      child: Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(
          builder: (context, box) {
            if (box.maxWidth >= kWebPanelHideBelow) {
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: kWebPanelWidth * 2 + kWebColumnMax + kWebPanelGap * 4,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: kWebPanelGap),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: kWebPanelWidth,
                          child: WebSidePanel(gameId: widget.gameId, yearTopicKeys: widget.yearTopicKeys, board: _board),
                        ),
                        const SizedBox(width: kWebPanelGap),
                        Expanded(child: game),
                        const SizedBox(width: kWebPanelGap),
                        // The right column: how to play during a round, one child-directed ad after it (web_ads.dart).
                        SizedBox(key: const Key('web.rightColumn'), width: kWebPanelWidth, child: WebRightColumn(gameId: widget.gameId)),
                      ],
                    ),
                  ),
                ),
              );
            }
            final strip = widget.showStrip && box.maxHeight >= 600;
            return ValueListenableBuilder<bool>(
              valueListenable: webRoundOver,
              builder: (context, over, _) => Column(
                children: [
                  if (strip) WebProgressStrip(yearTopicKeys: widget.yearTopicKeys),
                  Expanded(child: game),
                  // Phones: one ad under the results, well away from the buttons, and only on a tall enough screen.
                  if (over && widget.gameId != null && box.maxHeight >= 700 && box.maxWidth >= 320 && adReady('results'))
                    const Padding(
                      padding: EdgeInsets.only(top: 24),
                      child: WebAdBox(place: 'results', width: 300, height: 250),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

TextStyle _small(BuildContext c, {bool bold = false}) =>
    TextStyle(fontSize: 15, height: 1.25, fontWeight: bold ? FontWeight.w700 : FontWeight.w500, color: Theme.of(c).colorScheme.onSurface);

/// The colour of each difficulty (also used by the Auto select banner): easy green, medium amber, hard purple.
const Color kEasyColor = Color(0xFF2E9E6B);
const Color kMediumColor = Color(0xFFD98A00);
const Color kHardColor = Color(0xFF7B4FD6);

const Color _skyTop = Color(0xFF16224A);
const Color _skyBottom = Color(0xFF3D2272);
const Color _gold = Color(0xFFFFC83D);

/// The left panel: a night-sky card (stars lit, a row of ten stars that fill, streak, coins, best score), the difficulty
/// medals, the achievements as badges, the link to My stars, and the versions of this build. [board] is null inside the
/// phone menu (the best score is then read from storage). [embedded]: the menu scrolls it, so it adds no scroll of its own.
class WebSidePanel extends StatelessWidget {
  const WebSidePanel({super.key, required this.gameId, required this.yearTopicKeys, this.board, this.embedded = false});
  final String? gameId;
  final List<String> yearTopicKeys;
  final GameScoreBoard? board;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final b = board;
    return Semantics(
      container: true,
      label: 'Your progress',
      child: b == null ? _body(context, null) : ListenableBuilder(listenable: b, builder: (context, _) => _body(context, b)),
    );
  }

  Widget _body(BuildContext context, GameScoreBoard? b) {
    final view = WebProgressView.read(storageGet, yearTopicKeys: yearTopicKeys);
    final best = b?.best ?? (gameId == null ? null : readBest(storageGet, gameId!));
    final column = Column(
      key: const Key('web.panel.all'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StarCard(view: view, best: best, board: b, hasGame: gameId != null),
        const SizedBox(height: 12),
        _DifficultyCard(view: view),
        const SizedBox(height: 12),
        _BadgesCard(view: view),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const Key('web.panel.myStars'),
          style: OutlinedButton.styleFrom(minimumSize: const Size(44, 44), shape: const StadiumBorder()),
          onPressed: () => openInNewTab('/trail.html'),
          icon: const Icon(Icons.auto_awesome, size: 18),
          label: const Text('My stars'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const Key('web.panel.report'),
          style: OutlinedButton.styleFrom(minimumSize: const Size(44, 44), shape: const StadiumBorder()),
          onPressed: () => openInNewTab('/report.html'),
          icon: const Icon(Icons.bar_chart, size: 18),
          label: const Text('Report'),
        ),
        const SizedBox(height: 12),
        const _VersionsBlock(),
        const SizedBox(height: 12),
      ],
    );
    if (embedded) return column;
    return SingleChildScrollView(key: const Key('web.sidePanel'), padding: const EdgeInsets.only(top: 8), child: column);
  }
}

class _StarCard extends StatelessWidget {
  const _StarCard({required this.view, required this.best, required this.board, required this.hasGame});
  final WebProgressView view;
  final int? best;
  final GameScoreBoard? board;
  final bool hasGame;

  @override
  Widget build(BuildContext context) {
    const white = Colors.white;
    const dim = Color(0xB3FFFFFF);
    final lit = view.stars.clamp(0, 10);
    Widget chip(IconData icon, String text, {Key? key}) => Container(
          key: key,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(color: const Color(0x26FFFFFF), borderRadius: BorderRadius.circular(20)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 14, color: _gold),
            const SizedBox(width: 4),
            Text(text, style: const TextStyle(color: white, fontSize: 12.5, fontWeight: FontWeight.w700)),
          ]),
        );
    final gameStars = board?.stars;
    return Container(
      key: const Key('web.panel.stars.card'),
      decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [_skyTop, _skyBottom]),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 10, offset: Offset(0, 4))],
      ),
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: const _SkyPainter(),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const _GlowStar(),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          container: true,
                          label: '${view.stars} stars lit',
                          excludeSemantics: true,
                          child: Row(
                            key: const Key('web.panel.stars'),
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text('${view.stars}', style: const TextStyle(color: white, fontSize: 34, height: 1.05, fontWeight: FontWeight.w800)),
                              const SizedBox(width: 6),
                              const Flexible(
                                child: Text('stars lit', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: dim, fontSize: 14, fontWeight: FontWeight.w600)),
                              ),
                            ],
                          ),
                        ),
                        Text('${view.started} started', key: const Key('web.panel.started'), style: const TextStyle(color: dim, fontSize: 13)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Ten stars that fill as the player lights them (the "Ten stars" badge is the full row).
              ExcludeSemantics(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < 10; i++)
                      Icon(i < lit ? Icons.star_rounded : Icons.star_outline_rounded, size: 17, color: i < lit ? _gold : const Color(0x55FFFFFF)),
                  ],
                ),
              ),
              if (view.streakDays > 0 || view.coins != null || best != null || board?.score != null || gameStars != null || board?.progress != null) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (view.streakDays > 0)
                      chip(Icons.local_fire_department_rounded, '${view.streakDays} ${view.streakDays == 1 ? 'day' : 'days'}', key: const Key('web.panel.streak')),
                    if (view.coins != null) chip(Icons.monetization_on_rounded, '${view.coins}', key: const Key('web.panel.coins')),
                    // The game's own numbers, small and only when there are some: no separate strip any more.
                    if (hasGame && board?.score != null) chip(Icons.bolt_rounded, 'Now ${board!.score}', key: const Key('web.panel.score')),
                    if (hasGame && best != null) chip(Icons.flag_rounded, 'Best $best', key: const Key('web.panel.best')),
                    if (gameStars != null)
                      chip(Icons.star_rounded, '$gameStars of ${board!.starsMax}', key: const Key('web.panel.gameStars')),
                    if (board?.progress != null) chip(Icons.timeline_rounded, board!.progress!, key: const Key('web.panel.progress')),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _GlowStar extends StatelessWidget {
  const _GlowStar();

  @override
  Widget build(BuildContext context) => Container(
        width: 52,
        height: 52,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [Color(0x66FFC83D), Color(0x00FFC83D)]),
        ),
        child: const Icon(Icons.star_rounded, size: 38, color: _gold, shadows: [Shadow(color: Color(0xAAFFC83D), blurRadius: 14)]),
      );
}

/// A deterministic little sky: dots of different size and brightness and a soft planet in the corner. No animation, so
/// nothing keeps a test or a low-power phone busy.
class _SkyPainter extends CustomPainter {
  const _SkyPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(11);
    final p = Paint();
    for (var i = 0; i < 34; i++) {
      final x = rnd.nextDouble() * size.width;
      final y = rnd.nextDouble() * size.height;
      p.color = Colors.white.withValues(alpha: lerpDouble(0.15, 0.8, rnd.nextDouble())!);
      canvas.drawCircle(Offset(x, y), lerpDouble(0.6, 1.7, rnd.nextDouble())!, p);
    }
    final planet = Offset(size.width - 8, size.height + 4);
    p.shader = const RadialGradient(colors: [Color(0x55A98BFF), Color(0x00A98BFF)]).createShader(Rect.fromCircle(center: planet, radius: 70));
    canvas.drawCircle(planet, 70, p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _Card extends StatelessWidget {
  const _Card({super.key, required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(title, style: _small(context, bold: true).copyWith(fontSize: 15))),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

/// Three medals, one per difficulty: how many activities the player has passed at it (8 of any 10 right in a row).
class _DifficultyCard extends StatelessWidget {
  const _DifficultyCard({required this.view});
  final WebProgressView view;

  @override
  Widget build(BuildContext context) {
    Widget medal(Key key, String label, IconData icon, Color color, int n) => Expanded(
          child: Semantics(
            container: true,
            label: '$label: $n ${n == 1 ? 'activity' : 'activities'} passed',
            excludeSemantics: true,
            child: Column(
              key: key,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: n > 0 ? color : color.withValues(alpha: 0.16),
                    boxShadow: n > 0 ? [BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: 8)] : null,
                  ),
                  child: Icon(icon, size: 20, color: n > 0 ? Colors.white : color),
                ),
                const SizedBox(height: 4),
                Text('$n', style: _small(context, bold: true).copyWith(fontSize: 17)),
                Text(label, style: _small(context).copyWith(fontSize: 12)),
              ],
            ),
          ),
        );
    final none = view.doneEasy + view.doneMedium + view.doneHard == 0;
    return _Card(
      key: const Key('web.panel.ladder'),
      title: 'Difficulty',
      child: Column(
        children: [
          Row(children: [
            medal(const Key('web.medal.easy'), 'Easy', Icons.circle, kEasyColor, view.doneEasy),
            medal(const Key('web.medal.medium'), 'Medium', Icons.change_history_rounded, kMediumColor, view.doneMedium),
            medal(const Key('web.medal.hard'), 'Hard', Icons.hexagon_rounded, kHardColor, view.doneHard),
          ]),
          if (none) ...[
            const SizedBox(height: 8),
            Text('Pass an activity with 8 right out of 10 to light a medal.', style: _small(context).copyWith(fontSize: 12.5)),
          ],
        ],
      ),
    );
  }
}

const _badgeIcons = <String, IconData>{
  'first_star': Icons.star_rounded,
  'five_stars': Icons.auto_awesome,
  'ten_stars': Icons.workspace_premium_rounded,
  'full_topic': Icons.menu_book_rounded,
  'year_done': Icons.emoji_events_rounded,
};

class _BadgesCard extends StatelessWidget {
  const _BadgesCard({required this.view});
  final WebProgressView view;

  @override
  Widget build(BuildContext context) => _Card(
        key: const Key('web.panel.badges'),
        title: 'Achievements  ${view.earned} of 6',
        child: Wrap(
          spacing: 8,
          runSpacing: 10,
          children: [for (final a in view.achievements) _Badge(a)],
        ),
      );
}

class _Badge extends StatelessWidget {
  const _Badge(this.a);
  final Achievement a;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: '${a.label}, ${a.earned ? 'earned' : 'not yet'}',
      excludeSemantics: true,
      child: SizedBox(
        key: Key('web.badge.${a.id}'),
        width: 62,
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: a.earned ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFD75E), Color(0xFFF08A00)]) : null,
                color: a.earned ? null : scheme.surface,
                border: a.earned ? null : Border.all(color: scheme.outlineVariant, width: 1.5),
                boxShadow: a.earned ? const [BoxShadow(color: Color(0x66F08A00), blurRadius: 8)] : null,
              ),
              child: Icon(a.earned ? (_badgeIcons[a.id] ?? Icons.stars) : Icons.lock_outline_rounded, size: 22, color: a.earned ? Colors.white : scheme.onSurface.withValues(alpha: 0.45)),
            ),
            const SizedBox(height: 3),
            Text(
              a.label,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: _small(context, bold: a.earned).copyWith(fontSize: 11.5, height: 1.15, color: a.earned ? scheme.onSurface : scheme.onSurface.withValues(alpha: 0.6)),
            ),
          ],
        ),
      ),
    );
  }
}

/// App, games and site versions of this build: small, the last block of the panel (and of the phone menu).
class _VersionsBlock extends StatelessWidget {
  const _VersionsBlock();

  @override
  Widget build(BuildContext context) => FutureBuilder<WebBuildInfo>(
        future: WebBuildInfo.load(),
        builder: (context, snap) {
          final v = snap.data;
          if (v == null || v.isEmpty) return const SizedBox.shrink();
          final scheme = Theme.of(context).colorScheme;
          final mono = TextStyle(fontFamily: 'monospace', fontSize: 11.5, height: 1.3, color: scheme.onSurface.withValues(alpha: 0.7));
          Widget line(String label, String? value) => value == null
              ? const SizedBox.shrink()
              : Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(label, style: mono), Text(value, style: mono)]);
          return Padding(
            key: const Key('web.panel.versions'),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Semantics(
              container: true,
              label: 'Versions. App ${v.app ?? 'unknown'}, games ${v.games ?? 'unknown'}, site ${v.site ?? 'unknown'}',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Versions', style: mono.copyWith(fontWeight: FontWeight.w700)),
                  line('App', v.app),
                  line('Games', v.games),
                  line('Site', v.site),
                ],
              ),
            ),
          );
        },
      );
}

/// One line above the game on a narrow, tall window: stars, coins and the link to My stars.
class WebProgressStrip extends StatelessWidget {
  const WebProgressStrip({super.key, required this.yearTopicKeys});
  final List<String> yearTopicKeys;

  @override
  Widget build(BuildContext context) {
    final view = WebProgressView.read(storageGet, yearTopicKeys: yearTopicKeys);
    final parts = ['${view.stars} stars', if (view.coins != null) '${view.coins} coins'];
    return Semantics(
      container: true,
      label: 'Progress',
      child: SizedBox(
        key: const Key('web.progressStrip'),
        height: 40,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(child: Text(parts.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: _small(context, bold: true))),
            const SizedBox(width: 8),
            InkWell(
              key: const Key('web.strip.myStars'),
              onTap: () => openInNewTab('/trail.html'),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40, minWidth: 44),
                child: Center(child: Text('My stars', style: _small(context, bold: true).copyWith(color: Theme.of(context).colorScheme.primary, decoration: TextDecoration.underline))),
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              key: const Key('web.strip.report'),
              onTap: () => openInNewTab('/report.html'),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40, minWidth: 44),
                child: Center(child: Text('Report', style: _small(context, bold: true).copyWith(color: Theme.of(context).colorScheme.primary, decoration: TextDecoration.underline))),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
