// Rules and tips for the web product (R1, web side). Shared by the Mind and Craft overlays: build_game.sh copies
// overlay/common on top of the app, then the family overlay. The first time a game is played in this browser the
// rules dialog opens by itself; afterwards a Rules button reopens it. The only thing remembered is one small flag per
// game in the browser (no progress, no account). The text is the apps' own (web_rules_data.dart, generated).
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'web_bar.dart';
import 'web_bar_overflow.dart';
import 'web_fullscreen.dart';
import 'web_platform.dart';
import 'web_progress_view.dart' show readBest;
import 'web_rules_data.dart';
import 'web_rules_model.dart';
import 'web_shell_layout.dart';
import 'web_theme.dart';

/// The text for every game, by game id (generated: see web_rules_data.dart).
const Map<String, GameRules> webRules = webRulesData;

bool _seen(String id) => storageGet('rules-seen:$id') != null;

// A browser that blocks storage simply shows the rules every time.
void _markSeen(String id) => storageSet('rules-seen:$id', '1');

/// Opens the rules dialog for [gameId]. Does nothing for an id without rules text.
Future<void> showWebRules(BuildContext context, String gameId) {
  final rules = webRules[gameId];
  if (rules == null) return Future<void>.value();
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      key: const Key('web.rules.dialog'),
      title: Text('How to play ${rules.title}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final r in rules.rules)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(r),
              ),
            if (rules.tips.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Tips', style: Theme.of(ctx).textTheme.titleSmall),
              const SizedBox(height: 4),
              for (final t in rules.tips)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('• $t'),
                ),
            ],
          ],
        ),
      ),
      actions: [
        // Autofocus: Enter or Space presses it, Esc closes the dialog too (B-16, B-09, B-20 point 4).
        FilledButton(
          key: const Key('web.rules.gotIt'),
          autofocus: true,
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Got it (Enter)'),
        ),
      ],
    ),
  );
}

/// Wraps a game screen with a thin top bar: "All games" (back to the catalog), the [actions] of the build (game and
/// topic switching, Learn: see web_bar.dart) and "Rules". The first time this game is opened in this browser the
/// rules dialog opens by itself.
class RulesGate extends StatefulWidget {
  const RulesGate({
    super.key,
    required this.gameId,
    required this.child,
    this.actions = const [],
    this.autoOpen = true,
    this.yearTopicKeys = const [],
    this.title,
    this.keepBest = true,
  });
  final String gameId;

  /// Passed to [WebPanelsLayout.keepBest].
  final bool keepBest;

  /// Every topic key of the year on screen (the side panel's "A year done"); empty when the build has none.
  final List<String> yearTopicKeys;

  /// Open the rules by themselves the first time (off while a screen other than the game is showing).
  final bool autoOpen;
  final Widget child;
  final List<Widget> actions;

  /// The short line the phone top bar shows next to the menu button (the game, and the activity when there is one).
  final String? title;

  @override
  State<RulesGate> createState() => _RulesGateState();
}

class _RulesGateState extends State<RulesGate> {
  // B-20 point 4: the first time a game opens, its how-to is a one-line banner over the intro, never a blocking dialog.
  // Enter and Space go to the game's Start button; the banner goes away at the first key or tap, or after 25 seconds.
  bool _banner = false;
  Timer? _hide;
  final GlobalKey<ScaffoldState> _scaffold = GlobalKey<ScaffoldState>();

  /// The best score of this game, kept up to date by the layout under the bar (the phone bar shows it).
  final ValueNotifier<int?> _best = ValueNotifier<int?>(null);

  @override
  void initState() {
    super.initState();
    _best.value = readBest(storageGet, widget.gameId);
    if (widget.autoOpen && webRules.containsKey(widget.gameId) && !_seen(widget.gameId)) {
      _banner = true;
      _markSeen(widget.gameId);
      HardwareKeyboard.instance.addHandler(_onKey);
      _hide = Timer(const Duration(seconds: 25), _dismiss);
    }
  }

  bool _onKey(KeyEvent e) {
    if (e is KeyDownEvent) _dismiss();
    return false;
  }

  void _dismiss() {
    _hide?.cancel();
    HardwareKeyboard.instance.removeHandler(_onKey);
    if (mounted && _banner) setState(() => _banner = false);
  }

  @override
  void dispose() {
    _hide?.cancel();
    HardwareKeyboard.instance.removeHandler(_onKey);
    _best.dispose();
    super.dispose();
  }

  /// A tap on something inside the phone menu: let it act (a dialog, a pop-up, a page change), then slide the menu away.
  void _closeMenuSoon() {
    Future<void>.delayed(const Duration(milliseconds: 220), () {
      if (mounted) _scaffold.currentState?.closeDrawer();
    });
  }

  @override
  Widget build(BuildContext context) {
    final has = webRules.containsKey(widget.gameId);
    final size = MediaQuery.sizeOf(context);
    final compact = webCompact(size);
    // Under 1100 wide "All games" and "Rules" are icons, so the Game menu and the pickers keep their room (B-05).
    final narrow = size.width < 1100;
    return Scaffold(
      key: _scaffold,
      backgroundColor: Colors.transparent,
      resizeToAvoidBottomInset: false,
      // The phone menu: Home first, then every bar control, Rules, then the progress panel and the versions.
      drawer: compact ? _menuDrawer(context, has) : null,
      body: Column(
        children: [
          Material(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: SafeArea(
              bottom: false,
              child: SizedBox(
                height: 44,
                child: compact ? _compactBar(context) : _fullBar(context, has, narrow),
              ),
            ),
          ),
          if (_banner && has) _howToBanner(context),
          Expanded(
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) => _dismiss(),
              child: WebPanelsLayout(
                gameId: widget.gameId,
                yearTopicKeys: widget.yearTopicKeys,
                showStrip: !compact,
                keepBest: widget.keepBest,
                bestOut: _best,
                child: widget.child,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fullBar(BuildContext context, bool has, bool narrow) => Row(
        children: [
          BarButton(
            key: const Key('web.allGames'),
            color: BarColors.allGames,
            onPressed: () => navigateTo('/go/'),
            icon: Icons.apps,
            iconOnly: narrow,
            label: 'All games',
          ),
          Expanded(
            // Buttons that do not fit go into the bar's More menu (owner, 23 Dec 2026).
            child: BarOverflow(
              key: const Key('web.bar.actions'),
              // Rules sits right after the Game menu, the first action (owner, 23 Dec 2026).
              items: [
                ...widget.actions.take(1),
                if (has)
                  BarButton(
                    key: const Key('web.rules.button'),
                    color: BarColors.rules,
                    onPressed: () => showWebRules(context, widget.gameId),
                    icon: Icons.help_outline,
                    iconOnly: narrow,
                    label: 'Rules',
                  ),
                ...widget.actions.skip(1),
              ].map(barItem).toList(),
            ),
          ),
          const WebFullscreenButton(),
          const WebThemeButton(),
        ],
      );

  /// The phone top bar: one menu button (it opens the drawer; it never leaves the page), the game and activity name,
  /// and the best score when the game has one. Home is an item inside the menu.
  Widget _compactBar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        IconButton(
          key: const Key('web.menu.button'),
          tooltip: 'Menu',
          iconSize: 26,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 44),
          onPressed: () => _scaffold.currentState?.openDrawer(),
          icon: const Icon(Icons.menu),
        ),
        Expanded(
          child: Text(
            widget.title ?? webGameTitle(widget.gameId),
            key: const Key('web.menu.title'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: scheme.onSurface),
          ),
        ),
        ValueListenableBuilder<int?>(
          valueListenable: _best,
          builder: (context, best, _) => best == null
              ? const SizedBox.shrink()
              : Container(
                  key: const Key('web.menu.best'),
                  margin: const EdgeInsets.only(right: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: ShapeDecoration(color: scheme.primaryContainer, shape: const StadiumBorder()),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.flag_rounded, size: 14, color: scheme.onPrimaryContainer),
                    const SizedBox(width: 3),
                    Text('Best $best', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: scheme.onPrimaryContainer)),
                  ]),
                ),
        ),
        const WebFullscreenButton(),
        const WebThemeButton(),
      ],
    );
  }

  Widget _menuDrawer(BuildContext context, bool has) {
    final scheme = Theme.of(context).colorScheme;
    final width = math.min(340.0, MediaQuery.sizeOf(context).width * 0.88);
    return Drawer(
      key: const Key('web.menu.drawer'),
      width: width,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
              child: Row(
                children: [
                  Expanded(child: Semantics(header: true, child: Text('Menu', style: Theme.of(context).textTheme.titleMedium))),
                  IconButton(
                    key: const Key('web.menu.close'),
                    tooltip: 'Close menu',
                    onPressed: () => _scaffold.currentState?.closeDrawer(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                children: [
                  // Home is an item here, not the menu button's job (the old hamburger went straight to the home page).
                  ListTile(
                    key: const Key('web.menu.home'),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    leading: Icon(Icons.home_rounded, color: scheme.primary),
                    title: const Text('Home'),
                    subtitle: const Text('All games'),
                    onTap: () => navigateTo('/go/'),
                  ),
                  const Divider(height: 8),
                  const SizedBox(height: 4),
                  for (var i = 0; i < widget.actions.length; i++) ...[
                    Listener(
                      behavior: HitTestBehavior.translucent,
                      onPointerUp: (_) => _closeMenuSoon(),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Align(alignment: Alignment.centerLeft, child: widget.actions[i]),
                      ),
                    ),
                    // Rules sits right after the Game menu, as on the top bar.
                    if (i == 0 && has)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: BarButton(
                            key: const Key('web.rules.button'),
                            color: BarColors.rules,
                            onPressed: () {
                              _scaffold.currentState?.closeDrawer();
                              showWebRules(context, widget.gameId);
                            },
                            icon: Icons.help_outline,
                            label: 'Rules',
                          ),
                        ),
                      ),
                  ],
                  const SizedBox(height: 12),
                  WebSidePanel(gameId: widget.gameId, yearTopicKeys: widget.yearTopicKeys, embedded: true),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _howToBanner(BuildContext context) {
    final rules = webRules[widget.gameId]!;
    final scheme = Theme.of(context).colorScheme;
    final line = rules.rules.isEmpty ? rules.title : rules.rules.first;
    return Material(
      key: const Key('web.rules.banner'),
      color: scheme.secondaryContainer,
      child: SizedBox(
        height: 36,
        child: Row(
          children: [
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'How to play: $line',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: scheme.onSecondaryContainer, fontWeight: FontWeight.w600),
              ),
            ),
            TextButton(
              key: const Key('web.rules.bannerMore'),
              style: TextButton.styleFrom(foregroundColor: scheme.onSecondaryContainer),
              onPressed: () {
                _dismiss();
                showWebRules(context, widget.gameId);
              },
              child: const Text('All rules'),
            ),
            IconButton(
              key: const Key('web.rules.bannerClose'),
              tooltip: 'Close',
              iconSize: 18,
              color: scheme.onSecondaryContainer,
              onPressed: _dismiss,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }
}

/// A readable name for a game id when the shell gives no title: `door_runner` gives `Door runner`.
String webGameTitle(String id) {
  final s = id.replaceAll('_', ' ').trim();
  return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}
