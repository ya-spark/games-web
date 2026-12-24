// What the web shell shows beside and under a game (owner, 24 Dec 2026): the how-to-play card while a round is being
// played, and after a round one child-directed ad. Which ads may show at all is decided in site/ads.js (window.AMCAds):
// switched off, or with no ad unit id, nothing is requested and the card stays.
import 'dart:async';

import 'package:flutter/material.dart';

import 'web_platform.dart';
import 'web_rules_data.dart';

/// True while the results screen of a round is up. No ad is ever shown when it is false.
final ValueNotifier<bool> webRoundOver = ValueNotifier<bool>(false);

/// Changes [webRoundOver] after the current frame work: it is called while widgets are being built or removed.
void setWebRoundOver(bool over) => scheduleMicrotask(() => webRoundOver.value = over);

/// A labelled ad of a fixed size, so nothing moves when it loads.
class WebAdBox extends StatelessWidget {
  const WebAdBox({super.key, required this.place, required this.width, required this.height});
  final String place;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Advertisement', style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 4),
          SizedBox(width: width, height: height, child: adView(place, width.round(), height.round())),
        ],
      );
}

/// The right column of a game on a wide window.
class WebRightColumn extends StatelessWidget {
  const WebRightColumn({super.key, required this.gameId});
  final String? gameId;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: webRoundOver,
        builder: (context, over, _) => LayoutBuilder(
          builder: (context, box) {
            if (over && adReady('side') && box.maxHeight >= 240) {
              final tall = box.maxHeight >= 640;
              return Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: WebAdBox(place: 'side', width: tall ? 160 : 200, height: tall ? 600 : 200),
                ),
              );
            }
            final rules = webRulesData[gameId];
            if (rules == null) return const SizedBox.shrink();
            return SingleChildScrollView(
              padding: const EdgeInsets.only(top: 8, bottom: 12),
              child: _HowToCard(rules: rules.rules, tips: rules.tips),
            );
          },
        ),
      );
}

class _HowToCard extends StatelessWidget {
  const _HowToCard({required this.rules, required this.tips});
  final List<String> rules;
  final List<String> tips;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = TextStyle(fontSize: 14, height: 1.35, color: theme.colorScheme.onSurface);
    Widget line(String text) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(text, style: body),
        );
    return Card(
      key: const Key('web.howTo'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text('How to play', style: theme.textTheme.titleSmall)),
            for (final r in rules.take(3)) line(r),
            if (tips.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Tips', style: theme.textTheme.titleSmall),
              for (final t in tips.take(3)) line('• $t'),
            ],
          ],
        ),
      ),
    );
  }
}
