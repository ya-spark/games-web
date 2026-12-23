// ignore_for_file: depend_on_referenced_packages
// Web product entry for the Craft learning games (Scout, Ranger, Champion). games-web copies this file
// into a checkout of the app at a pinned commit and builds it with `-t lib/web_product/main_web.dart`;
// the app repo is never changed. No coins, no shop, no purchases, no profiles: the built-in starter packs are all open
// and a round runs on an anonymous, empty progress (the app's own progress is not kept). What the web remembers is the
// small state in web_state.dart (year, topic status, last game), on this device only. build_game.sh merges the free
// packs of all three Craft apps into this build, so every game plays every year and topic (W6).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import '../core/config/app_config.dart';
import '../core/config/products.dart';
import '../core/services.dart';
import 'package:game_core/engine/engine.dart';
import '../ui/theme/app_theme.dart';
import '../ui/theme/color_themes.dart';
import '../ui/theme/design_loader.dart';
import '../ui/theme/design_scope.dart';
import '../ui/theme/design_tokens.dart';
import 'craft_shell.dart';
import 'lazy_packs.dart';
import 'web_link.dart';
import 'web_active.dart';
import 'web_catalog.dart' show applyShowFlag;
import 'web_platform.dart';
import 'web_state.dart';
import 'web_state_model.dart';
import 'web_theme.dart';

Future<void> main() async {
  keepAddressAsIs();
  applyShowFlag(Uri.base);
  WidgetsFlutterBinding.ensureInitialized();
  startActiveTime(); // the student report's active time (this device only)
  // The app's own progress is not kept on the web: every visit starts empty (see web_state.dart for what is).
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
  // Packs are read when needed (lazy_packs.dart): the index first, then the small table of the year the player starts in.
  // The shell asks for the one activity it opens; the rest of the year follows in the background.
  final lazy = LazyYearPacks(
    services.learning?.repository,
    readOffers: (y) => rootBundle.loadString('assets/content/offers_$y.json', cache: false),
  );
  final years = await lazy.loadYears();
  final link = WebLink.fromUri(Uri.base);
  final startYear = WebLinkLaunch.fromLink(link).year ?? loadWebState().year;
  if (startYear != null && years.contains(startYear)) {
    try {
      await lazy.prepareYear(startYear);
    } on Object {
      // the shell then shows the year with no topics; picking a year reads it again
    }
  }
  Topics? topics;
  try {
    topics = Topics.parse(await rootBundle.loadString('assets/content/topics.yaml'));
  } on Object {
    topics = null; // topics are then listed in id order
  }
  runApp(
    WebLearningApp(
      services: services,
      design: design,
      lazy: lazy,
      topics: topics,
      link: link,
    ),
  );
}

class WebLearningApp extends StatefulWidget {
  const WebLearningApp({
    super.key,
    required this.services,
    required this.design,
    required this.lazy,
    required this.topics,
    required this.link,
  });
  final Services services;
  final DesignBundle? design;

  /// The packs read so far (every item open: fullUnlock, on an empty progress) and the years the index lists.
  final LazyYearPacks lazy;
  final Topics? topics;
  final WebLink link;

  @override
  State<WebLearningApp> createState() => _WebLearningAppState();
}

class _WebLearningAppState extends State<WebLearningApp> {
  final WebState _ws = loadWebState();
  late final WebLinkLaunch _launch = WebLinkLaunch.fromLink(widget.link);
  int? _year;

  List<int> get _years => widget.lazy.years;

  @override
  void initState() {
    super.initState();
    // The address year wins for this view; otherwise the saved year. Only a choice made here is saved.
    final y = _launch.year ?? _ws.year;
    _year = y != null && _years.contains(y) ? y : null;
    _fillLater();
  }

  @override
  void dispose() {
    _fill?.cancel();
    super.dispose();
  }

  Timer? _fill;
  int _fillTries = 0;

  /// Reads the rest of the year on screen a little later, so the first activity and its game have the network and the
  /// page to themselves. A read that fails is tried again a few times; every topic can still be opened by itself.
  void _fillLater([Duration wait = const Duration(seconds: 2)]) {
    _fill?.cancel();
    final y = _year;
    if (y == null || widget.lazy.isLoaded(y)) return;
    _fill = Timer(wait, () async {
      try {
        await widget.lazy.ensureYear(y, gentle: true);
      } on Object {
        if (mounted && _year == y && ++_fillTries <= 3) _fillLater(Duration(seconds: 10 * _fillTries));
        return;
      }
      if (mounted) setState(() {});
    });
  }

  Future<void> _loadTopic(String key) async {
    final y = _year;
    if (y == null) return;
    await widget.lazy.ensureTopic(y, key);
    if (mounted) setState(() {});
  }

  Future<void> _loadYear() async {
    final y = _year;
    if (y == null) return;
    await widget.lazy.ensureYear(y);
    if (mounted) setState(() {});
  }

  /// Makes the year ready first (a year already read answers at once), then switches to it.
  Future<void> _setYear(int y) async {
    try {
      await widget.lazy.prepareYear(y);
    } on Object {
      // switch anyway: the shell shows the year with no topics and picking it again reads it again
    }
    if (!mounted) return;
    _ws.year = y;
    saveWebState(_ws);
    setState(() => _year = y);
    _fillTries = 0;
    _fillLater();
  }

  /// A game that plays nothing this year asks which other years it does play: read the rest, then show them.
  Future<void> _loadOtherYears() async {
    if (widget.lazy.allLoaded) return;
    try {
      await widget.lazy.ensureAll();
    } on Object {
      return;
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: webThemeChoice,
        builder: (context, choice, _) => _themed(context, choice),
      );

  Widget _themed(BuildContext context, String choice) {
    final cfg = widget.services.config;
    final design = widget.design;
    final year = _year;
    final mode = design?.app.resolveMode(DesignMode.study);
    // Classic keeps the build's own colours; the other themes replace them with the apps' tested colour sets.
    final colors = choice == 'classic'
        ? null
        : themePalette(ColorThemeSpec(choice, choice == 'dark' ? cfg.themeSeedColor : webThemes.firstWhere((t) => t.$1 == choice).$3.toARGB32(), dark: choice == 'dark'));
    final level = design?.app.levelForYear(year);
    final theme = design != null
        ? buildDesignTheme(
            app: design.app,
            shared: design.shared,
            mode: mode!,
            level: level,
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
      services: widget.services,
      child: MaterialApp(
        title: 'Active Mind Craft',
        debugShowCheckedModeBanner: false,
        theme: theme,
        builder: (context, child) => design == null
            ? child!
            : DesignScope(
                design: design,
                mode: mode!,
                level: level,
                colorOverrides: colors,
                child: child!,
              ),
        home: CraftShell(
          services: widget.services,
          packs: widget.lazy.packs,
          open: widget.lazy.open,
          loadOtherYears: _loadOtherYears,
          offers: year == null ? null : widget.lazy.offersOf(year),
          yearLoaded: year == null || widget.lazy.isLoaded(year) || widget.lazy.offersOf(year) == null,
          topicLoaded: year == null ? null : (key) => widget.lazy.hasTopic(year, key),
          loadTopic: _loadTopic,
          loadYear: _loadYear,
          topics: widget.topics,
          years: _years,
          year: year,
          onYear: _setYear,
          launch: _launch,
          state: _ws,
        ),
      ),
    );
  }
}
