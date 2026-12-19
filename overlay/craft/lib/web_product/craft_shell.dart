// ignore_for_file: depend_on_referenced_packages
// The Craft web home (W6): the thin bar over the game, with year, game and topic switching, "I know this" and Learn.
// Kept apart from main_web.dart (which needs the browser) so it can be tested on the Dart VM.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../core/services.dart';
import 'package:game_core/engine/engine.dart';
import 'package:game_core/kit/kit.dart' show RoundFlowScope;
import 'package:game_core/kit/kit.dart' show LessonScreen, TopicLessonPage;
import '../ui/game_registry.dart';
import '../ui/kit/ds_art.dart';
import '../ui/quick_quiz_screen.dart';
import 'web_bar.dart';
import 'web_catalog.dart';
import 'web_flow.dart';
import 'web_link.dart';
import 'web_platform.dart';
import 'web_progress_view.dart' show provedKey;
import 'web_rules.dart';
import 'web_shell_layout.dart' show ScoreRoundReset, reportFinalScore;
import 'web_state.dart';
import 'topic_art.dart';
import 'web_state_model.dart';

/// What the address asks for. `#/learn` with optional subject, year and topic is Learn (the Quick quiz now),
/// `#/play/<game>` with the same optional parts a minigame; the topic may be `all` (a mixed round). Missing parts
/// come from the saved state.
class WebLinkLaunch {
  const WebLinkLaunch({this.gameId, this.subject, this.year, this.topic, this.lesson = false, this.topicPage = false});

  /// `#/topic/<subject>/<year>/<topic>`: the topic page, with "Read the lesson" and "Start the questions".
  final bool topicPage;

  /// `#/lesson/<subject>/<year>/<topic>`: the topic's lesson is shown (and the quiz of the topic sits under it).
  final bool lesson;

  /// Nothing asked for: the saved state decides.
  static const WebLinkLaunch none = WebLinkLaunch();
  final String? gameId;
  final String? subject;
  final int? year;
  final String? topic;

  factory WebLinkLaunch.fromLink(WebLink l) {
    if (l.kind != 'learn' && l.kind != 'play' && l.kind != 'lesson' && l.kind != 'topic') return WebLinkLaunch.none;
    final o = l.kind == 'play' ? 1 : 0;
    return WebLinkLaunch(
      lesson: l.kind == 'lesson',
      topicPage: l.kind == 'topic',
      gameId: l.kind == 'play' ? l.at(1) : null,
      subject: l.at(1 + o),
      year: int.tryParse(l.at(2 + o) ?? ''),
      topic: l.at(3 + o),
    );
  }
}

/// One round on screen: the game, its session and the topic it plays (null topic = a mixed round of [mixed]).
class _Round {
  _Round(this.game, this.session, this.topic, this.mixed, this.epoch);
  final MiniGame game;
  final QuizSession session;
  final TopicRef? topic;
  final String? mixed;
  final int epoch;
}

enum _Screen { playing, needYear, allDone, ended, empty, unsupported, topicPage }

/// A topic's lesson on screen over the quiz area: [first] is the automatic first visit (Skip and finishing are
/// remembered); otherwise it was opened with the bar's Lesson button and closing it changes nothing.
class _LessonView {
  const _LessonView(this.lesson, this.topic, {required this.first, this.fromTopic = false});
  final Lesson lesson;
  final TopicRef topic;
  final bool first;

  /// Opened from the topic page: finishing is remembered and starts the questions.
  final bool fromTopic;
}

/// A game that has no questions for the chosen topic, and the games that do (proposed instead; never the Quick quiz).
class _Unsupported {
  const _Unsupported(this.game, this.topic, this.mixed, this.alternatives,
      [this.playable = const <TopicRef>[], this.otherYears = const <(int, TopicRef)>[]]);

  /// When the game plays no topic this year: each other year it does play, with the first topic it can run there.
  final List<(int, TopicRef)> otherYears;

  /// The topics of the same year this game can run (teaching order, Maths then English).
  final List<TopicRef> playable;
  final MiniGame game;
  final TopicRef? topic;
  final String? mixed;
  final List<MiniGame> alternatives;
}

/// The whole web home of a Craft build: the thin bar (year, game, topic, I know this, Learn, rules) over the game.
class CraftShell extends StatefulWidget {
  const CraftShell({
    super.key,
    required this.services,
    required this.packs,
    required this.open,
    required this.topics,
    required this.years,
    required this.year,
    required this.onYear,
    required this.launch,
    required this.state,
    this.lessonFor,
    this.loadOtherYears,
  });

  /// Reads the packs of the years not read yet (they load per year); the owner then passes the longer lists. Null: all
  /// years are already here (tests).
  final Future<void> Function()? loadOtherYears;

  /// Finds the lesson of a topic. Null: read through the content index (`services.learning`). Tests pass their own.
  final Future<Lesson?> Function(TopicRef topic)? lessonFor;
  final Services services;
  final List<LoadedPack> packs;
  final List<PoolItem> open;
  final Topics? topics;
  final List<int> years;
  final int? year;
  final ValueChanged<int> onYear;
  final WebLinkLaunch launch;
  final WebState state;

  @override
  State<CraftShell> createState() => _CraftShellState();
}

class _CraftShellState extends State<CraftShell> {
  static const _quiz = 'quick_quiz';
  final String _slug = currentWebSlug();
  _Screen _screen = _Screen.playing;
  _Round? _round;
  _Unsupported? _unsupported;
  String _gameId = _quiz;
  int _epoch = 0;
  String? _message;

  /// Lessons found so far by topic key (null: the topic has none), and the one on screen.
  final Map<String, Lesson?> _lessons = {};
  _LessonView? _lessonView;

  /// The topic whose topic page is on screen (`_Screen.topicPage`).
  TopicRef? _topicPageOf;

  /// The round that just ended had under 60 percent right (and the topic has a lesson): offer it again.
  bool _readAgain = false;

  /// Set by a year button on the unsupported screen: when the saved year changes, open this game on this topic
  /// (the first one the game can play in that year) instead of the default topic.
  (String, TopicRef)? _afterYear;

  @override
  void initState() {
    super.initState();
    final l = widget.launch;
    _gameId = l.gameId ?? _quiz;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final topics = widget.year == null ? const <TopicRef>[] : _topicsOf(widget.year!);
      TopicRef? t;
      String? mixed;
      if (l.topic == 'all' && l.subject != null) {
        mixed = l.subject;
      } else if (l.topic != null && l.subject != null) {
        t = _find(topics, l.subject!, l.topic!);
      }
      if (l.lesson && t != null) {
        _openLesson(t, first: false, thenQuiz: true);
        return;
      }
      if (l.topicPage && t != null) {
        _showTopicPage(t);
        return;
      }
      _begin(_gameId, topic: t, mixed: mixed);
    });
    _prefetchLessons();
  }

  @override
  void didUpdateWidget(CraftShell old) {
    super.didUpdateWidget(old);
    final u = _unsupported;
    if (!identical(old.open, widget.open) && old.year == widget.year && _screen == _Screen.unsupported && u != null && u.playable.isEmpty) {
      _begin(_gameId, topic: u.topic, mixed: u.mixed, lessonChecked: true); // more years were read: list the ones that play it
      return;
    }
    if (old.year != widget.year) {
      _prefetchLessons();
      final after = _afterYear;
      _afterYear = null;
      if (after != null && after.$2.year == widget.year) {
        _begin(after.$1, topic: after.$2);
      } else {
        _begin(_gameId);
      }
    }
  }

  TopicRef? _find(List<TopicRef> topics, String subject, String id) {
    for (final t in topics) {
      if (t.subject == subject && t.id == id) return t;
    }
    return null;
  }

  /// The topics of [year]: Maths then English (then any other subject), each in the teaching order of topics.yaml.
  List<TopicRef> _topicsOf(int year) {
    final subjects = {for (final p in widget.open) p.subject}.toList()
      ..sort((a, b) {
        int rank(String s) => s == 'maths' ? 0 : (s == 'english' ? 1 : 2);
        final r = rank(a).compareTo(rank(b));
        return r != 0 ? r : a.compareTo(b);
      });
    final out = <TopicRef>[];
    for (final subject in subjects) {
      final ids = {
        for (final p in widget.open)
          if (p.subject == subject && p.year == year) p.topic,
      };
      final order = widget.topics?.orderFor(subject, year) ?? const <String>[];
      final listed = [...order.where(ids.contains), ...(ids.toList()..sort()).where((t) => !order.contains(t))];
      for (final id in listed) {
        out.add(TopicRef(subject, year, id, widget.topics?.displayName(subject, year, id) ?? _pretty(id)));
      }
    }
    return out;
  }

  final Map<String, List<TopicRef>> _gameTopicsCache = {};

  /// The topics of [year] that [gameId] can play (enough questions of its kinds: the same `minPool` rule a round
  /// uses), in teaching order. Learn (the Quick quiz) plays every topic. B-13: lists and "next topic" use this, so
  /// no topic is offered that would open an empty game.
  List<TopicRef> _gameTopics(String gameId, int year) {
    final all = _topicsOf(year);
    final game = _gameFor(gameId);
    if (game.id == quickQuizGame.id) return all;
    return _gameTopicsCache.putIfAbsent('${game.id}/$year', () {
      final counts = <String, int>{};
      for (final p in widget.open) {
        if (p.year == year && game.canPlay(p)) {
          final k = '${p.subject}/$year/${p.topic}';
          counts[k] = (counts[k] ?? 0) + 1;
        }
      }
      return [for (final t in all) if ((counts[t.key] ?? 0) >= game.minPool) t];
    });
  }

  String _subjectLabel(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  /// A topic id that topics.yaml does not name, shown as words: comparing_size -> Comparing size.
  String _pretty(String id) {
    final s = id.replaceAll('_', ' ');
    return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
  }

  /// Coin-locked games are not played on the web, except the ones the owner unlocked (Tug of war, 2026-12-16).
  static const _webUnlocked = {'tug_of_war'};
  static bool _webPlayable(MiniGame g) => g.access != GameAccess.coins || _webUnlocked.contains(g.id);

  /// The free minigame with this id, or the Quick quiz. A coin-locked game is never played on the web (see above).
  MiniGame _gameFor(String? id) {
    if (id == null || id == quickQuizGame.id) return quickQuizGame;
    for (final e in appGames.entries) {
      if (e.game.id == id && _webPlayable(e.game)) return e.game;
    }
    return quickQuizGame;
  }

  QuizSession? _session(MiniGame game, String subject, int year, String? topic, {int? count, int? minPool}) =>
      QuizSession.start(
        open: widget.open,
        progress: const ChildProgress(),
        packs: widget.packs,
        rewardsConfig: const RewardsConfig(weeklyCapPerChild: 0),
        subject: subject,
        year: year,
        today: 0,
        random: Random(),
        types: game.itemTypes,
        // The game's own limits (size class, value range, letter count): without them a round could start with
        // items the game then drops, an empty "0 of 0" round (B-13).
        accepts: game.id == quickQuizGame.id ? null : game.canPlay,
        topic: topic,
        count: count ?? 10,
        minPool: minPool ?? (game.id == quickQuizGame.id ? 1 : game.minPool),
        gameId: game.id,
      );

  /// The lesson of a topic (read through the content index like its questions), cached. Null: none, hidden or unreadable.
  Future<Lesson?> _lessonFor(TopicRef t) async {
    if (_lessons.containsKey(t.key)) return _lessons[t.key];
    Lesson? found;
    try {
      if (widget.lessonFor != null) {
        return _lessons[t.key] = await widget.lessonFor!(t);
      }
      final repo = widget.services.learning?.repository;
      if (repo != null) {
        for (final e in await repo.builtIn.listPacks()) {
          if (e.subject == t.subject && e.year == t.year && e.topic == t.id && !e.isExtra && e.lesson != null) {
            found = await repo.lessonFor(e.id);
            break;
          }
        }
      }
    } on Object {
      found = null;
    }
    return _lessons[t.key] = found;
  }

  /// Shows the lesson of [t] over the quiz area. [thenQuiz]: opened by a `#/lesson/...` link, so the quiz of the topic
  /// starts underneath it.
  Future<void> _openLesson(TopicRef t, {required bool first, bool thenQuiz = false, bool fromTopic = false}) async {
    final lesson = await _lessonFor(t);
    if (!mounted) return;
    if (lesson == null) {
      _begin(_quiz, topic: t, lessonChecked: true);
      return;
    }
    if (thenQuiz) _begin(_quiz, topic: t, lessonChecked: true);
    // A link to a lesson the child has not read yet counts as the first visit (Skip and finishing are remembered).
    final firstVisit = !fromTopic && (first || (widget.state.lessons[t.key]?.opensFirst ?? true));
    setState(() => _lessonView = _LessonView(lesson, t, first: firstVisit, fromTopic: fromTopic));
    replaceHash('#/lesson/${t.subject}/${t.year}/${t.id}');
  }

  /// Closes the lesson. First visit: remember Skip or finishing, then start the questions. Opened by the Lesson button:
  /// nothing is saved and the quiz is as it was.
  void _closeLesson(_LessonView v, {required bool finished}) {
    if (v.fromTopic) {
      // Opened from the topic page: reading to the end is remembered (it clears the "Lesson updated" dot) and the
      // questions start; Skip starts them too.
      final mark = widget.state.lessons.putIfAbsent(v.topic.key, LessonMark.new);
      if (finished) {
        mark.seen = v.lesson.version;
      } else if (mark.opensFirst) {
        mark.skipped = true;
      }
      saveWebState(widget.state);
      setState(() => _lessonView = null);
      _begin(_quiz, topic: v.topic, lessonChecked: true, count: finished ? v.lesson.tryCount : null);
      return;
    }
    if (v.first) {
      final mark = widget.state.lessons.putIfAbsent(v.topic.key, LessonMark.new);
      if (finished) {
        mark.seen = v.lesson.version;
      } else {
        mark.skipped = true;
      }
      saveWebState(widget.state);
      setState(() => _lessonView = null);
      // The lesson's last card said how many questions to ask first.
      _begin(_quiz, topic: v.topic, lessonChecked: true, count: finished ? v.lesson.tryCount : null);
    } else {
      setState(() => _lessonView = null);
      replaceHash('#/learn/${v.topic.subject}/${v.topic.year}/${v.topic.id}');
    }
  }

  /// Reads the lesson of every topic of the year (a few small files) so the topic list can mark the ones that have a
  /// lesson and the ones whose lesson changed since it was read.
  Future<void> _prefetchLessons() async {
    final year = widget.year;
    if (year == null) return;
    if (widget.lessonFor == null && widget.services.learning == null) return;
    for (final t in _topicsOf(year)) {
      await _lessonFor(t);
      if (!mounted) return;
    }
    if (mounted) setState(() {});
  }

  Set<String> get _lessonKeys => {
        for (final e in _lessons.entries)
          if (e.value != null) e.key,
      };

  Set<String> get _updatedKeys => {
        for (final e in _lessons.entries)
          if (e.value != null && (widget.state.lessons[e.key]?.updatedFor(e.value!.version) ?? false)) e.key,
      };

  /// The topic page: the lesson and the questions as two clear choices. A topic with no lesson opens the quiz.
  Future<void> _showTopicPage(TopicRef t) async {
    final lesson = await _lessonFor(t);
    if (!mounted) return;
    if (lesson == null) {
      _begin(_quiz, topic: t, lessonChecked: true);
      return;
    }
    setState(() {
      _lessonView = null;
      _topicPageOf = t;
      _screen = _Screen.topicPage;
    });
    replaceHash('#/topic/${t.subject}/${t.year}/${t.id}');
  }

  /// Starts a round of [gameId]. With no [topic] the default is used (the last topic of this game, else the first
  /// topic of the year that is not known).
  void _begin(String gameId, {TopicRef? topic, String? mixed, bool lessonChecked = false, int? count}) {
    final year = widget.year;
    if (year == null) {
      setState(() => _screen = _Screen.needYear);
      return;
    }
    // A topic with a lesson opens it first (once, with a visible Skip) before its questions; no lesson: nothing changes.
    if (!lessonChecked && gameId == _quiz && mixed == null && (widget.lessonFor != null || widget.services.learning != null)) {
      final first = topic ?? defaultTopic(_gameTopics(gameId, year), widget.state, game: gameId);
      if (first != null) {
        void decide(Lesson? lesson) {
          if (!mounted) return;
          final mark = widget.state.lessons[first.key];
          if (lesson != null && (mark == null || mark.opensFirst)) {
            _openLesson(first, first: true);
          } else {
            _begin(gameId, topic: topic, mixed: mixed, lessonChecked: true);
          }
        }

        if (_lessons.containsKey(first.key)) {
          decide(_lessons[first.key]);
        } else {
          _lessonFor(first).then(decide);
        }
        return;
      }
    }
    _lessonView = null;
    final topics = _topicsOf(year);
    if (topics.isEmpty) {
      setState(() {
        _gameId = gameId;
        _screen = _Screen.empty;
        _message = 'There are no topics for ${yearLabel(year)} yet.';
      });
      return;
    }
    var t = topic;
    if (t == null && mixed == null) {
      final own = _gameTopics(gameId, year);
      // A game with no playable topic this year keeps the plain list: the no-questions screen then explains it.
      t = defaultTopic(own.isEmpty ? topics : own, widget.state, game: gameId);
      if (t == null) {
        setState(() {
          _gameId = gameId;
          _screen = _Screen.allDone;
        });
        return;
      }
    }
    var game = _gameFor(gameId);
    final subject = t?.subject ?? mixed!;
    var session = _session(game, subject, year, t?.id, count: count);
    if (session == null && game.id != quickQuizGame.id) {
      // No Quick quiz here: propose the games that can run this topic instead.
      final alts = <MiniGame>[
        for (final e in appGames.entries)
          if (_webPlayable(e.game) &&
              e.game.id != quickQuizGame.id &&
              e.game.id != game.id &&
              e.modes?.contains(MiniGameMode.game) != false &&
              _session(e.game, subject, year, t?.id) != null)
            e.game,
      ];
      // And the topics of this year the game does play: the same check, applied per topic.
      final playable = [
        for (final o in topics)
          if (o.key != t?.key && _session(game, o.subject, year, o.id) != null) o,
      ];
      // None this year: the other years it does play, each with the first topic it can run there (same check).
      final otherYears = <(int, TopicRef)>[];
      if (playable.isEmpty) {
        widget.loadOtherYears?.call(); // when more years arrive, didUpdateWidget runs this again
        for (final y in [...widget.years]..sort()) {
          if (y == year) continue;
          for (final o in _topicsOf(y)) {
            if (_session(game, o.subject, y, o.id) != null) {
              otherYears.add((y, o));
              break;
            }
          }
        }
      }
      setState(() {
        _gameId = gameId;
        _screen = _Screen.unsupported;
        _unsupported = _Unsupported(game, t, mixed, alts, playable, otherYears);
      });
      return;
    }
    if (session == null) {
      setState(() {
        _gameId = gameId;
        _screen = _Screen.empty;
        _message = 'There are no questions for this topic yet. Try another topic.';
      });
      return;
    }
    if (t != null) {
      widget.state.played(game.id, t.key);
      saveWebState(widget.state);
    }
    final id = t?.id ?? 'all';
    replaceHash(game.id == quickQuizGame.id ? '#/learn/$subject/$year/$id' : '#/play/${game.id}/$subject/$year/$id');
    setState(() {
      _gameId = game.id;
      _screen = _Screen.playing;
      _round = _Round(game, session, t, mixed, ++_epoch);
    });
  }

  TopicRef? get _current =>
      _screen == _Screen.unsupported
          ? _unsupported?.topic
          : _screen == _Screen.topicPage
              ? _topicPageOf
              : (_round?.topic ?? (_lessonView?.first == true ? _lessonView?.topic : null));

  void _toggleKnown(TopicRef t) {
    final s = widget.state;
    if (s.statusOf(t.key) == TopicStatus.known) {
      s.setStatus(t.key, TopicStatus.practising);
      saveWebState(s);
      setState(() {});
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text('${t.title} is back to practising.')),
      );
      return;
    }
    _proveIt(t);
  }

  /// "I know this": five questions from the topic; four or more right marks it known and moves to the next topic.
  Future<void> _proveIt(TopicRef t) async {
    final year = widget.year;
    if (year == null) return;
    final session = _session(quickQuizGame, t.subject, year, t.id, count: 5, minPool: 3);
    final nav = Navigator.of(context);
    if (session == null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Mark as known?'),
          content: Text('There are too few questions on ${t.title} for a check.'),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Not now')),
            FilledButton(key: const Key('web.known.confirm'), onPressed: () => Navigator.of(ctx).pop(true), child: const Text('I know this')),
          ],
        ),
      );
      if (ok == true) _finishProve(t, true);
      return;
    }
    final ready = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('web.prove.intro'),
        title: Text('Show you know ${t.title}'),
        content: Text('Answer ${session.items.length} questions. Get ${session.items.length - 1} or more right and this topic is marked as known.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Not now')),
          FilledButton(key: const Key('web.prove.start'), onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Start')),
        ],
      ),
    );
    if (ready != true || !mounted) return;
    final report = await nav.push<SessionReport>(
      MaterialPageRoute<SessionReport>(
        builder: (routeCtx) => Scaffold(
          body: SafeArea(
            child: quickQuizGame.build(
              MiniGameContext(
                session: session,
                mode: MiniGameMode.study,
                onAnswered: (r, s) {},
                onExit: () {
                  if (routeCtx.mounted) Navigator.of(routeCtx).pop(session.report);
                },
              ),
            ) as Widget,
          ),
        ),
      ),
    );
    if (!mounted) return;
    final asked = session.items.length;
    final right = report?.correct ?? 0;
    final passed = report != null && report.answered >= asked && provedIt(right, asked);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: Key(passed ? 'web.prove.passed' : 'web.prove.failed'),
        title: Text(passed ? 'You know this' : 'Not yet'),
        content: Text(passed
            ? '$right of $asked right. ${t.title} is marked as known.'
            : 'You got $right of $asked. Keep practising ${t.title} and try again when you are ready.'),
        actions: [FilledButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK'))],
      ),
    );
    if (mounted) _finishProve(t, passed);
  }

  void _finishProve(TopicRef t, bool passed) {
    final s = widget.state;
    if (passed) storageSet(provedKey, '1'); // the "Proved it" achievement (W7)
    s.setStatus(t.key, passed ? TopicStatus.known : TopicStatus.practising);
    saveWebState(s);
    if (!passed) {
      setState(() {});
      return;
    }
    final topics = _gameTopics(_gameId, t.year);
    final next = nextTopic(topics, t.key, s);
    if (_current?.key == t.key || _round == null) {
      next == null ? setState(() => _screen = _Screen.allDone) : _begin(_gameId, topic: next);
    } else {
      setState(() {});
    }
  }

  List<Widget> _actions() {
    final year = widget.year;
    final topics = year == null ? const <TopicRef>[] : _gameTopics(_gameId, year);
    final cur = _current;
    final known = cur != null && widget.state.statusOf(cur.key) == TopicStatus.known;
    final fallback = [
      for (final e in appGames.entries)
        if (_webPlayable(e.game) && e.game.id != quickQuizGame.id && e.modes?.contains(MiniGameMode.game) != false)
          CatalogGame(slug: _slug, gameId: e.game.id, title: e.game.title, from: widget.services.config.displayName, kind: 'craft'),
    ];
    return [
      CatalogGameMenu(
        currentSlug: _slug,
        currentGameId: _gameId,
        currentTitle: _gameId == _quiz ? 'Learn' : _gameFor(_gameId).title,
        fallback: fallback,
        year: year,
        topic: cur == null ? null : (subject: cur.subject, year: cur.year, topic: cur.id),
        onPickHere: (g) => _begin(g.gameId, topic: cur, mixed: _round?.mixed),
        onLearnHere: () => _begin(_quiz, topic: cur, mixed: _round?.mixed),
      ),
      YearButton(year: year, years: widget.years, onPick: widget.onYear),
      if (topics.isNotEmpty)
        TopicButton(
          topics: topics,
          state: widget.state,
          current: cur,
          label: cur?.title ?? (_round?.mixed != null ? 'All topics' : 'Topic'),
          onOpen: (t) => _begin(_gameId, topic: t),
          onToggleKnown: _toggleKnown,
          lessonKeys: _lessonKeys,
          updatedKeys: _updatedKeys,
          onLesson: _showTopicPage,
        ),
      if (cur != null && _gameId == _quiz && _lessons[cur.key] != null)
        BarButton(
          key: const Key('web.bar.lesson'),
          color: BarColors.learn,
          onPressed: () => _openLesson(cur, first: false),
          icon: Icons.auto_stories_outlined,
          dot: _updatedKeys.contains(cur.key),
          label: 'Lesson',
        ),
      if (cur != null)
        BarButton(
          key: const Key('web.bar.known'),
          color: BarColors.known,
          onPressed: () => _toggleKnown(cur),
          icon: known ? Icons.check_circle : Icons.check_circle_outline,
          label: known ? 'Known (undo)' : 'I know this',
        ),
      BarButton(
        key: const Key('web.bar.learn'),
        color: BarColors.learn,
        onPressed: () => _begin(_quiz, topic: cur, mixed: _round?.mixed),
        icon: Icons.menu_book_outlined,
        label: 'Learn',
      ),
    ];
  }

  Widget _body() {
    final year = widget.year;
    switch (_screen) {
      case _Screen.needYear:
        return _Centered(
          title: 'Which year are you in?',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (final y in widget.years)
                ChoiceChip(
                  key: Key('web.year.$y'),
                  label: Text(yearLabel(y)),
                  selected: false,
                  onSelected: (_) => widget.onYear(y),
                ),
            ],
          ),
        );
      case _Screen.allDone:
        final next = [for (final y in widget.years) if (year != null && y > year) y];
        return _Centered(
          title: 'All done in ${year == null ? 'this year' : yearLabel(year)}',
          text: 'You know every topic. Pick any topic to revisit it${next.isEmpty ? '.' : ', or move on.'}',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              if (next.isNotEmpty)
                FilledButton(
                  key: const Key('web.nextYear'),
                  onPressed: () => widget.onYear(next.first),
                  child: Text('Go to ${yearLabel(next.first)}'),
                ),
              OutlinedButton(
                key: const Key('web.revisit'),
                onPressed: () {
                  final topics = year == null ? const <TopicRef>[] : _gameTopics(_gameId, year);
                  if (topics.isNotEmpty) _begin(_gameId, topic: topics.first);
                },
                child: const Text('Start the year again'),
              ),
            ],
          ),
        );
      case _Screen.topicPage:
        final t = _topicPageOf;
        final lesson = t == null ? null : _lessons[t.key];
        if (t == null || lesson == null) return const Center(child: CircularProgressIndicator());
        final mark = widget.state.lessons[t.key];
        return TopicLessonPage(
          key: ValueKey('topic.${t.key}'),
          title: t.title,
          lesson: lesson,
          seen: !(mark?.opensFirst ?? true),
          updated: mark?.updatedFor(lesson.version) ?? false,
          onRead: () => _openLesson(t, first: false, fromTopic: true),
          onStart: () => _begin(_quiz, topic: t, lessonChecked: true),
        );
      case _Screen.unsupported:
        return _unsupportedBody(_unsupported!, year);
      case _Screen.empty:
        return _Centered(title: 'Nothing to play here yet', text: _message);
      case _Screen.ended:
        final cur = _current;
        final topics = year == null ? const <TopicRef>[] : _gameTopics(_gameId, year);
        final known = cur != null && widget.state.statusOf(cur.key) == TopicStatus.known;
        return _Centered(
          title: 'Round finished',
          text: cur == null ? 'Nice work.' : 'Nice work on ${cur.title}.',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              FilledButton(
                key: const Key('web.again'),
                onPressed: () => _begin(_gameId, topic: cur, mixed: _round?.mixed),
                child: const Text('Play again'),
              ),
              if (cur != null && _readAgain && _lessons[cur.key] != null)
                FilledButton.tonal(
                  key: const Key('quiz.readAgain'),
                  onPressed: () => _openLesson(cur, first: false),
                  child: const Text('Read the lesson again'),
                ),
              if (cur != null && !known)
                OutlinedButton(key: const Key('web.endKnown'), onPressed: () => _proveIt(cur), child: const Text('I know this')),
              if (cur != null)
                OutlinedButton(
                  key: const Key('web.nextTopic'),
                  onPressed: () {
                    final n = nextTopic(topics, cur.key, widget.state);
                    n == null ? setState(() => _screen = _Screen.allDone) : _begin(_gameId, topic: n);
                  },
                  child: const Text('Next topic'),
                ),
            ],
          ),
        );
      case _Screen.playing:
        final r = _round;
        if (r == null) return const Center(child: CircularProgressIndicator());
        final isQuiz = r.game.id == quickQuizGame.id;
        return Column(
          children: [
            Expanded(
              child: KeyedSubtree(
                key: ValueKey('round.${r.epoch}'),
                // The Builder gives the game's own context: its score reaches the shared chip (W7).
                child: Builder(
                  builder: (scoreCtx) => RoundFlowScope(
                    flow: _flowFor(r),
                    child: ScoreRoundReset(
                    child: r.game.build(
                      MiniGameContext(
                        session: r.session,
                        mode: isQuiz ? MiniGameMode.study : MiniGameMode.game,
                        onAnswered: (res, sess) {},
                        // After a round with under 60 percent right the quiz summary offers the lesson again.
                        onOpenLesson: (isQuiz && r.topic != null && _lessons[r.topic!.key] != null)
                            ? () => _openLesson(r.topic!, first: false)
                            : null,
                        onScore: (score) {
                          if (scoreCtx.mounted) reportFinalScore(scoreCtx, score);
                        },
                        onExit: () {
                          if (mounted && _round?.epoch == r.epoch) {
                            final rep = r.session.report;
                            // Under 60 percent right on a topic with a lesson: the round-finished page offers it again.
                            _readAgain = isQuiz &&
                                r.topic != null &&
                                _lessons[r.topic!.key] != null &&
                                rep.answered > 0 &&
                                rep.correct / rep.answered < 0.6;
                            setState(() => _screen = _Screen.ended);
                          }
                        },
                      ),
                    ) as Widget,
                  ),
                  ),
                ),
              ),
            ),
          ],
        );
    }
  }

  WebRoundFlow? _flow;
  int _flowEpoch = -1;

  /// The results flow of the round on screen (B-20 point 5): Next game for the child's year, Play again, the stars.
  WebRoundFlow _flowFor(_Round r) {
    if (_flow != null && _flowEpoch == r.epoch) return _flow!;
    _flow?.dispose();
    _flowEpoch = r.epoch;
    return _flow = WebRoundFlow(
      currentGameId: r.game.id,
      year: () => widget.year,
      onAgain: () {
        if (mounted && _round?.epoch == r.epoch) _begin(r.game.id, topic: r.topic, mixed: r.mixed);
      },
      onOpen: (g) {
        if (g.isCraft && _gameFor(g.gameId).id == g.gameId && g.gameId != _quiz) {
          _begin(g.gameId, topic: r.topic, mixed: r.mixed);
        } else {
          navigateTo(webGameUrl(g, subject: g.isCraft ? r.topic?.subject : null, year: r.topic?.year, topic: r.topic?.id));
        }
      },
    );
  }

  /// The screen for a game that cannot run the chosen topic. Order: what this game plays (topics of this year, or the
  /// years it does play), then the games that can run the topic. Compact so it fits a 1280x720 window without scrolling.
  Widget _unsupportedBody(_Unsupported u, int? year) {
    final theme = Theme.of(context);
    final yearName = year == null ? 'this year' : yearLabel(year);
    final noTopicsThisYear = u.playable.isEmpty;
    final noYearAtAll = noTopicsThisYear && u.otherYears.isEmpty;
    final String title;
    final String? text;
    if (!noTopicsThisYear) {
      title = '${u.game.title} has no questions for ${u.topic?.title ?? 'this topic'} yet';
      text = null;
    } else if (noYearAtAll) {
      title = 'This game has no questions yet';
      text = u.alternatives.isEmpty ? 'Try Learn instead.' : 'Try one of the games below.';
    } else {
      title = '${u.game.title} has no topics for $yearName';
      text = null;
    }
    Widget heading(String t, Key key) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Semantics(
            header: true,
            child: Text(t, key: key, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
          ),
        );
    // One key per button, in the order on screen: 1 to 9, then 0, then a, b, c ...
    const keyNames = '1234567890abcdefghijklmnopqrstuvwxyz';
    final actions = <String, VoidCallback>{};
    String? nextKey(VoidCallback f) {
      if (actions.length >= keyNames.length) return null;
      final k = keyNames[actions.length];
      actions[k] = f;
      return k;
    }

    void pickYear((int, TopicRef) e) {
      _afterYear = (u.game.id, e.$2);
      widget.onYear(e.$1);
    }

    final sections = <Widget>[];
    if (!noTopicsThisYear) {
      sections.add(heading('This game plays these topics', const Key('web.supported.title')));
      sections.add(
        Semantics(
          role: SemanticsRole.list,
          child: Wrap(
            key: const Key('web.supported.list'),
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              for (final o in u.playable)
                _ChoiceTile(
                  key: Key('web.supported.${o.subject}.${o.id}'),
                  label: o.title,
                  note: _subjectLabel(o.subject),
                  art: TopicArt.has(o.id) ? o.id : null,
                  semantics: 'Play ${u.game.title} on ${o.title}, ${_subjectLabel(o.subject)}',
                  onTap: () => _begin(u.game.id, topic: o),
                  shortcut: nextKey(() => _begin(u.game.id, topic: o)),
                ),
            ],
          ),
        ),
      );
    } else if (!noYearAtAll) {
      sections.add(heading('It plays these years', const Key('web.years.title')));
      sections.add(
        Semantics(
          role: SemanticsRole.list,
          child: Wrap(
            key: const Key('web.years.list'),
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              for (final e in u.otherYears)
                _ChoiceTile(
                  key: Key('web.years.${e.$1}'),
                  label: yearLabel(e.$1),
                  semantics: 'Play ${u.game.title} in ${yearLabel(e.$1)}, starting with ${e.$2.title}',
                  onTap: () => pickYear(e),
                  shortcut: nextKey(() => pickYear(e)),
                ),
            ],
          ),
        ),
      );
    }
    if (u.alternatives.isNotEmpty) {
      if (sections.isNotEmpty) sections.add(const SizedBox(height: 14));
      sections.add(heading(
          'Try one of these games instead', const Key('web.alt.title')));
      sections.add(
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            for (final g in u.alternatives)
              _GameCard(
                key: Key('web.alt.${g.id}'),
                game: g,
                onTap: () => _begin(g.id, topic: u.topic, mixed: u.mixed),
                shortcut: nextKey(() => _begin(g.id, topic: u.topic, mixed: u.mixed)),
              ),
          ],
        ),
      );
    }
    if (actions.isNotEmpty) {
      sections.add(const SizedBox(height: 10));
      sections.add(Text('Press the key shown on a button, or Tab and Enter.',
          key: const Key('web.keys.hint'), style: theme.textTheme.bodySmall, textAlign: TextAlign.center));
    }
    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        if (HardwareKeyboard.instance.isControlPressed ||
            HardwareKeyboard.instance.isMetaPressed ||
            HardwareKeyboard.instance.isAltPressed) {
          return KeyEventResult.ignored;
        }
        final c = (event.character ?? event.logicalKey.keyLabel).toLowerCase();
        final f = actions[c];
        if (f == null) return KeyEventResult.ignored;
        f();
        return KeyEventResult.handled;
      },
      child: _Centered(
        title: title,
        text: text,
        compact: true,
        child: sections.isEmpty
            ? null
            : ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: Column(mainAxisSize: MainAxisSize.min, children: sections),
              ),
      ),
    );
  }

  /// The lesson card over the quiz area (the quiz underneath keeps its place while the lesson is read).
  Widget _withLesson(Widget body) {
    final v = _lessonView;
    if (v == null) return body;
    return Stack(
      children: [
        body,
        Positioned.fill(
          child: Material(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: LessonScreen(
              key: ValueKey('lesson.${v.topic.key}.${v.first}'),
              lesson: v.lesson,
              skipLabel: v.first || v.fromTopic ? 'Skip to questions' : 'Back to questions',
              onSkip: () => _closeLesson(v, finished: false),
              onTry: (_) => _closeLesson(v, finished: true),
              onSection: (i) {
                if (v.first) widget.state.lessons.putIfAbsent(v.topic.key, LessonMark.new).last = i;
              },
            ),
          ),
        ),
      ],
    );
  }

  /// True while a game is on screen (the rules dialog may then open by itself).
  bool get _showing => _screen == _Screen.playing && _round != null && _lessonView == null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('web.craftShell'),
      body: RulesGate(
        key: ValueKey('gate.$_gameId.$_showing'),
        gameId: _gameId,
        autoOpen: _showing,
        yearTopicKeys: widget.year == null ? const [] : [for (final t in _topicsOf(widget.year!)) t.key],
        actions: _actions(),
        child: _withLesson(_body()),
      ),
    );
  }
}

class _Centered extends StatelessWidget {
  const _Centered({required this.title, this.text, this.child, this.compact = false});
  final bool compact;
  final String title;
  final String? text;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(compact ? 16 : 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text(title,
                    style: compact ? Theme.of(context).textTheme.titleLarge : Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center),
              ),
              if (text != null) ...[const SizedBox(height: 6), Text(text!, textAlign: TextAlign.center)],
              if (child != null) ...[SizedBox(height: compact ? 12 : 16), child!],
            ],
          ),
        ),
      );
}

/// A compact button for a topic or a year: at least 44 dp high, focusable (Tab, Enter, Space) with a visible focus ring.
class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile(
      {super.key, required this.label, required this.semantics, required this.onTap, this.note, this.shortcut, this.art});
  final String? shortcut;

  /// A topic id with its own art (shown before the label), or null.
  final String? art;
  final String label;
  final String? note;
  final String semantics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
    return Semantics(
      role: SemanticsRole.listItem,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44, minWidth: 44, maxWidth: 300),
        child: Material(
          color: scheme.surfaceContainerHighest,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            customBorder: shape,
            focusColor: scheme.primary.withValues(alpha: 0.28),
            child: Semantics(
              button: true,
              link: true,
              label: semantics,
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (shortcut != null) ...[_KeyBadge(shortcut!), const SizedBox(width: 8)],
                    if (art != null) ...[TopicArt(art!, size: 30), const SizedBox(width: 8)],
                    Flexible(child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis)),
                    if (note != null) ...[
                      const SizedBox(width: 8),
                      Text(note!, style: Theme.of(context).textTheme.bodySmall),
                    ],
                    const SizedBox(width: 4),
                    const Icon(Icons.chevron_right, size: 18),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A game as a card with its art and name, like the tiles on the home page (compact: 120 dp wide).
class _GameCard extends StatelessWidget {
  const _GameCard({super.key, required this.game, required this.onTap, this.shortcut});
  final String? shortcut;
  final MiniGame game;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 120,
        child: Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Semantics(
              button: true,
              label: 'Play ${game.title}',
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(height: 64, child: DsGameArt(game.id)),
                    const SizedBox(height: 4),
                    if (shortcut != null) ...[_KeyBadge(shortcut!), const SizedBox(height: 2)],
                    Text(game.title,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

/// The key that does the same as a button, drawn on it (for example "1").
class _KeyBadge extends StatelessWidget {
  const _KeyBadge(this.keyName);
  final String keyName;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: Key('web.shortcut.$keyName'),
      constraints: const BoxConstraints(minWidth: 22),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outline),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(keyName.toUpperCase(),
          textAlign: TextAlign.center, style: Theme.of(context).textTheme.labelMedium),
    );
  }
}
