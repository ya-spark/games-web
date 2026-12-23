// The full screen button of the top bar (owner, 23 Dec 2026): fills the screen with the game, and brings the window back.
import 'package:flutter/material.dart';

import 'web_platform.dart';

/// The size of the small icon buttons at the right end of the top bar: narrow, so the pickers keep their room.
const Size kBarIconSize = Size(40, 44);

final ButtonStyle barIconStyle = IconButton.styleFrom(
  minimumSize: kBarIconSize,
  maximumSize: kBarIconSize,
  padding: EdgeInsets.zero,
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);

/// Follows the browser, so the icon is right after Esc too. One listener for the life of the page.
final ValueNotifier<bool> webFullscreen = _watch();

ValueNotifier<bool> _watch() {
  final n = ValueNotifier<bool>(isFullscreen());
  listenForFullscreen(() => n.value = isFullscreen());
  return n;
}

/// Shows nothing where the browser cannot do it (Safari on iPhone).
class WebFullscreenButton extends StatelessWidget {
  const WebFullscreenButton({super.key});

  @override
  Widget build(BuildContext context) {
    if (!fullscreenSupported()) return const SizedBox.shrink();
    return ValueListenableBuilder<bool>(
      valueListenable: webFullscreen,
      builder: (context, on, _) => IconButton(
        key: const Key('web.fullscreen.button'),
        tooltip: on ? 'Exit full screen' : 'Full screen',
        style: barIconStyle,
        onPressed: () => setFullscreen(!on),
        icon: Icon(on ? Icons.fullscreen_exit : Icons.fullscreen),
      ),
    );
  }
}
