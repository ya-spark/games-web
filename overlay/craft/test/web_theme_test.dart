// The theme menu of the top bar (owner, 23 Dec 2026).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:APP_PKG/web_product/web_platform.dart';
import 'package:APP_PKG/web_product/web_theme.dart';

void main() {
  testWidgets('the menu offers five themes, switches and saves the choice', (t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: WebThemeButton())));
    Future<void> pick(String id) async {
      await t.tap(find.byKey(const Key('web.theme.button')));
      await t.pumpAndSettle();
      expect(find.byType(PopupMenuItem<String>), findsNWidgets(5));
      await t.tap(find.byKey(Key('web.theme.$id')));
      await t.pumpAndSettle();
    }

    await pick('ocean');
    expect(webThemeChoice.value, 'ocean');
    expect(storageGet(webColorKey), 'ocean');
    await pick('dark');
    expect(storageGet(webThemeKey), 'dark');
    expect(readWebTheme(), 'dark');
    await pick('classic');
    expect(storageGet(webThemeKey), 'light');
    expect(readWebTheme(), 'classic');
  });
}
