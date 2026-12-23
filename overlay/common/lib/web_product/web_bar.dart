// The controls of the thin top bar (W6): Year, Game, Topic, I know this and Learn. They are plain Material widgets so
// the Craft and Mind shells can both use them (the Mind shell shows only the Game menu). All state is passed in; the
// shells decide what a choice does.
import 'package:flutter/material.dart';
import 'package:game_core/engine/engine.dart' show Difficulty, DifficultyMode, PlayFlow;

import '../ui/kit/ds_art.dart';
import 'web_bar_overflow.dart';
import 'web_catalog.dart';
import 'web_shell_layout.dart' show webCompact;
import 'web_platform.dart';
import 'topic_art.dart';
import 'web_state_model.dart';

/// One colour per bar button, so each is easy to tell apart.
class BarColors {
  static const allGames = Color(0xFF455A64);
  static const game = Color(0xFF7B1FA2);
  static const year = Color(0xFF1565C0);
  static const topic = Color(0xFF00897B);
  static const difficulty = Color(0xFF3949AB);
  static const flow = Color(0xFF5D4037);
  static const known = Color(0xFF2E7D32);

  /// "I know this" (Skipped): grey-blue, never green (owner, 21 Dec 2026).
  static const skipped = Color(0xFF607D9B);
  static const learn = Color(0xFFEF6C00);
  static const rules = Color(0xFFC2185B);
}

const TextStyle _barText = TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white);

/// The same filled, rounded look for every bar button (one font, one size, white on its own colour).
ButtonStyle barButtonStyle(Color color) => FilledButton.styleFrom(
      backgroundColor: color,
      foregroundColor: Colors.white,
      disabledBackgroundColor: color.withValues(alpha: 0.4),
      disabledForegroundColor: Colors.white70,
      textStyle: _barText,
      minimumSize: const Size(0, 34),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: const StadiumBorder(),
    );

/// A bar button: icon, label, own colour.
class BarButton extends StatelessWidget {
  const BarButton(
      {super.key,
      required this.color,
      required this.icon,
      required this.label,
      required this.onPressed,
      this.leading,
      this.iconOnly = false,
      this.dot = false});

  /// A small dot on the icon (for example "Lesson updated").
  final bool dot;
  final Color color;

  /// Only the icon is drawn (the label stays the tooltip and the screen-reader text): used on a phone-wide bar, where
  /// "All games" and "Rules" must not squeeze the Game menu (B-05).
  final bool iconOnly;

  /// Replaces the icon (for example a topic's own art).
  final Widget? leading;
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final menu = BarMenuScope.maybeOf(context);
    return menu == null ? _button() : _menuRow(menu);
  }

  /// The same button as a row of the bar's More menu: always with its label.
  Widget _menuRow(BarMenuScope menu) {
    final press = onPressed;
    final mark = leading ?? CircleAvatar(radius: 14, backgroundColor: color, child: Icon(icon, size: 16, color: Colors.white));
    return MenuItemButton(
      // Closed by hand after the press: closing first would drop the context the dialog opens from.
      closeOnActivate: false,
      onPressed: press == null
          ? null
          : () {
              press();
              menu.close();
            },
      leadingIcon: dot ? Badge(smallSize: 9, child: mark) : mark,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 280),
        child: Text(label, overflow: TextOverflow.ellipsis),
      ),
    );
  }

  Widget _button() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: iconOnly
            ? Tooltip(
                message: label,
                child: FilledButton(
                  onPressed: onPressed,
                  style: barButtonStyle(color).copyWith(
                    minimumSize: const WidgetStatePropertyAll(Size(44, 34)),
                    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)),
                  ),
                  child: Semantics(label: label, excludeSemantics: true, child: leading ?? Icon(icon, size: 20)),
                ),
              )
            : FilledButton.icon(
                onPressed: onPressed,
                style: barButtonStyle(color),
                icon: leading ?? (dot ? Badge(smallSize: 9, child: Icon(icon, size: 18)) : Icon(icon, size: 18)),
                label: Text(label, overflow: TextOverflow.ellipsis),
              ),
      );
}

String yearLabel(int y) => y == 0 ? 'Foundation' : 'Year $y';

/// Year chip: shows the active year, opens a picker with every year that has content.
class YearButton extends StatelessWidget {
  const YearButton({super.key, required this.year, required this.years, required this.onPick});
  final int? year;
  final List<int> years;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) => BarButton(
        key: const Key('web.bar.year'),
        color: BarColors.year,
        onPressed: () async {
          final y = await showYearDialog(context, years, year);
          if (y != null) onPick(y);
        },
        icon: Icons.school_outlined,
        label: year == null ? 'Choose year' : yearLabel(year!),
      );
}

Future<int?> showYearDialog(BuildContext context, List<int> years, int? current, {bool dismissible = true}) =>
    showDialog<int>(
      context: context,
      barrierDismissible: dismissible,
      builder: (ctx) => AlertDialog(
        key: const Key('web.yearDialog'),
        title: const Text('Which year are you in?'),
        content: SingleChildScrollView(
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final y in years)
                ChoiceChip(
                  key: Key('web.year.$y'),
                  label: Text(yearLabel(y)),
                  selected: y == current,
                  onSelected: (_) => Navigator.of(ctx).pop(y),
                ),
            ],
          ),
        ),
      ),
    );

/// A game's own tile art (the same icon as its homepage tile, `DsGameArt`), sized for a menu row. Learn is `quick_quiz`.
Widget webGameIcon(String gameId, {Key? key, double size = 32}) =>
    SizedBox(key: key, width: size, height: size, child: DsGameArt(gameId));

/// Game menu: Learn, then every game (Craft games for the year first, Mind games last). A choice calls [onPick] or
/// [onLearn]; the shell either switches in place (same build) or opens the other build.
class GameMenuButton extends StatelessWidget {
  const GameMenuButton({
    super.key,
    required this.catalog,
    required this.year,
    required this.currentSlug,
    required this.currentGameId,
    required this.onPick,
    this.onLearn,
    this.currentTitle,
  });
  final WebCatalog catalog;

  /// The name of the game on screen, shown after the word "Game" on the button.
  final String? currentTitle;
  final int? year;
  final String currentSlug;
  final String currentGameId;
  final ValueChanged<CatalogGame> onPick;
  final VoidCallback? onLearn;

  @override
  Widget build(BuildContext context) {
    final games = catalog.sorted(year, keepSlug: currentSlug, keepGameId: currentGameId);
    final firstMind = games.indexWhere((g) => !g.isCraft);
    return PopupMenuButton<Object>(
      key: const Key('web.bar.game'),
      tooltip: 'Switch game',
      // Each item acts in its own onTap, never in onSelected: on a phone this button sits in the menu drawer, which slides
      // away while the list is open, and a PopupMenuButton that is gone drops onSelected (no game opened, 23 Dec 2026).
      itemBuilder: (_) => [
        if (onLearn != null)
          PopupMenuItem<Object>(
            value: 'learn',
            onTap: onLearn,
            child: ListTile(leading: webGameIcon('quick_quiz'), title: const Text('Learn'), dense: true),
          ),
        for (var i = 0; i < games.length; i++) ...[
          if (i == firstMind) const PopupMenuDivider(),
          PopupMenuItem<Object>(
            value: games[i],
            onTap: () => onPick(games[i]),
            enabled: !(games[i].slug == currentSlug && games[i].gameId == currentGameId),
            child: ListTile(
              dense: true,
              leading: webGameIcon(games[i].gameId, key: Key('web.bar.game.icon.${games[i].gameId}')),
              title: Text(games[i].title),
              subtitle: Text(games[i].isCraft ? 'Maths and English' : 'Puzzle'),
              selected: games[i].slug == currentSlug && games[i].gameId == currentGameId,
            ),
          ),
        ],
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Container(
          height: 34,
          padding: const EdgeInsets.only(left: 12, right: 6),
          decoration: const ShapeDecoration(color: BarColors.game, shape: StadiumBorder()),
          child: DefaultTextStyle(
            style: _barText,
            child: IconTheme(
              data: const IconThemeData(color: Colors.white, size: 18),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.sports_esports_outlined),
                const SizedBox(width: 6),
                const Text('Game', key: Key('web.bar.gameLabel')),
                if (currentTitle != null)
                  ConstrainedBox(
                    // Shorter on a tablet, so a long game name does not push the Activity button out of view.
                    constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width < 1100 ? 110 : 180),
                    child: Text(': $currentTitle', key: const Key('web.bar.gameName'), overflow: TextOverflow.ellipsis),
                  ),
                const Icon(Icons.arrow_drop_down),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Activity button: opens a dialog with "Auto select" first and then the year's activities and their state. Tapping
/// one opens it; "I know this" marks it skipped (or undoes that); a mastered one shows Completed. The dialog is a bounded, centred card
/// (all four edges on screen, its list scrolls inside it) so nothing is cut at the bottom of a window or a phone.
class TopicButton extends StatelessWidget {
  const TopicButton({
    super.key,
    required this.topics,
    required this.state,
    required this.current,
    required this.onOpen,
    required this.onToggleKnown,
    this.label,
    this.lessonKeys = const {},
    this.updatedKeys = const {},
    this.onLesson,
    this.onAuto,
    this.autoActive = false,
    this.autoNote,
    this.marks = const {},
    this.struggling = const {},
    this.covered = const {},
    this.iconOnly = false,
  });
  final List<TopicRef> topics;

  /// Per topic key: easy, medium, hard completed (a completed difficulty shows green).
  final Map<String, List<bool>> marks;

  /// Per topic key: easy, medium, hard marked struggling (amber, retried later in Auto select).
  final Map<String, List<bool>> struggling;

  /// Per topic key: easy, medium, hard no longer needed because a harder one is cleared (grey).
  final Map<String, List<bool>> covered;
  final WebState state;
  final TopicRef? current;
  final ValueChanged<TopicRef> onOpen;
  final ValueChanged<TopicRef> onToggleKnown;
  final String? label;

  /// Topic keys that have a lesson, those among them whose lesson changed since it was read, and what the small
  /// Lesson button of a row does (opens the topic page).
  final Set<String> lessonKeys;
  final Set<String> updatedKeys;
  final ValueChanged<TopicRef>? onLesson;

  /// The first entry, "Auto select": null hides nothing but shows it as not available. [autoActive]: it is the mode now.
  final VoidCallback? onAuto;
  final bool autoActive;

  /// The line under "Auto select" (for example the activity and difficulty it plays next).
  final String? autoNote;
  final bool iconOnly;

  @override
  Widget build(BuildContext context) => BarButton(
        key: const Key('web.bar.topic'),
        color: BarColors.topic,
        iconOnly: iconOnly,
        onPressed: topics.isEmpty
            ? null
            : () => showTopicDialog(
                  context,
                  (ctx) => TopicSheet(
                    topics: topics,
                    state: state,
                    current: current,
                    onOpen: (t) {
                      Navigator.of(ctx).pop();
                      onOpen(t);
                    },
                    onToggleKnown: (t) {
                      Navigator.of(ctx).pop();
                      onToggleKnown(t);
                    },
                    lessonKeys: lessonKeys,
                    updatedKeys: updatedKeys,
                    onLesson: onLesson == null
                        ? null
                        : (t) {
                            Navigator.of(ctx).pop();
                            onLesson!(t);
                          },
                    onAuto: onAuto == null
                        ? null
                        : () {
                            Navigator.of(ctx).pop();
                            onAuto!();
                          },
                    autoActive: autoActive,
                    autoNote: autoNote,
                    marks: marks,
                    struggling: struggling,
                    covered: covered,
                    onClose: () => Navigator.of(ctx).pop(),
                  ),
                ),
        icon: autoActive ? Icons.auto_mode : Icons.list_alt,
        leading: !autoActive && current != null && TopicArt.has(current!.id) ? TopicArt(current!.id, size: 24) : null,
        label: autoActive ? 'Auto select' : (label ?? current?.title ?? 'Activity'),
      );
}

/// Shows [builder] in a bounded dialog card: at most 640 wide, never taller than the window minus its margins.
Future<T?> showTopicDialog<T>(BuildContext context, WidgetBuilder builder) => showDialog<T>(
      context: context,
      builder: (ctx) => Dialog(
        key: const Key('web.topicDialog'),
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: builder(ctx)),
      ),
    );

class TopicSheet extends StatelessWidget {
  const TopicSheet({
    super.key,
    required this.topics,
    required this.state,
    required this.current,
    required this.onOpen,
    required this.onToggleKnown,
    this.lessonKeys = const {},
    this.updatedKeys = const {},
    this.onLesson,
    this.onAuto,
    this.autoActive = false,
    this.autoNote,
    this.marks = const {},
    this.struggling = const {},
    this.covered = const {},
    this.onClose,
  });
  final Map<String, List<bool>> marks;
  final Map<String, List<bool>> struggling;
  final Map<String, List<bool>> covered;
  final List<TopicRef> topics;
  final WebState state;
  final TopicRef? current;
  final ValueChanged<TopicRef> onOpen;
  final ValueChanged<TopicRef> onToggleKnown;
  final Set<String> lessonKeys;
  final Set<String> updatedKeys;
  final ValueChanged<TopicRef>? onLesson;
  final VoidCallback? onAuto;
  final bool autoActive;
  final String? autoNote;
  final VoidCallback? onClose;

  static String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  @override
  Widget build(BuildContext context) {
    String? subject;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 4, 0),
          child: Row(
            children: [
              Expanded(child: Semantics(header: true, child: Text('Choose an activity', style: Theme.of(context).textTheme.titleMedium))),
              IconButton(key: const Key('web.topicSheet.close'), tooltip: 'Close', onPressed: onClose, icon: const Icon(Icons.close)),
            ],
          ),
        ),
        Flexible(
          child: ListView(
            key: const Key('web.topicSheet'),
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 12),
            children: [
              // Auto select is the first entry and is a MODE, not a topic: its own accent card (filled, with a badge), so the
              // student can tell it from the ordinary topics below it.
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
                child: Material(
                  key: const Key('web.topic.auto'),
                  color: onAuto == null ? scheme.surfaceContainerHighest : scheme.primary,
                  borderRadius: BorderRadius.circular(16),
                  elevation: onAuto == null ? 0 : 3,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: onAuto,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                      decoration: autoActive
                          ? BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: scheme.tertiary, width: 3),
                            )
                          : null,
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: onAuto == null ? scheme.surface : scheme.onPrimary.withValues(alpha: 0.2),
                            child: Icon(Icons.auto_mode, color: onAuto == null ? scheme.outline : scheme.onPrimary),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(children: [
                                  Flexible(
                                    child: Text('Auto select',
                                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                            fontWeight: FontWeight.w800, color: onAuto == null ? null : scheme.onPrimary)),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                                    decoration: ShapeDecoration(
                                        color: onAuto == null ? scheme.outlineVariant : scheme.onPrimary, shape: const StadiumBorder()),
                                    child: Text(autoActive ? 'ON' : 'MODE',
                                        key: const Key('web.topic.auto.badge'),
                                        style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                            color: onAuto == null ? scheme.onSurface : scheme.primary)),
                                  ),
                                ]),
                                const SizedBox(height: 2),
                                Text(
                                    onAuto == null
                                        ? 'Not available for this year yet'
                                        : (autoNote ?? 'The game picks the next activity for you, easy first'),
                                    style: TextStyle(fontSize: 13, color: onAuto == null ? null : scheme.onPrimary.withValues(alpha: 0.92))),
                              ],
                            ),
                          ),
                          if (onAuto != null) Icon(autoActive ? Icons.check_circle : Icons.chevron_right, color: scheme.onPrimary),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
                child: Text('Or pick one activity', style: Theme.of(context).textTheme.labelMedium),
              ),
              for (var i = 0; i < topics.length; i++) ...[
                if (topics[i].subject != subject)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text(_cap(subject = topics[i].subject), style: Theme.of(context).textTheme.titleSmall),
                  ),
                _row(context, topics[i], i),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, TopicRef t, int i) {
    final status = state.statusOf(t.key);
    final known = status == TopicStatus.known;
    final skipped = status == TopicStatus.skipped;
    return ListTile(
      key: Key('web.topic.${t.id}'),
      selected: t.key == current?.key,
      leading: TopicArt.has(t.id)
          ? Stack(clipBehavior: Clip.none, children: [
              TopicArt(t.id, size: 36),
              if (known) const Positioned(right: -4, bottom: -4, child: Icon(Icons.check_circle, size: 16, color: BarColors.known)),
              if (skipped) const Positioned(right: -4, bottom: -4, child: Icon(Icons.task_alt, size: 16, color: BarColors.skipped)),
            ])
          : known
              ? const Icon(Icons.check_circle, color: BarColors.known)
              : skipped
                  ? const Icon(Icons.task_alt, color: BarColors.skipped)
                  : Icon(status == TopicStatus.practising ? Icons.timelapse : Icons.radio_button_unchecked),
      title: Text(t.title),
      subtitle: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        runSpacing: 2,
        children: [
          Text(known
              ? 'Completed'
              : skipped
                  ? 'Skipped'
                  : (struggling[t.key] ?? const []).contains(true)
                  ? 'Come back to this'
                  : status == TopicStatus.practising
                      ? 'Practising'
                      : 'New'),
          DifficultyMarks(key: Key('web.marks.${t.id}'), compact: true, marks: marks[t.key] ?? const [false, false, false], struggling: struggling[t.key] ?? const [], covered: covered[t.key] ?? const []),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onLesson != null && lessonKeys.contains(t.key))
            IconButton(
              key: Key('web.lesson.${t.id}'),
              tooltip: updatedKeys.contains(t.key) ? 'Lesson, updated' : 'Lesson',
              onPressed: () => onLesson!(t),
              icon: updatedKeys.contains(t.key)
                  ? Badge(smallSize: 9, child: const Icon(Icons.auto_stories_outlined))
                  : const Icon(Icons.auto_stories_outlined),
            ),
          if (!known)
            TextButton(
              key: Key('web.known.${t.id}'),
              onPressed: () => onToggleKnown(t),
              child: Text(skipped ? 'Undo' : 'I know this'),
            ),
        ],
      ),
      onTap: () => onOpen(t),
    );
  }
}

/// The game menu with its own catalog loading: shows the games of this build at once and all games when the catalog
/// has loaded. [onPickHere] handles a game of this same build (switch in place); every other game opens its own page.
class CatalogGameMenu extends StatefulWidget {
  const CatalogGameMenu({
    super.key,
    required this.currentSlug,
    required this.currentGameId,
    required this.fallback,
    required this.year,
    required this.onPickHere,
    this.onLearnHere,
    this.topic,
    this.currentTitle,
  });
  final String currentSlug;
  final String currentGameId;

  /// The name of the game on screen (the button shows it).
  final String? currentTitle;

  /// The games of this build, used until (or if) the catalog cannot be read.
  final List<CatalogGame> fallback;
  final int? year;
  final ValueChanged<CatalogGame> onPickHere;

  /// Opens Learn in this build (Craft). Null in a Mind build: Learn then opens in the Craft build for the year.
  final VoidCallback? onLearnHere;

  /// The current topic (`subject`, `year`, `topic`), carried to another Craft game.
  final ({String subject, int year, String topic})? topic;

  @override
  State<CatalogGameMenu> createState() => _CatalogGameMenuState();
}

class _CatalogGameMenuState extends State<CatalogGameMenu> {
  WebCatalog? _catalog;

  @override
  void initState() {
    super.initState();
    loadWebCatalog().then((c) {
      if (mounted && c != null) setState(() => _catalog = c);
    });
  }

  @override
  Widget build(BuildContext context) {
    final catalog = _catalog ?? WebCatalog(widget.fallback, const []);
    final t = widget.topic;
    return GameMenuButton(
      catalog: catalog,
      year: widget.year,
      currentSlug: widget.currentSlug,
      currentGameId: widget.currentGameId,
      currentTitle: widget.currentTitle,
      onPick: (g) {
        if (g.slug == widget.currentSlug) {
          widget.onPickHere(g);
        } else {
          navigateTo(webGameUrl(g, subject: g.isCraft ? t?.subject : null, year: t?.year, topic: t?.topic));
        }
      },
      onLearn: widget.onLearnHere ??
          (catalog.learnSlug(widget.year) == null
              ? null
              : () => navigateTo(webLearnUrl(catalog.learnSlug(widget.year)!,
                  subject: t?.subject, year: t?.year, topic: t?.topic))),
    );
  }
}

/// The address of this page: its last path segment (`/memory-match/` gives `memory-match`, `/learn/` gives `learn`).
String currentWebSlug() {
  final segs = [for (final s in Uri.base.pathSegments) if (s.isNotEmpty && !s.contains('.')) s];
  return segs.isEmpty ? '' : segs.last;
}

/// The three marks of an activity: easy, medium, hard. A difficulty that is completed turns GREEN (with a tick, so colour is
/// never the only cue); the others are outlined. [active] outlines the one being played. A difficulty below a cleared
/// harder one is GREYED OUT (owner, 21 Dec 2026: "it is not needed anymore"): faded, with a dash instead of the letter.
class DifficultyMarks extends StatelessWidget {
  const DifficultyMarks({super.key, required this.marks, this.struggling = const [], this.covered = const [], this.active, this.compact = false});
  final List<bool> marks;

  /// Per difficulty: not completed, but a harder difficulty of the activity is, so it is no longer needed (grey).
  final List<bool> covered;

  /// Per difficulty: the game moved on after real effort and will come back to it (owner, 19 Dec 2026). Shown AMBER with
  /// an exclamation mark, never green, so it cannot be mistaken for a completed difficulty.
  final List<bool> struggling;

  /// Three small circles (E, M, H; a tick when done) for a crowded row such as a list entry.
  final bool compact;
  final Difficulty? active;

  static const Color done = Color(0xFF2E7D32);
  static const Color tricky = Color(0xFFB26A00);
  static const _names = ['Easy', 'Medium', 'Hard'];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final done = [for (var i = 0; i < 3; i++) i < marks.length && marks[i]];
    final skip = [for (var i = 0; i < 3; i++) !done[i] && i < covered.length && covered[i]];
    final hard = [for (var i = 0; i < 3; i++) !done[i] && !skip[i] && i < struggling.length && struggling[i]];
    final grey = scheme.onSurface.withValues(alpha: 0.32);
    String state(int i) => done[i] ? 'done' : skip[i] ? 'covered' : hard[i] ? 'struggling' : 'open';
    return Semantics(
      label: 'Difficulties: ${[for (var i = 0; i < 3; i++) '${_names[i]} ${done[i] ? 'done' : skip[i] ? 'not needed' : hard[i] ? 'tricky, to come back to' : 'not done'}'].join(', ')}',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++)
            if (compact)
              Container(
                key: Key('web.mark.${_names[i].toLowerCase()}.${state(i)}'),
                width: 20,
                height: 20,
                margin: const EdgeInsets.only(right: 3),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done[i] ? DifficultyMarks.done : hard[i] ? DifficultyMarks.tricky : Colors.transparent,
                  border: Border.all(color: done[i] ? DifficultyMarks.done : hard[i] ? DifficultyMarks.tricky : skip[i] ? grey : scheme.outline),
                ),
                child: done[i]
                    ? const Icon(Icons.check, size: 13, color: Colors.white)
                    : hard[i]
                        ? const Icon(Icons.priority_high, size: 13, color: Colors.white)
                        : skip[i]
                            ? Icon(Icons.remove, size: 13, color: grey)
                            : Text(_names[i][0], style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: scheme.onSurfaceVariant)),
              )
            else
            Container(
              key: Key('web.mark.${_names[i].toLowerCase()}.${state(i)}'),
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: ShapeDecoration(
                color: done[i] ? DifficultyMarks.done : hard[i] ? DifficultyMarks.tricky : Colors.transparent,
                shape: StadiumBorder(
                  side: BorderSide(
                    color: done[i] ? DifficultyMarks.done : hard[i] ? DifficultyMarks.tricky : skip[i] ? grey : scheme.outline,
                    width: active != null && active!.index == i ? 2.2 : 1,
                  ),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (done[i]) const Icon(Icons.check, size: 12, color: Colors.white),
                  if (hard[i]) const Icon(Icons.priority_high, size: 12, color: Colors.white),
                  Text(
                    _names[i],
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: done[i] || hard[i] ? Colors.white : skip[i] ? grey : scheme.onSurfaceVariant,
                      decoration: skip[i] ? TextDecoration.lineThrough : null,
                      decorationColor: grey,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The difficulty selector, next to Game, Year and Activity (bar, and the phone menu drawer): Auto select lets the game
/// pick the difficulty; Easy, Medium or Hard fixes it.
class DifficultyButton extends StatelessWidget {
  const DifficultyButton({super.key, required this.mode, required this.onPick, this.iconOnly = false});
  final DifficultyMode mode;
  final ValueChanged<DifficultyMode> onPick;
  final bool iconOnly;

  static String modeLabel(DifficultyMode m) => switch (m) {
        DifficultyMode.auto => 'Auto',
        DifficultyMode.easy => 'Easy',
        DifficultyMode.medium => 'Medium',
        DifficultyMode.hard => 'Hard',
      };

  @override
  Widget build(BuildContext context) => BarButton(
        key: const Key('web.bar.difficulty'),
        color: BarColors.difficulty,
        iconOnly: iconOnly,
        icon: Icons.signal_cellular_alt,
        // A wide window and the phone menu say "Difficulty: Auto"; the middle widths keep room for the other buttons with the word alone.
        label: (MediaQuery.sizeOf(context).width >= 1100 || webCompact(MediaQuery.sizeOf(context))) ? 'Difficulty: ${modeLabel(mode)}' : modeLabel(mode),
        onPressed: () async {
          final m = await showDialog<DifficultyMode>(
            context: context,
            builder: (ctx) => SimpleDialog(
              key: const Key('web.difficultyDialog'),
              title: const Text('Difficulty'),
              children: [
                RadioGroup<DifficultyMode>(
                  groupValue: mode,
                  onChanged: (v) => Navigator.of(ctx).pop(v),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final d in DifficultyMode.values)
                        RadioListTile<DifficultyMode>(
                          key: Key('web.difficulty.${d.name}'),
                          value: d,
                          title: Text(d == DifficultyMode.auto ? 'Auto select' : modeLabel(d)),
                          subtitle: Text(switch (d) {
                            DifficultyMode.auto => 'The game moves you up: easy first, then medium, then hard',
                            DifficultyMode.easy => 'Always easy questions',
                            DifficultyMode.medium => 'Always medium questions',
                            DifficultyMode.hard => 'Always hard questions',
                          }),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
          if (m != null) onPick(m);
        },
      );
}

/// The play flow picker next to the difficulty selector (owner, 22 Dec 2026): Practice (default), Revise, and, only on a
/// game that has one, the Timed test.
class FlowButton extends StatelessWidget {
  const FlowButton({super.key, required this.flow, required this.timedAvailable, required this.onPick});
  final PlayFlow flow;
  final bool timedAvailable;
  final ValueChanged<PlayFlow> onPick;

  static String label(PlayFlow f) => switch (f) {
        PlayFlow.practice => 'Practice',
        PlayFlow.revise => 'Revise',
        PlayFlow.timed => 'Timed test',
      };

  @override
  Widget build(BuildContext context) => BarButton(
        key: const Key('web.flow.button'),
        color: BarColors.flow,
        icon: flow == PlayFlow.timed ? Icons.timer_outlined : (flow == PlayFlow.revise ? Icons.replay : Icons.fitness_center),
        label: label(flow),
        onPressed: () async {
          final picked = await showDialog<PlayFlow>(
            context: context,
            builder: (ctx) => SimpleDialog(
              key: const Key('web.flow.dialog'),
              title: const Text('How to play'),
              children: [
                RadioGroup<PlayFlow>(
                  groupValue: flow,
                  onChanged: (v) => Navigator.of(ctx).pop(v),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final f in PlayFlow.values)
                        if (f != PlayFlow.timed || timedAvailable)
                          RadioListTile<PlayFlow>(
                            key: Key('web.flow.option.${f.name}'),
                            value: f,
                            title: Text(label(f)),
                            subtitle: Text(switch (f) {
                              PlayFlow.practice => 'New questions that move you on',
                              PlayFlow.revise => 'Questions from work you completed',
                              PlayFlow.timed => 'A test against the clock',
                            }),
                          ),
                    ],
                  ),
                ),
              ],
            ),
          );
          if (picked != null) onPick(picked);
        },
      );
}

/// How long an activity name stays readable when the bar is crowded.
const double kBarActivityMin = 160;

/// Which bar buttons stay when the window is too narrow for all: Game, Activity, Year, Practice, Rules, Lesson, Difficulty,
/// then the others. The rest go into the More menu.
BarItem barItem(Widget w) => switch (w) {
      CatalogGameMenu() || GameMenuButton() => BarItem(child: w, rank: 0),
      TopicButton() => BarItem(child: w, rank: 1, minWidth: kBarActivityMin),
      YearButton() => BarItem(child: w, rank: 2),
      FlowButton() => BarItem(child: w, rank: 3),
      BarButton(key: const Key('web.rules.button')) => BarItem(child: w, rank: 4),
      BarButton(key: const Key('web.bar.lesson'), :final dot) => BarItem(child: w, rank: 5, dot: dot),
      DifficultyButton() => BarItem(child: w, rank: 6),
      _ => BarItem(child: w, rank: 7),
    };
