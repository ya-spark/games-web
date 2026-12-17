// The controls of the thin top bar (W6): Year, Game, Topic, I know this and Learn. They are plain Material widgets so
// the Craft and Mind shells can both use them (the Mind shell shows only the Game menu). All state is passed in; the
// shells decide what a choice does.
import 'package:flutter/material.dart';

import 'web_catalog.dart';
import 'web_platform.dart';
import 'topic_art.dart';
import 'web_state_model.dart';

/// One colour per bar button, so each is easy to tell apart.
class BarColors {
  static const allGames = Color(0xFF455A64);
  static const game = Color(0xFF7B1FA2);
  static const year = Color(0xFF1565C0);
  static const topic = Color(0xFF00897B);
  static const known = Color(0xFF2E7D32);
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
  Widget build(BuildContext context) => Padding(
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
      onSelected: (v) {
        if (v is CatalogGame) onPick(v);
        if (v == 'learn') onLearn?.call();
      },
      itemBuilder: (_) => [
        if (onLearn != null)
          const PopupMenuItem<Object>(value: 'learn', child: ListTile(leading: Icon(Icons.menu_book_outlined), title: Text('Learn'), dense: true)),
        for (var i = 0; i < games.length; i++) ...[
          if (i == firstMind) const PopupMenuDivider(),
          PopupMenuItem<Object>(
            value: games[i],
            enabled: !(games[i].slug == currentSlug && games[i].gameId == currentGameId),
            child: ListTile(
              dense: true,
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
                    constraints: const BoxConstraints(maxWidth: 180),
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

/// Topic button: opens a sheet with the year's topics and their state. Tapping a topic opens it; the check button
/// starts the "prove it" check (or undoes `known`).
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
  });
  final List<TopicRef> topics;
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

  @override
  Widget build(BuildContext context) => BarButton(
        key: const Key('web.bar.topic'),
        color: BarColors.topic,
        onPressed: topics.isEmpty
            ? null
            : () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (ctx) => TopicSheet(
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
                  ),
                ),
        icon: Icons.list_alt,
        leading: current != null && TopicArt.has(current!.id) ? TopicArt(current!.id, size: 24) : null,
        label: label ?? current?.title ?? 'Topic',
      );
}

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
  });
  final List<TopicRef> topics;
  final WebState state;
  final TopicRef? current;
  final ValueChanged<TopicRef> onOpen;
  final ValueChanged<TopicRef> onToggleKnown;
  final Set<String> lessonKeys;
  final Set<String> updatedKeys;
  final ValueChanged<TopicRef>? onLesson;

  static String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.of(context).size.height * 0.75;
    String? subject;
    return SafeArea(
      child: SizedBox(
        height: height,
        child: ListView(
          key: const Key('web.topicSheet'),
          children: [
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
    );
  }

  Widget _row(BuildContext context, TopicRef t, int i) {
    final status = state.statusOf(t.key);
    final known = status == TopicStatus.known;
    return ListTile(
      key: Key('web.topic.${t.id}'),
      selected: t.key == current?.key,
      leading: TopicArt.has(t.id)
          ? Stack(clipBehavior: Clip.none, children: [
              TopicArt(t.id, size: 36),
              if (known) const Positioned(right: -4, bottom: -4, child: Icon(Icons.check_circle, size: 16, color: Color(0xFF2E7D32))),
            ])
          : Icon(known
              ? Icons.check_circle
              : status == TopicStatus.practising
                  ? Icons.timelapse
                  : Icons.radio_button_unchecked),
      title: Text(t.title),
      subtitle: Text(known
          ? 'You know this'
          : status == TopicStatus.practising
              ? 'Practising'
              : 'New'),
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
          TextButton(
            key: Key('web.known.${t.id}'),
            onPressed: () => onToggleKnown(t),
            child: Text(known ? 'Undo' : 'I know this'),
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
