// Stub of web_platform.dart for the Dart VM (tests): storage lives in memory, nothing is fetched or navigated.
import 'package:flutter/widgets.dart';

final Map<String, String> _store = {};

/// Everything stored by [storageSet] in this process (tests read and clear it).
Map<String, String> get memoryStorage => _store;

String? storageGet(String key) => _store[key];

void storageSet(String key, String value) => _store[key] = value;

Future<String?> fetchText(String url) async => null;

/// Addresses opened through [navigateTo], newest last (tests read this).
final List<String> navigated = [];

void navigateTo(String url) => navigated.add(url);

/// Addresses opened through [openInNewTab], newest last (tests read this).
final List<String> openedInNewTab = [];

void openInNewTab(String url) => openedInNewTab.add(url);

void replaceHash(String hash) {}

/// Query parameters taken out of the address through [dropQueryParam] (tests read this).
final List<String> droppedParams = [];

void dropQueryParam(String name) => droppedParams.add(name);

void keepAddressAsIs() {}

/// Input listeners registered through [listenForInput] (tests call them).
final List<void Function()> inputListeners = [];

void listenForInput(void Function() onInput) => inputListeners.add(onInput);

bool pageVisible() => true;

/// What the browser can do, for tests of the full screen button.
bool stubFullscreenSupported = true;
bool _fullscreen = false;
void Function()? _onFullscreen;

bool fullscreenSupported() => stubFullscreenSupported;

bool isFullscreen() => _fullscreen;

/// Also what Esc does in a browser: the state changes and the listener is told.
void setFullscreen(bool on) {
  _fullscreen = on;
  _onFullscreen?.call();
}

void listenForFullscreen(void Function() onChange) => _onFullscreen = onChange;

/// The ad places that may show an ad (site/ads.js in a browser); tests add to it.
final Set<String> stubAdPlaces = <String>{};

bool adReady(String place) => stubAdPlaces.contains(place);

Widget adView(String place, int width, int height) => SizedBox(key: Key('web.ad.$place'));
