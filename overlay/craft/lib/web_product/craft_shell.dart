// ignore_for_file: depend_on_referenced_packages
// The Craft web home (W6): the thin bar over the game, with year, game and topic switching, "I know this" and Learn.
// Kept apart from main_web.dart (which needs the browser) so it can be tested on the Dart VM.
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../core/services.dart';
import 'package:game_core/engine/engine.dart';
import 'package:game_core/kit/kit.dart' show RoundFlowScope, NextTopicScreen, GameToastLayer, GameToastMessage, roundStars;
import 'package:game_core/kit/kit.dart' show LessonScreen, TopicLessonPage;
import '../ui/game_registry.dart';
import '../ui/kit/ds_art.dart';
import '../ui/quick_quiz_screen.dart';
import 'web_bar.dart';
import 'web_catalog.dart';
import 'web_flow.dart';
import 'web_link.dart';
import 'web_play_flows.dart';
import 'web_platform.dart';
import 'web_progress_view.dart' show activityMastered, autoKey, difficultyKey;
import 'web_active.dart' show currentActivity;
import 'web_report.dart';
import 'web_shell_layout.dart' show kEasyColor, kMediumColor, kHardColor;
import 'web_rules.dart';
import 'web_shell_layout.dart' show ScoreRoundReset, reportFinalScore;
import 'web_state.dart';
import 'topic_art.dart';
import 'web_state_model.dart';
import 'year_offers.dart';

/// What the address asks for. `#/learn` with optional subject, year and topic is Learn (the Quick quiz now),
/// `#/play/<game>` with the same optional parts a minigame; the topic may be `all` (a mixed round). Missing parts
/// come from the saved state.
class WebLinkLaunch {
  const WebLinkLaunch({this.gameId, this.subject, this.year, this.topic, this.lesson = false, this.topicPage = false, this.auto = false});

  /// `#/learn/auto` or `#/play/<game>/auto`: that game in Auto select mode (it picks the next activity and difficulty
  /// from the activities it supports).
  final bool auto;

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
    if (l.kind == 'learn' && l.at(1) == 'auto') return const WebLinkLaunch(auto: true);
    if (l.kind == 'play' && l.at(2) == 'auto' && l.at(1) != null) return WebLinkLaunch(auto: true, gameId: l.at(1));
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
  _Round(this.game, this.session, this.topic, this.mixed, this.epoch,
      {this.step, this.startAtOnce = false, this.flow = PlayFlow.practice, this.timeLimit, this.flowTopic, this.flowDifficulty});

  /// Revise and Timed test rounds have no [topic], [mixed] or [step]: nothing of them counts for Practice. [flowTopic]
  /// and [flowDifficulty] are what the student chose (null: Auto), for the report.
  final PlayFlow flow;
  final Duration? timeLimit;
  final String? flowTopic;
  final Difficulty? flowDifficulty;

  /// Started by the next-topic countdown (or Go now): the game skips its intro and begins at once.
  final bool startAtOnce;
  final MiniGame game;

  /// The activity and difficulty this round counts for (every answer feeds the pass rule); null: nothing is counted
  /// (a mixed round, or a game with too few questions at a difficulty). The struggle ladder may move it mid-run
  /// (a lower difficulty, or another activity in Auto select); the session's refill follows.
  AutoStep? step;

  /// Follows an endless run (Door runner) for the struggle ladder; null for a round of fixed length.
  StruggleLadder? ladder;

  /// The lower difficulty was already offered to a student who fixed the difficulty (offered once per activity).
  bool offeredLower = false;

  /// Answers given in this round (the first-screen strip of a chosen topic shows until the first one).
  int answers = 0;

  /// The game's last reported score (the student report's round record), and whether the round was recorded.
  int? score;
  bool logged = false;
  final QuizSession session;
  TopicRef? topic;
  final String? mixed;
  final int epoch;
}

/// Games whose run goes on until the student passes (8 of the last 10): they ask the session for more questions
/// (`QuizSession.extend`). A game is added here when it is reworked to the endless run (docs/queue/auto-select-per-game.md).
const Set<String> _endlessGames = {'door_runner', _examDesk};

/// The only game with a Timed test (games/exam_desk/docs/SPEC.md).
const String _examDesk = 'exam_desk';

/// What [_CraftShellState._begin] already waited for: a read that brought nothing is not asked for in a loop.
enum _Read { nothing, topic, year }

enum _Screen { playing, needYear, allDone, ended, empty, unsupported, topicPage, nextTopic, flowSetup }

/// A topic's lesson on screen over the quiz area: [first] is the automatic first visit (Skip and finishing are
/// remembered); otherwise it was opened with the bar's Lesson button and closing it changes nothing.
class _LessonView {
  const _LessonView(this.lesson, this.topic, {required this.first, this.fromTopic = false, this.fromGame = false});
  final Lesson lesson;
  final TopicRef topic;
  final bool first;

  /// Opened from the topic page: finishing is remembered and starts the questions.
  final bool fromTopic;

  /// Opened from the strip above a game before its first answer: closing it goes back to that game, not to Learn.
  final bool fromGame;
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
    this.offers,
    this.yearLoaded = true,
    this.topicLoaded,
    this.loadTopic,
    this.loadYear,
  });

  /// The counts of [year] (which activities it has, what each game can play, its lessons). While [yearLoaded] is false
  /// the choices come from these and [packs] and [open] hold only the activities opened so far. Null: no table, and
  /// everything of the year is in [open].
  final YearOffers? offers;
  final bool yearLoaded;

  /// Whether the questions of this topic key are in [open] while [yearLoaded] is false; [loadTopic] and [loadYear] read
  /// them and the owner then passes the longer lists.
  final bool Function(String key)? topicLoaded;
  final Future<void> Function(String key)? loadTopic;
  final Future<void> Function()? loadYear;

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
  _Round? _roundNow;

  /// The round on screen. Replacing it records the old one in the student report (a round left for another topic or
  /// game counts too, when it had answers).
  _Round? get _round => _roundNow;
  set _round(_Round? v) {
    final old = _roundNow;
    if (old != null && !identical(old, v)) _logRound(old);
    _roundNow = v;
  }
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

  /// Auto select (owner, 2026-12-19; game_core `AutoSelect`, `planNextTopic`): the game being played picks the next
  /// activity and difficulty from the activities IT supports, rounds of up to ten questions from that activity and
  /// difficulty only, every answer feeds the pass rule (8 of any 10 right). Progress is by activity and difficulty,
  /// not by game, and is fed by hand-picked topics too.
  bool _auto = false;
  AutoProgress _autoProgress = AutoProgress.parse(storageGet(autoKey));
  AutoStep? _autoStep;

  /// The difficulty selector next to Game, Year and Activity: Auto select, or a hard-set easy, medium or hard.
  DifficultyMode _mode = DifficultyMode.parse(storageGet(difficultyKey));

  /// The ONE next-topic proposal after a passed difficulty (shared card of game_core): shown by the game's results when
  /// it uses the shared results (`_proposalShown`), else by the shell's own next-topic screen. [_proposalStopped]:
  /// the player pressed Stop.
  NextTopicProposal? _proposal;
  bool _proposalShown = false;
  bool _proposalStopped = false;
  final Map<String, List<ActivityOffer>> _offersCache = {};

  /// Practice, Revise or Timed test (owner, 22 Dec 2026), and the choices of the setup screen (null: Auto).
  PlayFlow _playFlow = PlayFlow.practice;
  String? _flowTopic;
  Difficulty? _flowDifficulty;
  int _flowMinutes = kTimedLengths.keys.first;

  /// Auto select was on when the student left Practice: "back to Practice" goes back to it.
  bool _autoBeforeFlow = false;

  /// The toast on the playing screen (struggle ladder: "Let's try a bit easier"), hidden by itself.
  GameToastMessage? _toast;
  int _toastSeq = 0;

  /// Set by a year button on the unsupported screen: when the saved year changes, open this game on this topic
  /// (the first one the game can play in that year) instead of the default topic.
  (String, TopicRef)? _afterYear;

  @override
  void initState() {
    super.initState();
    loadWebCatalog().then((c) {
      if (c != null && mounted) setState(() => _catalog = c);
    });
    // Activities passed at hard before the star rule (21 Dec 2026) light their star now (no log: done earlier).
    final st = widget.state;
    var lit = false;
    for (final e in _autoProgress.byActivity.entries) {
      if (st.statusOf(e.key) != TopicStatus.known && activityMastered(e.value, null)) {
        st.setStatus(e.key, TopicStatus.known);
        lit = true;
      }
    }
    if (lit) saveWebState(st);
    final l = widget.launch;
    _gameId = l.gameId ?? _quiz;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (l.auto) {
        _beginAuto(gameId: _gameId);
        return;
      }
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
    if (!identical(old.open, widget.open) || old.yearLoaded != widget.yearLoaded) {
      _offersCache.clear();
      _gameTopicsCache.clear();
    }
    if (!identical(old.open, widget.open) && old.year == widget.year && _screen == _Screen.unsupported && u != null && u.playable.isEmpty) {
      _begin(_gameId, topic: u.topic, mixed: u.mixed, lessonChecked: true); // more years were read: list the ones that play it
      return;
    }
    if (old.year != widget.year) {
      _waitSeq++;
      _prefetchLessons();
      final after = _afterYear;
      _afterYear = null;
      _offersCache.clear();
      _gameTopicsCache.clear();
      if (after != null && after.$2.year == widget.year) {
        _begin(after.$1, topic: after.$2);
      } else if (_auto) {
        _beginAuto();
      } else {
        _begin(_gameId);
      }
    }
  }

  /// The table the choices for [year] come from until all its questions are here; null: count [CraftShell.open].
  YearOffers? _table(int year) => !widget.yearLoaded && widget.offers?.year == year ? widget.offers : null;

  /// The questions of [key] can be asked now.
  bool _hasTopic(String key) => widget.yearLoaded || (widget.topicLoaded?.call(key) ?? true);

  /// Counts the ways into a game; a read that a later choice overtook does nothing when it arrives.
  int _waitSeq = 0;

  /// Reads the questions of [key] (null: the whole year), then runs [then], unless the player chose something else
  /// meanwhile. A failed read runs it too: the shell then says there are no questions.
  Future<void> _afterContent(String? key, FutureOr<void> Function() then) async {
    final seq = ++_waitSeq;
    if (_round == null || _screen != _Screen.playing) {
      setState(() {
        _round = null; // the spinner
        _screen = _Screen.playing;
      });
    }
    try {
      await (key == null ? widget.loadYear?.call() : widget.loadTopic?.call(key));
    } on Object {
      // nothing arrived
    }
    if (!mounted) return;
    await WidgetsBinding.instance.endOfFrame; // the owner's longer lists reach this widget with the next frame
    if (!mounted || seq != _waitSeq) return;
    await then();
  }

  TopicRef? _find(List<TopicRef> topics, String subject, String id) {
    for (final t in topics) {
      if (t.subject == subject && t.id == id) return t;
    }
    return null;
  }

  /// The topics of [year]: Maths then English (then any other subject), each in the teaching order of topics.yaml.
  List<TopicRef> _topicsOf(int year) {
    final table = _table(year);
    final keys = table?.packs.keys.map((k) => k.split('/')).toList();
    final subjects = (keys != null ? {for (final k in keys) k.first} : {for (final p in widget.open) p.subject}).toList()
      ..sort((a, b) {
        int rank(String s) => s == 'maths' ? 0 : (s == 'english' ? 1 : 2);
        final r = rank(a).compareTo(rank(b));
        return r != 0 ? r : a.compareTo(b);
      });
    final out = <TopicRef>[];
    for (final subject in subjects) {
      final ids = keys != null
          ? {for (final k in keys) if (k.first == subject) k.last}
          : {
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
      final table = _table(year)?.games[game.id];
      if (table != null) return [for (final t in all) if ((table[t.key]?.playable ?? 0) >= game.minPool) t];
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

  /// The questions the student has met this visit, oldest first (every game). A new round or top-up takes unseen
  /// questions first and then the longest unseen, so the whole pool is used before anything is shown again (owner,
  /// 19 Dec 2026: the same few questions came round after round).
  final AskedOrder _asked = AskedOrder();

  /// Records the question the game just answered (the session has already moved on to the next one).
  void _noteAsked(QuizSession s) {
    final i = s.index - 1;
    if (i >= 0 && i < s.items.length) _asked.note(s.items[i].id);
  }

  /// Writes to the student report (this device only); storage trouble never stops the game.
  void _report(void Function(StoreGet get, StoreSet set) write) {
    try {
      write(storageGet, storageSet);
    } on Object {
      // storage blocked or full: the report misses this one
    }
  }

  /// One answer into the student report (`amc.log`).
  void _logAnswer(String gameId, AnswerResult res, QuizSession s, {bool check = false, PlayFlow flow = PlayFlow.practice}) {
    final i = s.index - 1;
    final item = res.item ?? (i >= 0 && i < s.items.length ? s.items[i] : null);
    if (item == null) return;
    _report((g, st) => logAnswer(g, st,
        at: DateTime.now(),
        gameId: gameId,
        item: item,
        correct: res.correct,
        chosen: res.chosen,
        shown: res.shown,
        expected: res.expected,
        timeMs: res.timeMs,
        hinted: res.hinted,
        timedOut: res.timedOut,
        check: check,
        flow: _flowName(flow)));
  }

  static String? _flowName(PlayFlow f) => f == PlayFlow.practice ? null : f.name;

  /// The round of [r] into the student report (`amc.done`), once, when at least one question was answered. A Revise or
  /// Timed test round has its own stars, only when it was played to its end ([ended], or every question answered).
  void _logRound(_Round r, {bool ended = false}) {
    if (r.logged) return;
    final rep = r.session.report;
    if (rep.answered <= 0) return;
    r.logged = true;
    final practice = r.flow == PlayFlow.practice;
    final stars = practice
        ? rep.stars
        : (ended || r.session.finished ? roundStars(correct: rep.correct, total: rep.answered) : null);
    _report((g, s) => logDone(g, s,
        at: DateTime.now(),
        kind: DoneKind.round,
        gameId: r.game.id,
        topic: practice ? r.topic?.key : r.flowTopic,
        difficulty: (practice ? r.step?.difficulty : r.flowDifficulty)?.itemValue,
        right: rep.correct,
        asked: rep.answered,
        score: r.score,
        stars: stars,
        flow: _flowName(r.flow)));
  }

  QuizSession? _session(MiniGame game, String subject, int year, String? topic, {int? count, int? minPool, Difficulty? difficulty}) {
    final s = _startSession(game, subject, year, topic, count: count, minPool: minPool, difficulty: difficulty);
    if (s == null) return null;
    // The round's questions in a random order that keeps repeats apart (a small pool is not served in one fixed cycle).
    final ordered = spaceOut(s.items, before: _asked.order, window: min(10, s.items.length ~/ 2), random: Random());
    s.items..clear()..addAll(ordered);
    return s;
  }

  QuizSession? _startSession(MiniGame game, String subject, int year, String? topic, {int? count, int? minPool, Difficulty? difficulty}) =>
      QuizSession.start(
        open: widget.open,
        progress: ChildProgress(recent: _asked.order),
        packs: widget.packs,
        rewardsConfig: const RewardsConfig(weeklyCapPerChild: 0),
        subject: subject,
        year: year,
        today: 0,
        random: Random(),
        types: game.itemTypes,
        // The game's own limits (size class, value range, letter count): without them a round could start with
        // items the game then drops, an empty "0 of 0" round (B-13).
        accepts: difficulty == null
            ? (game.id == quickQuizGame.id ? null : game.canPlay)
            : (p) => p.item.difficulty == difficulty.itemValue && (game.id == quickQuizGame.id || game.canPlay(p)),
        topic: topic,
        count: count ?? 10,
        minPool: minPool ?? (game.id == quickQuizGame.id ? 1 : game.minPool),
        gameId: game.id,
        // Exam-only items (two-answer questions, questions that need their figure) go only to games that show them.
        examItems: game.examItems,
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
            // The index lists a lesson but it could not be read (a dropped connection): not cached, so it is tried again.
            if (found == null) return null;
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
  Future<void> _openLesson(TopicRef t, {required bool first, bool thenQuiz = false, bool fromTopic = false, bool fromGame = false}) async {
    final lesson = await _lessonFor(t);
    if (!mounted) return;
    if (fromGame) {
      if (lesson != null) setState(() => _lessonView = _LessonView(lesson, t, first: false, fromGame: true));
      return;
    }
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
    if (v.fromGame) {
      // Read to the end counts as read; going back early leaves it as it was, so Learn still offers it first.
      if (finished) {
        widget.state.lessons.putIfAbsent(v.topic.key, LessonMark.new).seen = v.lesson.version;
        saveWebState(widget.state);
      }
      setState(() => _lessonView = null);
      return;
    }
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
      _afterLesson(v.topic, finished ? v.lesson.tryCount : null);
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
      _afterLesson(v.topic, finished ? v.lesson.tryCount : null);
    } else {
      setState(() => _lessonView = null);
      replaceHash(_auto ? '#/learn/auto' : '#/learn/${v.topic.subject}/${v.topic.year}/${v.topic.id}');
    }
  }

  /// After the first-visit lesson: the questions start (in Auto select, the round Auto select had picked).
  void _afterLesson(TopicRef t, int? count) {
    if (_auto && _autoStep?.activityKey == t.key) {
      _beginAuto(lessonChecked: true, count: count);
    } else {
      _begin(_quiz, topic: t, lessonChecked: true, count: count);
    }
  }

  // ---- Auto select, difficulty and the next-topic proposal ----------------------------------------------------------

  /// Every activity of [year] with the number of questions [game] accepts per difficulty, in activity order (cached).
  /// Learn counts by question type only (it plays what its types allow); every other game by `canPlay`. A game offers
  /// an activity difficulty only with 20 or more questions in it (`ActivityOffer.offers`).
  List<ActivityOffer> _offersFor(MiniGame game, int year) => _offersCache.putIfAbsent('${game.id}/$year', () {
        final counts = _table(year)?.games[game.id] ?? countOffers(game, year, widget.open, isQuiz: game.id == quickQuizGame.id);
        return [
          for (final t in _topicsOf(year))
            if (counts[t.key] case final c? when c.easy + c.medium + c.hard > 0) ActivityOffer(t.key, easy: c.easy, medium: c.medium, hard: c.hard),
        ];
      });

  /// Activities ticked "I know this" (Skipped): Auto select and the next-topic plan leave them out until unticked.
  Set<String> get _skippedKeys => {
        for (final e in widget.state.topics.entries)
          if (e.value == TopicStatus.skipped) e.key,
      };

  GameOffers _gameOffers(MiniGame game, int year) {
    final skipped = _skippedKeys;
    return GameOffers(game.id, game.id == quickQuizGame.id ? 'Learn' : game.title,
        [for (final o in _offersFor(game, year)) if (!skipped.contains(o.key)) o]);
  }

  /// The games a player can be moved to, in catalog order, Learn last (`planNextTopic` tries them in this order). A game
  /// the homepage rule hides is left out (owner, 2026-12-21: same rule everywhere in the game page), except the one on
  /// screen; Learn always stays.
  List<MiniGame> get _otherGames {
    final hide = _hiddenGame();
    return [
      for (final e in appGames.entries)
        if (_webPlayable(e.game) && e.game.id != quickQuizGame.id && !e.game.standalone && e.modes?.contains(MiniGameMode.game) != false && !hide(e.game.id)) e.game,
      quickQuizGame,
    ];
  }

  /// The site's catalog (null until read, or when the read failed: then a game's state is not known and it counts
  /// as `backlog`, hidden from players).
  WebCatalog? _catalog;

  /// Whether the homepage rule hides game [id] here (`hiddenByCatalog`); never the game on screen nor Learn. The
  /// rule's states are read once per call.
  bool Function(String id) _hiddenGame() {
    final c = _catalog;
    final shown = shownStates();
    return (id) => id != _gameId && id != quickQuizGame.id && hiddenByCatalog(c, id, show: shown, kind: 'craft');
  }

  String _titleOfKey(int year, String key) => _topicOfKey(year, key)?.title ?? 'the next activity';

  /// What comes next for [game] (and, when it has nothing left, in another game or Learn).
  NextTopicProposal _plan(int year, MiniGame game) => planNextTopic(
        current: _gameOffers(game, year),
        others: _otherGames.where((g) => g.id != game.id).map((g) => _gameOffers(g, year)),
        progress: _autoProgress,
        mode: _mode,
        titleOf: (k) => _titleOfKey(year, k),
      );

  bool get _autoAvailable {
    final y = widget.year;
    return y != null && !AutoSelect.nothingOffered(_offersFor(_gameFor(_gameId), y));
  }

  TopicRef? _topicOfKey(int year, String key) {
    for (final t in _topicsOf(year)) {
      if (t.key == key) return t;
    }
    return null;
  }

  /// "Next: Place value and big numbers, easy": what Auto select plays next in this game (null when not available).
  String? _autoNote() {
    final y = widget.year;
    if (y == null || !_autoAvailable) return null;
    final plan = _plan(y, _gameFor(_gameId));
    final step = plan.step;
    if (step == null) return 'Everything is done. Pick any activity to keep practising';
    return '${plan.gameDone ? 'All done in this game. ' : ''}Next: ${plan.activityTitle}, ${step.difficulty.label}${plan.sameGame ? '' : ' in ${plan.gameTitle}'}';
  }

  void _clearProposal() {
    _proposal = null;
    _proposalShown = false;
    _proposalStopped = false;
  }

  /// Starts (or continues) Auto select in [gameId] (default: the game on screen): the first activity this game
  /// supports that is not done at easy, then on round the circle, or only the hard-set difficulty. When this game has
  /// nothing left, the next-topic screen says so and proposes another game or Learn.
  Future<void> _beginAuto({String? gameId, bool lessonChecked = false, int? count}) async {
    _waitSeq++;
    if (_divertToFlow(gameId ?? _gameId)) return;
    final year = widget.year;
    if (year == null) {
      setState(() => _screen = _Screen.needYear);
      return;
    }
    final game = _gameFor(gameId ?? _gameId);
    _clearProposal();
    final offers = _offersFor(game, year);
    if (AutoSelect.nothingOffered(offers)) {
      setState(() {
        _auto = true;
        _autoStep = null;
        _gameId = game.id;
        _round = null;
        _lessonView = null;
        _screen = _Screen.empty;
        _message = 'Auto select has no activity with enough questions for ${game.id == quickQuizGame.id ? 'Learn' : game.title} this year yet. Pick an activity instead.';
      });
      return;
    }
    final step = AutoSelect.next(offers, _autoProgress, only: _mode.fixed, exclude: _skippedKeys);
    if (step == null) {
      // Everything this game supports is done: "you have done all the excitement in this game", and a proposal elsewhere.
      final plan = _plan(year, game);
      setState(() {
        _auto = true;
        _autoStep = null;
        _gameId = game.id;
        _round = null;
        _lessonView = null;
        _proposal = plan;
        _screen = _Screen.nextTopic;
      });
      replaceHash(game.id == quickQuizGame.id ? '#/learn/auto' : '#/play/${game.id}/auto');
      return;
    }
    await _startAutoStep(game, step, lessonChecked: lessonChecked, count: count);
  }

  /// One Auto select round of [game] on [step]. With a lesson the player has not read or skipped (Learn only), the
  /// lesson is offered first (Skip is always there).
  Future<void> _startAutoStep(MiniGame game, AutoStep step, {bool lessonChecked = false, int? count, bool contentRead = false}) async {
    final year = widget.year;
    if (year == null) return;
    final topic = _topicOfKey(year, step.activityKey);
    if (topic == null) return;
    if (game.id == quickQuizGame.id && !lessonChecked && (widget.lessonFor != null || widget.services.learning != null)) {
      final lesson = await _lessonFor(topic);
      if (!mounted) return;
      final mark = widget.state.lessons[topic.key];
      if (lesson != null && (mark == null || mark.opensFirst)) {
        setState(() {
          _auto = true;
          _autoStep = step;
          _gameId = game.id;
        });
        _openLesson(topic, first: true);
        return;
      }
    }
    if (!contentRead && !_hasTopic(topic.key)) {
      return _afterContent(topic.key, () => _startAutoStep(game, step, lessonChecked: true, count: count, contentRead: true));
    }
    final session = _session(game, topic.subject, year, topic.id, count: count ?? 10, minPool: 1, difficulty: step.difficulty);
    if (session == null) {
      setState(() {
        _auto = true;
        _autoStep = null;
        _screen = _Screen.empty;
        _message = 'There are no questions for this activity yet. Pick another one.';
      });
      return;
    }
    widget.state.played(game.id, topic.key);
    saveWebState(widget.state);
    replaceHash(game.id == quickQuizGame.id ? '#/learn/auto' : '#/play/${game.id}/auto');
    setState(() {
      _auto = true;
      _autoStep = step;
      _gameId = game.id;
      _lessonView = null;
      _screen = _Screen.playing;
      _round = _attachRun(_Round(game, session, topic, null, ++_epoch, step: step, startAtOnce: _takeStartAtOnce()));
      _toast = null;
    });
    _lessonOfRound(topic);
  }

  /// One answer: the pass rule moves (by activity and difficulty, whichever game and mode), the save follows, and a
  /// passed difficulty makes the one next-topic proposal.
  void _answered(_Round r, bool correct) {
    if (_round?.epoch != r.epoch) return;
    r.answers++;
    final step = r.step;
    if (step != null) {
      final was = _autoProgress.of(step.activityKey).of(step.difficulty).complete;
      _autoProgress = _autoProgress.answer(step.activityKey, step.difficulty, correct);
      storageSet(autoKey, _autoProgress.encode());
      final now = _autoProgress.of(step.activityKey).of(step.difficulty).complete;
      final year = r.topic?.year ?? widget.year;
      if (!was && now) {
        _report((g, s) => logDone(g, s,
            at: DateTime.now(),
            kind: DoneKind.difficulty,
            gameId: r.game.id,
            topic: step.activityKey,
            difficulty: step.difficulty.itemValue));
      }
      if (!was && now) _lightStarIfMastered(step.activityKey, r.game, year);
      if (!was && now && year != null) {
        _proposal = _plan(year, r.game).withPassed(step.difficulty, r.topic?.title);
        _proposalShown = false;
        _proposalStopped = false;
        // A turn-based game (the Learn quiz) shows the next-topic card a moment after the passing answer, so the
        // answer's feedback is seen; a real-time game (Door runner) is never cut short: its own results show the card.
        if (r.game.id == quickQuizGame.id) {
          final epoch = r.epoch;
          Future<void>.delayed(const Duration(milliseconds: 1100), () {
            if (mounted && _round?.epoch == epoch && _proposal != null && _screen == _Screen.playing) {
              setState(() => _screen = _Screen.nextTopic);
            }
          });
        }
      }
      if (!was && !now) _struggle(r, r.ladder?.answer(correct) ?? StruggleAction.none);
    }
    setState(() {});
  }

  /// Makes the run of [r] endless when its game supports it: the session asks [_moreQuestions] for more questions
  /// (never one of the last 10) and the struggle ladder follows the answers.
  _Round _attachRun(_Round r) {
    final step = r.step;
    if (step == null || r.topic == null || !_endlessGames.contains(r.game.id)) return r;
    r.ladder = StruggleLadder(step.difficulty);
    r.session.refill = (count, avoid) => _moreQuestions(r, count, avoid);
    return r;
  }

  /// More questions for the activity and difficulty [r] plays now, none of them in [avoid], in random order.
  List<PoolItem> _moreQuestions(_Round r, int count, Set<String> avoid) {
    final t = r.topic, step = r.step;
    if (t == null || step == null) return const [];
    // The WHOLE playable pool of this activity and difficulty, drawn fairly: unseen first, then the longest unseen;
    // nothing from the last 10 while the pool is big enough (game_core `drawRotating`).
    final pool = [
      for (final p in widget.open)
        if (p.subject == t.subject &&
            p.year == t.year &&
            p.topic == t.id &&
            p.item.difficulty == step.difficulty.itemValue &&
            r.game.itemTypes.contains(p.item.type) &&
            r.game.canPlay(p))
          p,
    ];
    return drawRotating(pool: pool, count: count, random: Random(), avoid: avoid, asked: _asked.order);
  }

  /// A toast over the game (struggle ladder). [onAction] gives it a button; it hides by itself either way.
  void _showToast(String text, {String? actionLabel, VoidCallback? onAction}) {
    setState(() => _toast = GameToastMessage(++_toastSeq, text, actionLabel: actionLabel, onAction: onAction, duration: Duration(seconds: actionLabel == null ? 5 : 8)));
  }

  /// The difficulty selector value that fixes [d].
  static DifficultyMode _modeOf(Difficulty d) => switch (d) {
        Difficulty.easy => DifficultyMode.easy,
        Difficulty.medium => DifficultyMode.medium,
        Difficulty.hard => DifficultyMode.hard,
      };

  /// What the struggle ladder decided after an answer (game_core `StruggleLadder`, `StruggleWords`).
  ///
  ///  * Lower difficulty: when the game picks the difficulty (Auto select in the selector) it simply goes there and says
  ///    so; when the student hard-set the difficulty it is only OFFERED (a button on the toast, never forced).
  ///  * Even easy not passed: the activity and difficulty are marked STRUGGLING in `amc.auto` (retried later in the Auto
  ///    select circle). In Auto select the run moves to a different activity (this game first, then another game); a
  ///    hand-picked topic is never swapped without Auto select: it is marked, the toast says so, and the run goes on.
  void _struggle(_Round r, StruggleAction a) {
    final step = r.step, ladder = r.ladder, t = r.topic, year = widget.year;
    if (a.isNone || step == null || ladder == null || t == null || year == null) return;
    final offer = _offersFor(r.game, year).where((o) => o.key == step.activityKey).firstOrNull;
    if (a.kind == StruggleKind.lower) {
      // The target is the next lower difficulty this game offers and the student has NOT completed yet: a completed one
      // proved nothing is left to gain there (Auto select only opens a difficulty after the one below is passed), so it
      // is skipped; when none is left the ladder goes straight to its last step.
      Difficulty? to = a.to;
      while (to != null && !((offer?.offers(to) ?? false) && !_autoProgress.of(step.activityKey).settled(to))) {
        to = to.index > 0 ? Difficulty.values[to.index - 1] : null;
      }
      if (to != null) {
        if (_mode.fixed == null) {
          r.step = AutoStep(step.activityKey, to);
          if (_auto) _autoStep = r.step;
          ladder.moveTo(to);
          r.session.replaceQueue();
          _showToast(StruggleWords.lowered(to));
          return;
        }
        // The student fixed the difficulty: offer the lower one once (a button on the toast, never forced). If it is
        // ignored and the run still struggles 20 answers later, the next check goes on to the last step below.
        if (!r.offeredLower) {
          r.offeredLower = true;
          ladder.snooze();
          final target = to;
          _showToast(StruggleWords.offerLower(target), actionLabel: StruggleWords.offerLowerAction(target), onAction: () => _setMode(_modeOf(target)));
          return;
        }
      }
    }
    // Even the easiest is not passed: remember it as struggling.
    final already = _autoProgress.isStruggling(step.activityKey, step.difficulty);
    _autoProgress = _autoProgress.markStruggling(step.activityKey, step.difficulty);
    storageSet(autoKey, _autoProgress.encode());
    ladder.restart();
    if (!_auto) {
      if (!already) _showToast(StruggleWords.marked);
      setState(() {});
      return;
    }
    // Auto select: a different activity of this game, else another game.
    final here = AutoSelect.next(_offersFor(r.game, year), _autoProgress, only: _mode.fixed, exclude: {step.activityKey, ..._skippedKeys});
    if (here != null) {
      final next = _topicOfKey(year, here.activityKey);
      if (next != null) {
        void move() {
          r.topic = next;
          r.offeredLower = false;
          r.step = here;
          _autoStep = here;
          ladder.moveTo(here.difficulty);
          r.session.replaceQueue();
          widget.state.played(r.game.id, next.key);
          saveWebState(widget.state);
          _showToast(StruggleWords.comeBackLater);
        }

        if (_hasTopic(next.key)) {
          move();
        } else {
          // The run goes on with its own questions until the new activity is here.
          _afterContent(next.key, () {
            if (_round?.epoch == r.epoch && identical(r.step, step) && _hasTopic(next.key)) move();
          });
        }
        return;
      }
    }
    for (final g in _otherGames) {
      if (g.id == r.game.id) continue;
      final s = AutoSelect.next(_offersFor(g, year), _autoProgress, only: _mode.fixed, exclude: {step.activityKey, ..._skippedKeys});
      if (s == null) continue;
      _startAutoStep(g, s, lessonChecked: true).then((_) {
        if (mounted) _showToast(StruggleWords.comeBackLater);
      });
      return;
    }
    _showToast(StruggleWords.marked);
    setState(() {});
  }

  /// Set by the next-topic countdown (or Go now); the next round created takes it (once).
  bool _startNextAtOnce = false;
  bool _takeStartAtOnce() {
    final v = _startNextAtOnce;
    _startNextAtOnce = false;
    return v;
  }

  /// "Go now" or the end of the countdown: the proposed topic starts, in this game or the other one.
  void _goProposal() {
    final p = _proposal;
    final step = p?.step;
    final year = widget.year;
    if (p == null || step == null || year == null || !mounted) return;
    final game = _gameFor(p.gameId);
    _clearProposal();
    _startNextAtOnce = true;
    // The countdown always leads to the next ROUND (owner, 19 Dec 2026): a lesson the player has not read is not
    // put in between (it waited for a click, so with no action nothing started). It stays one tap away ("Lesson").
    if (_auto) {
      _startAutoStep(game, step, lessonChecked: true);
    } else {
      final t = _topicOfKey(year, step.activityKey);
      if (t != null) _begin(game.id, topic: t, difficulty: step.difficulty, lessonChecked: true);
    }
  }

  /// "Stop": the player stays here; the card stays until they leave it.
  void _stopProposal() => _proposalStopped = true;

  /// After Stop (or when nothing is proposed): carry on with the same topic, or the default one.
  void _stayHere() {
    final r = _round;
    _clearProposal();
    if (r != null && r.topic != null) {
      if (_auto && r.step != null) {
        _startAutoStep(r.game, r.step!, lessonChecked: true);
      } else {
        _begin(r.game.id, topic: r.topic);
      }
    } else {
      _begin(_gameId);
    }
  }

  /// Sets the difficulty selector and restarts what is on screen at it.
  void _setMode(DifficultyMode m) {
    if (m == _mode) return;
    _mode = m;
    storageSet(difficultyKey, m.name);
    final cur = _current;
    if (_auto) {
      _beginAuto();
    } else if (_screen == _Screen.playing && cur != null) {
      _begin(_gameId, topic: cur, lessonChecked: true);
    } else {
      setState(() {});
    }
  }

  /// The slim bar above an Auto select round: the game's own tie, what is being played and the window.
  Widget _autoBar(_Round r) {
    final step = _autoStep;
    if (step == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final rec = _autoProgress.of(step.activityKey).of(step.difficulty);
    final color = _difficultyColor(step.difficulty);
    return Container(
      key: const Key('web.auto.bar'),
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      color: theme.colorScheme.surfaceContainerHigh,
      child: Row(
        children: [
          Icon(Icons.auto_mode, size: 16, color: theme.colorScheme.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Text('Auto select · ${r.topic?.title ?? ''}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: ShapeDecoration(color: color, shape: const StadiumBorder()),
            child: Text(step.difficulty.label, key: const Key('web.auto.difficulty'), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 8),
          Text(rec.complete ? 'Passed' : '${rec.rightInWindow} of ${rec.recent.length} right',
              key: const Key('web.auto.window'), style: const TextStyle(fontSize: 12.5)),
          if (_stripLesson(r)) ...[const SizedBox(width: 8), _lessonButton(r)],
        ],
      ),
    );
  }

  Color _difficultyColor(Difficulty d) => switch (d) {
        Difficulty.easy => kEasyColor,
        Difficulty.medium => kMediumColor,
        Difficulty.hard => kHardColor,
      };

  /// The marks of a topic: one per difficulty, green when that difficulty is complete (progress is by activity and
  /// difficulty, the same in every game).
  List<bool> _marksOf(String key) => [for (final d in Difficulty.values) _autoProgress.of(key).of(d).complete];

  /// Easy, medium, hard of a topic marked struggling (amber, not green; retried later in Auto select). One that a cleared
  /// harder difficulty made unneeded is not "to come back to" any more: it shows grey instead.
  List<bool> _struggleOf(String key) => [for (final d in Difficulty.values) _autoProgress.of(key).of(d).struggling && !_autoProgress.of(key).covered(d)];

  /// Easy, medium, hard of a topic no longer needed because a harder one is cleared (greyed out; owner, 21 Dec 2026).
  List<bool> _coveredOf(String key) => [for (final d in Difficulty.values) _autoProgress.of(key).covered(d)];

  /// The games (Learn first, then the catalog order) that can run [t] at the difficulty in force, other than [game].
  List<MiniGame> _alsoPlays(TopicRef t, MiniGame game) {
    final year = t.year;
    final fixed = _mode.fixed;
    final supports = <String, Set<String>>{};
    final all = [quickQuizGame, ..._otherGames.where((g) => g.id != quickQuizGame.id)];
    for (final g in all) {
      var keys = {for (final x in _gameTopics(g.id, year)) x.key};
      if (fixed != null && keys.contains(t.key)) {
        final offer = _offersFor(g, year).where((o) => o.key == t.key).firstOrNull;
        if (offer == null || !offer.offers(fixed)) keys = {...keys}..remove(t.key);
      }
      supports[g.id] = keys;
    }
    final ids = gamesSupporting(t.key, supports, order: [for (final g in all) g.id], except: game.id);
    return [for (final id in ids) all.firstWhere((g) => g.id == id)];
  }

  /// The strip offers the topic's lesson: all through the questions in Learn (reading it keeps the question), and in a
  /// game until the first answer (going back starts the game's screen afresh).
  bool _stripLesson(_Round r) =>
      r.flow == PlayFlow.practice &&
      r.topic != null &&
      _lessons[r.topic!.key] != null &&
      (r.game.id == quickQuizGame.id || r.answers == 0);

  Widget _lessonButton(_Round r) => FilledButton.icon(
        key: const Key('web.strip.lesson'),
        style: FilledButton.styleFrom(
          backgroundColor: BarColors.learn,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 30),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          visualDensity: VisualDensity.compact,
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        onPressed: () => _openLesson(r.topic!, first: false, fromGame: r.game.id != quickQuizGame.id),
        icon: const Icon(Icons.auto_stories_outlined, size: 16),
        label: const Text('Lesson'),
      );

  /// The strip above a freshly picked topic, until its first answer (in Learn it stays when the topic has a lesson): the three difficulty marks (green when done)
  /// and a dropdown of the other games that also play this topic, each with its icon (owner, 2026-12-21: a dropdown of
  /// the applicable games, not a row of buttons); a pick switches game on the same topic. The list follows the homepage
  /// rule through [_otherGames].
  Widget _topicStrip(_Round r) {
    final t = r.topic!;
    final theme = Theme.of(context);
    final marks = _marksOf(t.key);
    final others = _alsoPlays(t, r.game);
    return Container(
      key: const Key('web.topicStrip'),
      height: 42,
      color: theme.colorScheme.surfaceContainerHigh,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          DifficultyMarks(key: const Key('web.topicStrip.marks'), marks: marks, struggling: _struggleOf(t.key), covered: _coveredOf(t.key), active: r.step?.difficulty),
          if (_stripLesson(r)) ...[const SizedBox(width: 10), _lessonButton(r)],
          if (others.isNotEmpty) ...[
            const SizedBox(width: 10),
            Flexible(
              child: PopupMenuButton<MiniGame>(
                key: const Key('web.alsoPlays'),
                tooltip: 'Other games that play this topic',
                onSelected: (g) => _begin(g.id, topic: t),
                itemBuilder: (_) => [
                  for (final g in others)
                    PopupMenuItem<MiniGame>(
                      key: Key('web.alsoPlays.${g.id}'),
                      value: g,
                      child: ListTile(
                        dense: true,
                        leading: webGameIcon(g.id),
                        title: Text(g.id == quickQuizGame.id ? 'Learn' : g.title),
                      ),
                    ),
                ],
                child: Container(
                  height: 32,
                  padding: const EdgeInsets.only(left: 10, right: 4),
                  decoration: ShapeDecoration(color: theme.colorScheme.surfaceContainerHighest, shape: const StadiumBorder()),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(
                      child: Text('Also plays this topic (${others.length})',
                          style: theme.textTheme.labelMedium, overflow: TextOverflow.ellipsis, maxLines: 1),
                    ),
                    const Icon(Icons.arrow_drop_down, size: 20),
                  ]),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Reads the lesson of every topic of the year (a few small files) so the topic list can mark the ones that have a
  /// lesson and the ones whose lesson changed since it was read.
  Future<void> _prefetchLessons() async {
    final year = widget.year;
    if (year == null) return;
    if (widget.lessonFor == null && widget.services.learning == null) return;
    if (widget.offers?.year == year) return; // the table names the lessons; the one of the round is read with it
    for (final t in _topicsOf(year)) {
      final l = await _lessonFor(t);
      if (!mounted) return;
      if (l != null && t.key == _current?.key) setState(() {}); // the Lesson button of the topic on screen, at once
    }
    if (mounted) setState(() {});
  }

  /// Reads the lesson of the activity on screen, for its Lesson button.
  Future<void> _lessonOfRound(TopicRef t) async {
    if (_lessons.containsKey(t.key) || !(widget.offers?.lessons.containsKey(t.key) ?? false)) return;
    final l = await _lessonFor(t);
    if (mounted && l != null && t.key == _current?.key) setState(() {});
  }

  Set<String> get _lessonKeys => {
        ...?widget.offers?.lessons.keys,
        for (final e in _lessons.entries)
          if (e.value != null) e.key,
      };

  Set<String> get _updatedKeys => {
        for (final e in widget.offers?.lessons.entries ?? const <MapEntry<String, int>>[])
          if (widget.state.lessons[e.key]?.updatedFor(e.value) ?? false) e.key,
        for (final e in _lessons.entries)
          if (e.value != null && (widget.state.lessons[e.key]?.updatedFor(e.value!.version) ?? false)) e.key,
      };

  /// The topic page: the lesson and the questions as two clear choices. A topic with no lesson opens the quiz.
  Future<void> _showTopicPage(TopicRef t) async {
    _waitSeq++;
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
  void _begin(String gameId, {TopicRef? topic, String? mixed, bool lessonChecked = false, int? count, Difficulty? difficulty, _Read read = _Read.nothing}) {
    _waitSeq++;
    if (_divertToFlow(gameId)) return;
    // Choosing anything by hand leaves Auto select (the player can come back to it from the activity list at any time).
    _auto = false;
    _autoStep = null;
    _clearProposal();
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
            _begin(gameId, topic: topic, mixed: mixed, lessonChecked: true, difficulty: difficulty);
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
    // A lesson opened over the round while its questions were on the way stays open.
    if (read == _Read.nothing) _lessonView = null;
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
    // The questions of this activity (a mixed round: of the year) first, when they are not here yet.
    if (t == null ? (!widget.yearLoaded && read != _Read.year) : (read == _Read.nothing && !_hasTopic(t.key))) {
      _afterContent(t?.key, () => _begin(gameId, topic: t, mixed: mixed, lessonChecked: true, count: count, difficulty: difficulty, read: t == null ? _Read.year : _Read.topic));
      return;
    }
    var game = _gameFor(gameId);
    final subject = t?.subject ?? mixed!;
    // The difficulty this game plays on a chosen topic: the hard-set one, else the lowest not yet passed. Every answer
    // then counts for that activity and difficulty (progress is the same in every game). No offer (fewer than 20
    // questions): the round is not counted.
    AutoStep? step;
    final tKey = t?.key;
    if (tKey != null) {
      final offer = _offersFor(game, year).where((o) => o.key == tKey).firstOrNull;
      final d = offer == null ? null : (difficulty ?? AutoSelect.currentDifficulty(offer, _autoProgress.of(tKey), fixed: _mode.fixed));
      if (d != null) step = AutoStep(tKey, d);
    }
    // A difficulty fixed in the selector is honoured even where this game has too few questions to count it (fewer
    // than 20): the round plays that difficulty's questions (not counted) rather than a mixed round that starts easy.
    var session = _session(game, subject, year, t?.id, count: count, difficulty: step?.difficulty ?? (tKey != null ? _mode.fixed : null));
    if (session == null && (step != null || (tKey != null && _mode.fixed != null))) {
      step = null;
      session = _session(game, subject, year, t?.id, count: count);
    }
    if (session == null && !widget.yearLoaded && read != _Read.year) {
      // What to propose instead is found in the questions of the whole year.
      _afterContent(null, () => _begin(gameId, topic: t, mixed: mixed, lessonChecked: true, count: count, difficulty: difficulty, read: _Read.year));
      return;
    }
    if (session == null && game.id != quickQuizGame.id) {
      // No Quick quiz here: propose the games that can run this topic instead.
      final hide = _hiddenGame();
      final alts = <MiniGame>[
        for (final e in appGames.entries)
          if (_webPlayable(e.game) &&
              e.game.id != quickQuizGame.id &&
              e.game.id != game.id &&
              !hide(e.game.id) &&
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
    final round = session;
    if (t != null) {
      widget.state.played(game.id, t.key);
      saveWebState(widget.state);
    }
    final id = t?.id ?? 'all';
    if (_lessonView == null) replaceHash(game.id == quickQuizGame.id ? '#/learn/$subject/$year/$id' : '#/play/${game.id}/$subject/$year/$id');
    setState(() {
      _gameId = game.id;
      _screen = _Screen.playing;
      _round = _attachRun(_Round(game, round, t, mixed, ++_epoch, step: step, startAtOnce: _takeStartAtOnce()));
      _toast = null;
    });
    if (t != null) _lessonOfRound(t);
  }

  // ---- Revise and Timed test (web_play_flows.dart) --------------------------------------------------------------------

  /// In Revise or Timed test every way into a game ends on the setup screen. The Timed test exists in Exam desk only:
  /// any other game goes back to Practice.
  bool _divertToFlow(String gameId) {
    if (_playFlow == PlayFlow.timed && _gameFor(gameId).id != _examDesk) _playFlow = PlayFlow.practice;
    if (_playFlow == PlayFlow.practice) return false;
    _showSetup(gameId);
    return true;
  }

  void _showSetup(String gameId) {
    _waitSeq++;
    _auto = false;
    _autoStep = null;
    _clearProposal();
    // The completed work is spread over the year: read the rest of it first (the setup shows a spinner until then).
    if (!widget.yearLoaded && !_flowRead && widget.year != null) {
      setState(() => _round = null);
      _afterContent(null, () {
        _flowRead = true; // also when it failed: the setup then shows what is here
        _showSetup(gameId);
        _flowRead = false;
      });
      return;
    }
    setState(() {
      _gameId = _gameFor(gameId).id;
      _round = null;
      _lessonView = null;
      _toast = null;
      _screen = widget.year == null ? _Screen.needYear : _Screen.flowSetup;
    });
  }

  bool _flowRead = false;

  void _setFlow(PlayFlow f) {
    if (f == PlayFlow.timed && _gameFor(_gameId).id != _examDesk) return;
    if (f != PlayFlow.practice) {
      if (_playFlow == PlayFlow.practice) _autoBeforeFlow = _auto;
      _playFlow = f;
      _showSetup(_gameId);
      return;
    }
    if (_playFlow == PlayFlow.practice) return;
    _playFlow = f;
    _autoBeforeFlow ? _beginAuto() : _begin(_gameId);
  }

  /// The completed work of the game on screen, and the choices narrowed to what is in it.
  ({List<PoolItem> all, List<PoolItem> chosen, List<TopicRef> topics, List<Difficulty> difficulties, int questions}) _flowChoices() {
    final year = widget.year!;
    final all = completedPool(widget.open, _gameFor(_gameId), year, _autoProgress);
    final keys = {for (final p in all) '${p.subject}/$year/${p.topic}'};
    final topics = [for (final t in _topicsOf(year)) if (keys.contains(t.key)) t];
    if (!keys.contains(_flowTopic)) _flowTopic = null;
    final ofTopic = narrowPool(all, topic: _flowTopic);
    final difficulties = [
      for (final d in Difficulty.values)
        if (ofTopic.any((p) => p.item.difficulty == d.itemValue)) d,
    ];
    if (!difficulties.contains(_flowDifficulty)) _flowDifficulty = null;
    final chosen = narrowPool(ofTopic, difficulty: _flowDifficulty);
    final want = _playFlow == PlayFlow.timed ? kTimedLengths[_flowMinutes]! : kReviseQuestions;
    return (all: all, chosen: chosen, topics: topics, difficulties: difficulties, questions: min(want, chosen.length));
  }

  /// A Revise or Timed test round with the choices in force.
  void _startFlowRound() {
    final year = widget.year;
    if (year == null || _playFlow == PlayFlow.practice) return;
    final c = _flowChoices();
    if (c.questions < kFlowMinQuestions) {
      _showSetup(_gameId);
      return;
    }
    final game = _gameFor(_gameId);
    final session = QuizSession(
      items: spreadPick(c.chosen, c.questions, asked: _asked.order, random: Random()),
      progress: ChildProgress(recent: _asked.order),
      packs: widget.packs,
      rewardsConfig: const RewardsConfig(weeklyCapPerChild: 0),
      today: 0,
      gameId: game.id,
      rules: SkillRules.forYear(year),
    );
    final timed = _playFlow == PlayFlow.timed;
    setState(() {
      _screen = _Screen.playing;
      // The setup screen's Start is the start: the game skips its own intro.
      _round = _Round(game, session, null, null, ++_epoch,
          startAtOnce: true,
          flow: _playFlow,
          timeLimit: timed ? Duration(minutes: _flowMinutes) : null,
          flowTopic: _flowTopic,
          flowDifficulty: _flowDifficulty);
    });
  }

  Widget _flowSetup() {
    final c = _flowChoices();
    if (c.all.length < kFlowMinQuestions) {
      return _Centered(
        title: 'Complete a topic in Practice first',
        text: 'Revise and Timed test ask only work you have completed.',
        child: FilledButton(
          key: const Key('web.flow.backToPractice'),
          onPressed: () => _setFlow(PlayFlow.practice),
          child: const Text('Back to Practice'),
        ),
      );
    }
    return FlowSetup(
      timed: _playFlow == PlayFlow.timed,
      topics: c.topics,
      topic: _flowTopic,
      difficulties: c.difficulties,
      difficulty: _flowDifficulty,
      minutes: _flowMinutes,
      questions: c.questions,
      onTopic: (v) => setState(() => _flowTopic = v),
      onDifficulty: (v) => setState(() => _flowDifficulty = v),
      onMinutes: (v) => setState(() => _flowMinutes = v),
      onStart: _startFlowRound,
    );
  }

  TopicRef? get _current =>
      _screen == _Screen.unsupported
          ? _unsupported?.topic
          : _screen == _Screen.topicPage
              ? _topicPageOf
              : (_round?.topic ?? (_lessonView?.first == true ? _lessonView?.topic : null));

  /// "I know this" (owner, 21 Dec 2026): a plain tick, no questions. The activity shows Skipped (grey-blue, never the
  /// lit star, no achievement) and Auto select leaves it out until it is unticked. A mastered activity (known) has no
  /// tick to toggle. Skipping the activity on screen moves on to the next one, as before.
  void _toggleKnown(TopicRef t) {
    final s = widget.state;
    final st = s.statusOf(t.key);
    if (st == TopicStatus.known) return;
    if (st == TopicStatus.skipped) {
      s.setStatus(t.key, TopicStatus.practising);
      saveWebState(s);
      setState(() {});
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text('${t.title} is back in your list.')),
      );
      return;
    }
    s.setStatus(t.key, TopicStatus.skipped);
    saveWebState(s);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text('${t.title} is skipped. Untick it any time to play it again.')),
    );
    final year = t.year;
    final next = nextTopic(_gameTopics(_gameId, year), t.key, s);
    if (_current?.key == t.key || _round == null) {
      next == null ? setState(() => _screen = _Screen.allDone) : _begin(_gameId, topic: next);
    } else {
      setState(() {});
    }
  }

  /// Lights the star of [key] once every difficulty [game] offers is passed (owner, 21 Dec 2026); a skipped one turns
  /// known too (it was played to the end after all). Logged once, as a known activity.
  void _lightStarIfMastered(String key, MiniGame game, int? year) {
    final s = widget.state;
    if (s.statusOf(key) == TopicStatus.known) return;
    final offer = year == null ? null : _offersFor(game, year).where((o) => o.key == key).firstOrNull;
    if (!activityMastered(_autoProgress.of(key), offer)) return;
    s.setStatus(key, TopicStatus.known);
    saveWebState(s);
    _report((g, st) => logDone(g, st, at: DateTime.now(), kind: DoneKind.known, gameId: game.id, topic: key));
  }

  List<Widget> _actions() {
    final year = widget.year;
    final practice = _playFlow == PlayFlow.practice;
    final topics = year == null ? const <TopicRef>[] : _gameTopics(_gameId, year);
    final cur = _current;
    final known = cur != null && widget.state.statusOf(cur.key) == TopicStatus.known;
    final skipped = cur != null && widget.state.statusOf(cur.key) == TopicStatus.skipped;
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
      FlowButton(flow: _playFlow, timedAvailable: _gameFor(_gameId).id == _examDesk, onPick: _setFlow),
      if (practice && topics.isNotEmpty)
        TopicButton(
          topics: topics,
          state: widget.state,
          current: cur,
          label: cur?.title ?? (_round?.mixed != null ? 'All topics' : 'Activity'),
          onOpen: (t) => _begin(_gameId, topic: t),
          onToggleKnown: _toggleKnown,
          lessonKeys: _lessonKeys,
          updatedKeys: _updatedKeys,
          onLesson: _showTopicPage,
          onAuto: _autoAvailable ? () => _beginAuto() : null,
          autoActive: _auto,
          autoNote: _autoNote(),
          marks: {for (final t in topics) t.key: _marksOf(t.key)},
          struggling: {for (final t in topics) t.key: _struggleOf(t.key)},
          covered: {for (final t in topics) t.key: _coveredOf(t.key)},
        ),
      if (practice) DifficultyButton(mode: _mode, onPick: _setMode),
      if (cur != null && _gameId == _quiz && _lessons[cur.key] != null)
        BarButton(
          key: const Key('web.bar.lesson'),
          color: BarColors.learn,
          onPressed: () => _openLesson(cur, first: false),
          icon: Icons.auto_stories_outlined,
          dot: _updatedKeys.contains(cur.key),
          label: 'Lesson',
        ),
      if (cur != null && !known)
        BarButton(
          key: const Key('web.bar.known'),
          color: skipped ? BarColors.skipped : BarColors.known,
          onPressed: () => _toggleKnown(cur),
          icon: skipped ? Icons.task_alt : Icons.check_circle_outline,
          label: skipped ? 'Skipped (undo)' : 'I know this',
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
    // The activity whose active time is counted now (the student report): the topic of the round on screen.
    currentActivity = _screen == _Screen.playing ? _round?.topic?.key : null;
    switch (_screen) {
      case _Screen.flowSetup:
        return _flowSetup();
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
      case _Screen.nextTopic:
        final p = _proposal;
        if (p == null) return const SizedBox.shrink();
        return NextTopicScreen(
          key: ValueKey('nextTopic.${p.step}.${p.gameId}'),
          proposal: p,
          onGo: _goProposal,
          onStop: _stopProposal,
          onClose: _stayHere,
          closeLabel: p.step == null ? 'Pick a topic' : 'Stay here',
        );
      case _Screen.empty:
        return _Centered(title: 'Nothing to play here yet', text: _message);
      case _Screen.ended:
        final cur = _current;
        final topics = year == null ? const <TopicRef>[] : _gameTopics(_gameId, year);
        final known = cur != null && widget.state.isDone(cur.key);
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
                OutlinedButton(key: const Key('web.endKnown'), onPressed: () => _toggleKnown(cur), child: const Text('I know this')),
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
        return Stack(children: [
        Column(
          children: [
            if (_auto) _autoBar(r) else if (r.topic != null && (r.answers == 0 || _stripLesson(r))) _topicStrip(r),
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
                        flow: r.flow,
                        timeLimit: r.timeLimit,
                        mode: isQuiz ? MiniGameMode.study : MiniGameMode.game,
                        onAnswered: (res, sess) {
                          _noteAsked(sess);
                          if (_round?.epoch == r.epoch) _logAnswer(r.game.id, res, sess, flow: r.flow);
                          _answered(r, res.correct);
                          if (r.flow != PlayFlow.practice && sess.finished && _round?.epoch == r.epoch) _logRound(r);
                        },
                        // After a round with under 60 percent right the quiz summary offers the lesson again.
                        onOpenLesson: (isQuiz && r.topic != null && _lessons[r.topic!.key] != null)
                            ? () => _openLesson(r.topic!, first: false)
                            : null,
                        onScore: (score) {
                          r.score = score;
                          if (r.flow == PlayFlow.practice && scoreCtx.mounted) reportFinalScore(scoreCtx, score);
                        },
                        onExit: () {
                          if (!mounted || _round?.epoch != r.epoch) return;
                          _logRound(r);
                          if (r.flow != PlayFlow.practice) {
                            _showSetup(r.game.id);
                            return;
                          }
                          if (_proposal != null) {
                            // A difficulty was passed. The shared results already showed the proposal: leaving it ends
                            // here. A game with its own summary (Learn): the shell's next-topic screen takes over.
                            if (_proposalShown || _proposalStopped) {
                              _clearProposal();
                              setState(() => _screen = _Screen.ended);
                            } else {
                              setState(() => _screen = _Screen.nextTopic);
                            }
                            return;
                          }
                          // Auto select: the summary's Done carries on with the next round; leaving early (the X) leaves Auto.
                          if (_auto && r.session.finished) {
                            _beginAuto();
                            return;
                          }
                          if (_auto) {
                            _auto = false;
                            _autoStep = null;
                          }
                          final rep = r.session.report;
                          // Under 60 percent right on a topic with a lesson: the round-finished page offers it again.
                          _readAgain = isQuiz &&
                              r.topic != null &&
                              _lessons[r.topic!.key] != null &&
                              rep.answered > 0 &&
                              rep.correct / rep.answered < 0.6;
                          setState(() => _screen = _Screen.ended);
                        },
                      ),
                    ) as Widget,
                  ),
                  ),
                ),
              ),
            ),
          ],
        ),
        GameToastLayer(
          top: _auto ? 0 : 56,
          message: _toast,
          onHidden: (id) {
            if (_toast?.id == id && mounted) setState(() => _toast = null);
          },
        ),
        ]);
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
        if (!mounted || _round?.epoch != r.epoch) return;
        r.flow == PlayFlow.practice ? _begin(r.game.id, topic: r.topic, mixed: r.mixed) : _startFlowRound();
      },
      keepsStars: r.flow == PlayFlow.practice,
      onRoundNotKept: () => _logRound(r, ended: true),
      proposalOf: () => _round?.epoch == r.epoch ? _proposal : null,
      onProposalGo: () {
        if (mounted && _round?.epoch == r.epoch) _goProposal();
      },
      onProposalStop: _stopProposal,
      onProposalShown: () => _proposalShown = true,
      startAtOnce: r.startAtOnce,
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
        // A game is not kept running under its lesson; it opens again on its first screen.
        v.fromGame ? const SizedBox.expand() : body,
        Positioned.fill(
          child: Material(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: LessonScreen(
              key: ValueKey('lesson.${v.topic.key}.${v.first}'),
              lesson: v.lesson,
              skipLabel: v.fromGame ? 'Back to the game' : (v.first || v.fromTopic ? 'Skip to questions' : 'Back to questions'),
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

  /// The phone top bar's line: the game, and the activity (or Auto select) when there is one.
  String _barTitle() {
    final name = _gameId == _quiz ? 'Learn' : _gameFor(_gameId).title;
    if (_playFlow != PlayFlow.practice) return '$name · ${FlowButton.label(_playFlow)}';
    if (_auto) return '$name · Auto select';
    final c = _current;
    return c == null ? name : '$name · ${c.title}';
  }

  @override
  void dispose() {
    _flow?.dispose();
    super.dispose();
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
        title: _barTitle(),
        keepBest: _playFlow == PlayFlow.practice,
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
