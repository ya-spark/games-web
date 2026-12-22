// ignore_for_file: depend_on_referenced_packages
// Revise and Timed test (owner, 22 Dec 2026): which questions they may ask (completed work only) and their one setup
// screen. The shell (craft_shell.dart) owns the choices and starts the rounds.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:game_core/engine/engine.dart';

import 'web_bar.dart' show DifficultyButton;
import 'web_state_model.dart' show TopicRef;

/// Revise: a round has at most this many questions, and needs at least [kFlowMinQuestions].
const int kReviseQuestions = 10;
const int kFlowMinQuestions = 4;

/// Timed test: the lengths in minutes and the number of questions of each (capped by the pool).
const Map<int, int> kTimedLengths = {10: 8, 20: 15, 30: 20, 45: 30};

String _topicOf(PoolItem p) => '${p.subject}/${p.year}/${p.topic}';

/// The completed work of [year] that [game] can play: the questions of every activity and difficulty that is passed, or
/// covered by a passed harder difficulty (`ActivityProgress.settled`).
List<PoolItem> completedPool(List<PoolItem> open, MiniGame game, int year, AutoProgress progress) => [
      for (final p in open)
        if (p.year == year && game.canPlay(p))
          if (Difficulty.fromItem(p.item.difficulty) case final d? when progress.of(_topicOf(p)).settled(d)) p,
    ];

/// [pool] narrowed to the chosen topic key and difficulty (null: all of them, "Auto").
List<PoolItem> narrowPool(List<PoolItem> pool, {String? topic, Difficulty? difficulty}) => [
      for (final p in pool)
        if ((topic == null || _topicOf(p) == topic) && (difficulty == null || p.item.difficulty == difficulty.itemValue)) p,
    ];

/// Up to [count] questions of [pool], spread evenly over its activities and difficulties; inside each the unseen come
/// first, then the longest unseen ([asked] is oldest first). The result is in random order.
List<PoolItem> spreadPick(List<PoolItem> pool, int count, {required List<String> asked, required Random random}) {
  final last = <String, int>{for (var i = 0; i < asked.length; i++) asked[i]: i};
  final groups = <String, List<PoolItem>>{};
  for (final p in pool) {
    (groups['${_topicOf(p)}/${p.item.difficulty}'] ??= []).add(p);
  }
  final lists = groups.values.toList()..shuffle(random);
  for (final l in lists) {
    l.shuffle(random);
    // Sorted from the back: the next question to take is the last one.
    l.sort((a, b) => (last[b.id] ?? -1).compareTo(last[a.id] ?? -1));
  }
  final out = <PoolItem>[];
  while (out.length < count && lists.any((l) => l.isNotEmpty)) {
    for (final l in lists) {
      if (out.length < count && l.isNotEmpty) out.add(l.removeLast());
    }
  }
  return out..shuffle(random);
}

/// The setup screen of Revise and of the Timed test. It only shows the choices; the shell keeps them.
class FlowSetup extends StatelessWidget {
  const FlowSetup({
    super.key,
    required this.timed,
    required this.topics,
    required this.topic,
    required this.difficulties,
    required this.difficulty,
    required this.minutes,
    required this.questions,
    required this.onTopic,
    required this.onDifficulty,
    required this.onMinutes,
    required this.onStart,
  });

  final bool timed;

  /// The completed topics, in teaching order; [topic] is the chosen key (null: Auto).
  final List<TopicRef> topics;
  final String? topic;

  /// The completed difficulties of the chosen topic (or of all); [difficulty] null: Auto.
  final List<Difficulty> difficulties;
  final Difficulty? difficulty;

  /// Timed only: the chosen length.
  final int minutes;

  /// How many questions the round will have (under [kFlowMinQuestions]: Start is off).
  final int questions;
  final ValueChanged<String?> onTopic;
  final ValueChanged<Difficulty?> onDifficulty;
  final ValueChanged<int> onMinutes;
  final VoidCallback onStart;

  static String _difficultyLabel(Difficulty d) => DifficultyButton.modeLabel(switch (d) {
        Difficulty.easy => DifficultyMode.easy,
        Difficulty.medium => DifficultyMode.medium,
        Difficulty.hard => DifficultyMode.hard,
      });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ok = questions >= kFlowMinQuestions;
    final chips = <Widget>[
      ChoiceChip(
        key: const Key('web.flow.difficulty.auto'),
        label: const Text('Auto'),
        selected: difficulty == null,
        onSelected: (_) => onDifficulty(null),
      ),
      for (final d in difficulties)
        ChoiceChip(
          key: Key('web.flow.difficulty.${d.name}'),
          label: Text(_difficultyLabel(d)),
          selected: difficulty == d,
          onSelected: (_) => onDifficulty(d),
        ),
    ];
    return Center(
      child: SingleChildScrollView(
        key: const Key('web.flow.setup'),
        padding: const EdgeInsets.all(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(header: true, child: Text(timed ? 'Timed test' : 'Revise', style: theme.textTheme.titleLarge)),
              if (timed) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final m in kTimedLengths.keys)
                      ChoiceChip(
                        key: Key('web.timed.length.$m'),
                        label: Text('$m minutes'),
                        selected: minutes == m,
                        onSelected: (_) => onMinutes(m),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              // Side by side on a wide window: a landscape phone has no room to stack them.
              LayoutBuilder(
                builder: (context, box) {
                  final field = DropdownButtonFormField<String>(
                // A new key when the choice is reset from outside: the field keeps its own value.
                key: ValueKey('web.flow.topicField.$topic.${topics.length}'),
                initialValue: topic ?? '',
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Topic', isDense: true, border: OutlineInputBorder()),
                items: [
                  const DropdownMenuItem(value: '', child: Text('Auto (all completed)', key: Key('web.flow.topic.auto'))),
                  for (final t in topics)
                    DropdownMenuItem(value: t.key, child: Text(t.title, key: Key('web.flow.topic.${t.id}'), overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => onTopic(v == null || v.isEmpty ? null : v),
              );
                  final difficultyChips = Wrap(spacing: 8, runSpacing: 4, alignment: WrapAlignment.center, children: chips);
                  return box.maxWidth >= 500
                      ? Row(children: [Expanded(child: field), const SizedBox(width: 12), difficultyChips])
                      : Column(children: [field, const SizedBox(height: 8), difficultyChips]);
                },
              ),
              const SizedBox(height: 8),
              Text(
                ok ? '$questions questions from your completed work' : 'Not enough completed questions for this choice',
                key: const Key('web.flow.count'),
                textAlign: TextAlign.center,
              ),
              if (timed)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('The timer never pauses. At zero the test closes and is scored.',
                      key: const Key('web.timed.note'), style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
                ),
              const SizedBox(height: 10),
              FilledButton.icon(
                key: const Key('web.flow.start'),
                onPressed: ok ? onStart : null,
                icon: const Icon(Icons.play_arrow),
                label: const Text('Start'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
