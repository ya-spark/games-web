// ignore_for_file: depend_on_referenced_packages
// Web product entry for the Mind games (Ember, Presto). games-web copies this file into a checkout
// of the app at a pinned commit and builds it with `-t lib/web_product/main_web.dart`. The app repo
// is never changed. The app's own preferences are replaced by an in-memory store; there are no profiles, no coins,
// no shop and no purchases. Each game opens straight from the game list or the address, with the thin bar (Game menu,
// Rules) on top; the only things remembered are the web state of web_state.dart and the rules-seen flags.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import '../core/config/app_config.dart';
import '../core/config/products.dart';
import '../core/services.dart';
import 'package:game_core/engine/engine.dart';
import '../ui/game_registry.dart';
import '../ui/kit/ds_art.dart';
import '../ui/theme/app_theme.dart';
import '../ui/theme/color_themes.dart';
import '../ui/theme/design_loader.dart';
import '../ui/theme/design_scope.dart';
import '../ui/theme/design_tokens.dart';
import 'web_bar.dart';
import 'package:game_core/kit/kit.dart' show RoundFlowScope;
import 'web_catalog.dart';
import 'web_flow.dart';
import 'web_link.dart';
import 'web_active.dart';
import 'web_platform.dart';
import 'web_rules.dart';
import 'web_shell_layout.dart';
import 'web_state.dart';
import 'web_state_model.dart' show renamedGameIds;
import 'web_theme.dart';

Future<void> main() async {
  keepAddressAsIs();
  applyShowFlag(Uri.base);
  WidgetsFlutterBinding.ensureInitialized();
  startActiveTime(); // the student report's active time (this device only)
  // The app's own progress is not kept on the web: every visit starts empty.
  SharedPreferencesStorePlatform.instance = InMemorySharedPreferencesStore.empty();
  final config = AppConfig.fromYamlString(
    await rootBundle.loadString('app.config.yaml'),
  );
  final catalog = ProductCatalog.fromYamlString(
    await rootBundle.loadString('products.yaml'),
  );
  final services = await Services.create(config: config, catalog: catalog);
  final design = config.designId == null
      ? null
      : await DesignBundle.load(config.designId!);
  runApp(
    WebProductApp(
      services: services,
      design: design,
      games: appGames,
      link: WebLink.fromUri(Uri.base),
    ),
  );
}

class WebProductApp extends StatelessWidget {
  const WebProductApp({
    super.key,
    required this.services,
    required this.design,
    required this.games,
    required this.link,
  });
  final Services services;
  final DesignBundle? design;
  final MiniGameRegistry games;
  final WebLink link;

  /// `#/game/<id>` opens that game straight away (the catalog page links here); anything else shows the list.
  Widget _home() {
    if (link.kind == 'game') {
      for (final e in games.entries) {
        final g = e.game;
        if (g.id == link.at(1) && g.buildStandalone != null) return MindGameScreen(games: games, gameId: g.id);
      }
    }
    return WebPanelsLayout(child: GameList(title: 'Puzzle games', games: games));
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: webThemeChoice,
        builder: (context, choice, _) => _themed(context, choice),
      );

  Widget _themed(BuildContext context, String choice) {
    final cfg = services.config;
    final mode = design?.app.resolveMode(DesignMode.game);
    // Classic keeps the build's own colours; the other themes replace them with the apps' tested colour sets.
    final colors = choice == 'classic'
        ? null
        : themePalette(ColorThemeSpec(choice, choice == 'dark' ? cfg.themeSeedColor : webThemes.firstWhere((t) => t.$1 == choice).$3.toARGB32(), dark: choice == 'dark'));
    final theme = design != null
        ? buildDesignTheme(
            app: design!.app,
            shared: design!.shared,
            mode: mode!,
            level: null,
            colorOverrides: colors,
          )
        : ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(
              seedColor: choice == 'classic' || choice == 'dark' ? Color(cfg.themeSeedColor) : webThemes.firstWhere((t) => t.$1 == choice).$3,
              brightness: choice == 'dark' || (choice == 'classic' && cfg.themeDark) ? Brightness.dark : Brightness.light,
            ),
          );
    return ServicesScope(
      services: services,
      child: MaterialApp(
        title: 'Active Mind Craft',
        debugShowCheckedModeBanner: false,
        theme: theme,
        builder: (context, child) => design == null
            ? child!
            : DesignScope(
                design: design!,
                mode: mode!,
                level: null,
                colorOverrides: colors,
                child: child!,
              ),
        home: _home(),
      ),
    );
  }
}

/// The game list: one tile per game that can run on its own. Coin prices and locks are ignored,
/// everything on this page is free (the web product sells nothing). Only the games the homepage rule shows are listed
/// ([hiddenByCatalog]), so nothing is listed until the site's catalog is read.
class GameList extends StatefulWidget {
  const GameList({super.key, required this.title, required this.games});
  final String title;
  final MiniGameRegistry games;

  @override
  State<GameList> createState() => _GameListState();
}

class _GameListState extends State<GameList> {
  WebCatalog? _catalog;
  bool _read = false;

  @override
  void initState() {
    super.initState();
    loadWebCatalog().then((c) {
      if (mounted) {
        setState(() {
          _catalog = c;
          _read = true;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final games = widget.games;
    final shown = shownStates();
    final playable = [
      for (final e in games.entries)
        if (e.game.buildStandalone != null && !hiddenByCatalog(_catalog, e.game.id, show: shown, kind: 'mind')) e.game,
    ];
    if (playable.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: Center(
          child: !_read
              ? const CircularProgressIndicator()
              : Column(
                  key: const Key('web.gameList.empty'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('New games are on their way.'),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: () => navigateTo('/go/'), child: const Text('All games')),
                  ],
                ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: GridView.count(
        key: const Key('web.gameList'),
        padding: const EdgeInsets.all(16),
        crossAxisCount: 2,
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
        children: [
          for (final g in playable)
            InkWell(
              key: Key('web.game.${g.id}'),
              borderRadius: BorderRadius.circular(24),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(body: MindGameScreen(games: games, gameId: g.id)),
                ),
              ),
              child: Semantics(
                label: 'Play ${g.title}',
                button: true,
                excludeSemantics: true,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Expanded(child: DsGameArt(g.id)),
                    const SizedBox(height: 8),
                    Text(g.title, style: Theme.of(context).textTheme.titleMedium),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One Mind game under the thin bar. The Game menu switches to another game of this build in place (and keeps the
/// address in step); a game of another build, or Learn, opens that build's page.
class MindGameScreen extends StatefulWidget {
  const MindGameScreen({super.key, required this.games, required this.gameId});
  final MiniGameRegistry games;
  final String gameId;

  @override
  State<MindGameScreen> createState() => _MindGameScreenState();
}

class _MindGameScreenState extends State<MindGameScreen> {
  late String _id = widget.gameId;
  final String _slug = currentWebSlug();

  WebRoundFlow? _flow;
  String? _flowId;

  /// The results flow (B-20 point 5): Next game for the child's year and the stars. The puzzles restart themselves.
  WebRoundFlow _flowFor() {
    if (_flow != null && _flowId == _id) return _flow!;
    _flow?.dispose();
    _flowId = _id;
    return _flow = WebRoundFlow(
      currentGameId: _id,
      year: () => loadWebState().year,
      onOpen: (c) {
        MiniGame? here;
        for (final e in widget.games.entries) {
          if ((e.game.id == c.gameId || (renamedGameIds[c.gameId] ?? c.gameId) == e.game.id) && e.game.buildStandalone != null) here = e.game;
        }
        if (here != null && mounted) {
          replaceHash('#/game/${here.id}');
          setState(() => _id = here!.id);
        } else {
          navigateTo(webGameUrl(c));
        }
      },
    );
  }

  MiniGame? get _game {
    for (final e in widget.games.entries) {
      if (e.game.id == _id && e.game.buildStandalone != null) return e.game;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final g = _game;
    if (g == null) return const SizedBox.shrink();
    final from = ServicesScope.of(context).config.displayName;
    return RulesGate(
      key: ValueKey('gate.$_id'),
      gameId: _id,
      title: g.title,
      actions: [
        CatalogGameMenu(
          currentSlug: _slug,
          currentGameId: _id,
          currentTitle: g.title,
          year: loadWebState().year,
          fallback: [
            for (final e in widget.games.entries)
              if (e.game.buildStandalone != null)
                CatalogGame(slug: _slug, gameId: e.game.id, title: e.game.title, from: from, kind: 'mind'),
          ],
          onPickHere: (c) {
            replaceHash('#/game/${c.gameId}');
            setState(() => _id = c.gameId);
          },
        ),
      ],
      // The Builder gives the game's own context: its score reaches the shared chip and panel (W7).
      child: Builder(
        builder: (scoreCtx) => RoundFlowScope(
          flow: _flowFor(),
          child: ScoreRoundReset(
            child: g.buildStandalone!((score) {
              if (scoreCtx.mounted) reportFinalScore(scoreCtx, score);
            }) as Widget,
          ),
        ),
      ),
    );
  }
}
