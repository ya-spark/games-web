// The theme menu of the web games (owner, 23 Dec 2026): Classic, Dark, Sunset, Forest and Ocean, saved on this device
// only. The games list page (site/index.html) has the same button, menu and saved keys: `amc.theme` (dark or light) and
// `amc.color`; change both together (site/theme.test.js). Classic with nothing saved is the build's own look. The colour sets are the apps' own (color_themes.dart).
import 'package:flutter/material.dart';

import 'web_fullscreen.dart' show barIconStyle;
import 'web_platform.dart';

const String webThemeKey = 'amc.theme';
const String webColorKey = 'amc.color';

/// Menu entries: id, the label and the swatch.
const List<(String, String, Color)> webThemes = [
  ('classic', 'Classic', Color(0xFF0B7F72)),
  ('dark', 'Dark', Color(0xFF17202B)),
  ('sunset', 'Sunset', Color(0xFFE8743B)),
  ('forest', 'Forest', Color(0xFF2F8F4E)),
  ('ocean', 'Ocean', Color(0xFF1E88C8)),
];

String readWebTheme() {
  if (storageGet(webThemeKey) == 'dark') return 'dark';
  final c = storageGet(webColorKey);
  return c != 'dark' && webThemes.any((t) => t.$1 == c) ? c! : 'classic';
}

/// Read once at start; [setWebTheme] changes it and the app rebuilds its theme.
final ValueNotifier<String> webThemeChoice = ValueNotifier<String>(readWebTheme());

/// Shows and remembers [id]. A browser that blocks storage keeps the choice until the page is closed.
void setWebTheme(String id) {
  storageSet(webThemeKey, id == 'dark' ? 'dark' : 'light');
  if (id != 'dark') storageSet(webColorKey, id);
  webThemeChoice.value = id;
}

/// The top bar button: a palette that opens the five themes, the current one ticked.
class WebThemeButton extends StatelessWidget {
  const WebThemeButton({super.key});

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
        key: const Key('web.theme.button'),
        tooltip: 'Theme',
        padding: EdgeInsets.zero,
        style: barIconStyle,
        icon: const Icon(Icons.palette_outlined),
        onSelected: setWebTheme,
        itemBuilder: (context) => [
          for (final (id, label, swatch) in webThemes)
            PopupMenuItem<String>(
              key: Key('web.theme.$id'),
              value: id,
              child: Row(children: [
                Icon(Icons.circle, size: 18, color: swatch),
                const SizedBox(width: 10),
                Text(label),
                const Spacer(),
                if (webThemeChoice.value == id) const Icon(Icons.check, size: 18),
              ]),
            ),
        ],
      );
}
