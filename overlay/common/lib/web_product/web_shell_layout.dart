// W7: the web layout around every game, built once (RulesGate wraps it; no game draws its own). Under the thin top bar:
//   wide (1100 px and up): [left panel 240] [game column, 1000 at most] [empty right column 240]   gaps 16
//   narrower: the game column fills the width; a one-line strip of stars and coins above it when the window is tall
// The game column starts with the shared score chip (game_core GameScoreChip, one line, top centre; nothing while the
// game reports no numbers) and the game below it, which gets exactly the remaining height and never scrolls the page.
// The right column stays empty, with no placeholder, until the child-directed ad check (C9) is done (owner, 2026-12).
// The web shows no app names and no year or topic names in the panel.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:game_core/host/game_host.dart';
import 'package:game_core/kit/kit.dart' show GameScoreChip, GameScoreBoard;

import 'web_platform.dart';
import 'web_progress_view.dart';

const double kWebPanelHideBelow = 1100;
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
  const WebPanelsLayout({super.key, this.gameId, this.yearTopicKeys = const [], required this.child});

  /// The game on screen, or null on a list page (then there is no "This game" block).
  final String? gameId;

  /// Every topic key of the year on screen, for the "A year done" achievement (empty when unknown).
  final List<String> yearTopicKeys;
  final Widget child;

  @override
  State<WebPanelsLayout> createState() => _WebPanelsLayoutState();
}

class _WebPanelsLayoutState extends State<WebPanelsLayout> {
  final GameScoreBoard _board = GameScoreBoard();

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
  }

  /// The best of a game is the highest score seen: kept on this device (`amc.best.<id>`), shown in the chip.
  void _keepBest() {
    final id = widget.gameId;
    if (id == null) return;
    final cand = math.max(_board.score ?? 0, _board.best ?? 0);
    if (cand <= 0) return;
    if ((readBest(storageGet, id) ?? 0) < cand) storageSet('$bestKeyPrefix$id', '$cand');
    if (cand != _board.best) _board.report(best: cand);
  }

  @override
  void dispose() {
    _board.removeListener(_keepBest);
    _board.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = Column(
      children: [
        GameScoreChip(board: _board),
        Expanded(child: RepaintBoundary(child: ClipRect(child: widget.child))),
      ],
    );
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
                      // The right column: empty and invisible until the ad check (C9), so the game stays centred.
                      const SizedBox(key: Key('web.rightColumn'), width: kWebPanelWidth),
                    ],
                  ),
                ),
              ),
            );
          }
          final strip = box.maxHeight >= 600;
          return Column(
            children: [
              if (strip) WebProgressStrip(yearTopicKeys: widget.yearTopicKeys),
              Expanded(child: game),
            ],
          );
        },
        ),
      ),
    );
  }
}

TextStyle _small(BuildContext c, {bool bold = false}) =>
    TextStyle(fontSize: 15, height: 1.25, fontWeight: bold ? FontWeight.w700 : FontWeight.w500, color: Theme.of(c).colorScheme.onSurface);

/// The left panel: first all games (stars, coins, achievements, My stars), then this game.
class WebSidePanel extends StatelessWidget {
  const WebSidePanel({super.key, required this.gameId, required this.yearTopicKeys, required this.board});
  final String? gameId;
  final List<String> yearTopicKeys;
  final GameScoreBoard board;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final view = WebProgressView.read(storageGet, yearTopicKeys: yearTopicKeys);
    Widget block(String title, List<Widget> kids, {Key? key}) => Container(
          key: key,
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(header: true, child: Text(title, style: _small(context, bold: true).copyWith(fontSize: 17))),
              const SizedBox(height: 6),
              ...kids,
            ],
          ),
        );
    Widget row(String label, String value, {Key? key}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            key: key,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(child: Text(label, style: _small(context))),
              Text(value, style: _small(context, bold: true)),
            ],
          ),
        );
    return Semantics(
      container: true,
      label: 'Your progress',
      child: ListenableBuilder(
        listenable: board,
        builder: (context, _) {
          final best = board.best ?? (gameId == null ? null : readBest(storageGet, gameId!));
          return SingleChildScrollView(
            key: const Key('web.sidePanel'),
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                block('All games', [
                  row('Stars lit', '${view.stars}', key: const Key('web.panel.stars')),
                  row('Topics started', '${view.started}', key: const Key('web.panel.started')),
                  if (view.coins != null) row('Coins', '${view.coins}', key: const Key('web.panel.coins')),
                  row('Achievements', '${view.earned} of 6', key: const Key('web.panel.achievements')),
                  const SizedBox(height: 4),
                  for (final a in view.achievements) _Badge(a),
                  const SizedBox(height: 6),
                  TextButton(
                    key: const Key('web.panel.myStars'),
                    style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: const Size(44, 44)),
                    onPressed: () => navigateTo('/trail.html'),
                    child: Text('My stars', style: _small(context, bold: true)),
                  ),
                ], key: const Key('web.panel.all')),
                if (gameId != null)
                  block('This game', [
                    row('Best score', best == null ? 'None yet' : '$best', key: const Key('web.panel.best')),
                    if (board.stars != null)
                      row('Stars', '${'★' * board.stars!.clamp(0, board.starsMax)}${'☆' * (board.starsMax - board.stars!.clamp(0, board.starsMax))}',
                          key: const Key('web.panel.gameStars')),
                    if (board.progress != null) row('Progress', board.progress!, key: const Key('web.panel.progress')),
                  ], key: const Key('web.panel.game')),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.a);
  final Achievement a;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = a.earned ? scheme.primary : scheme.onSurface.withValues(alpha: 0.55);
    return Semantics(
      label: '${a.label}, ${a.earned ? 'earned' : 'not yet'}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          key: Key('web.badge.${a.id}'),
          children: [
            Icon(a.earned ? Icons.stars : Icons.circle_outlined, size: 20, color: color),
            const SizedBox(width: 8),
            Expanded(child: Text(a.label, style: _small(context, bold: a.earned).copyWith(color: color))),
          ],
        ),
      ),
    );
  }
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
              onTap: () => navigateTo('/trail.html'),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40, minWidth: 44),
                child: Center(child: Text('My stars', style: _small(context, bold: true).copyWith(color: Theme.of(context).colorScheme.primary, decoration: TextDecoration.underline))),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
