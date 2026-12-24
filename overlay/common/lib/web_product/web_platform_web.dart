// ignore_for_file: depend_on_referenced_packages
// Browser side of web_platform.dart (package:web). Every call is guarded: a browser that blocks storage or the network
// simply behaves as if nothing was stored or fetched.
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:web/web.dart' as web;

String? storageGet(String key) {
  try {
    return web.window.localStorage.getItem(key);
  } on Object {
    return null;
  }
}

void storageSet(String key, String value) {
  try {
    web.window.localStorage.setItem(key, value);
  } on Object {
    // Blocked or full: forget it.
  }
}

Future<String?> fetchText(String url) async {
  try {
    final res = await web.window.fetch(url.toJS).toDart;
    if (!res.ok) return null;
    return (await res.text().toDart).toDart;
  } on Object {
    return null;
  }
}

/// Leaves this build for another page (a different slug, or the catalog).
void navigateTo(String url) => web.window.location.href = url;

/// Opens a page (My stars, Report) in a new tab or window, so the game stays open (owner, 21 Dec 2026).
void openInNewTab(String url) => web.window.open(url, '_blank');

/// Rewrites the address bar without reloading, so a reload or a shared link reopens what is on screen.
void replaceHash(String hash) {
  try {
    // A bare '#...' would be resolved against <base href> (the build folder) and move the address bar there.
    final loc = web.window.location;
    web.window.history.replaceState(null, '', '${loc.pathname}${loc.search}$hash');
  } on Object {
    // Not available: the address just stays as it was.
  }
}

/// Takes one query parameter out of the address bar without reloading; the rest of the address stays.
void dropQueryParam(String name) {
  try {
    final url = web.URL(web.window.location.href);
    url.searchParams.delete(name);
    web.window.history.replaceState(null, '', '${url.pathname}${url.search}${url.hash}');
  } on Object {
    // Not available: the address just stays as it was.
  }
}

/// Stops Flutter from rewriting the address bar (it would turn `#/game/sudoku` into `#/` after a dialog closes, so a
/// reload would lose the link). Call once at the start of main(), before the link is read.
void keepAddressAsIs() => setUrlStrategy(null);

/// Calls [onInput] on every pointer, key, touch or wheel input on the page (the student report's active time).
void listenForInput(void Function() onInput) {
  try {
    final cb = ((web.Event _) => onInput()).toJS;
    for (final t in const ['pointerdown', 'keydown', 'touchstart', 'wheel']) {
      web.window.addEventListener(t, cb, web.AddEventListenerOptions(passive: true, capture: true));
    }
  } on Object {
    // No events: no active time is counted.
  }
}

/// True while the page is on screen (not a hidden tab or a minimised window).
bool pageVisible() {
  try {
    return web.document.visibilityState == 'visible';
  } on Object {
    return true;
  }
}

/// False where the page cannot go full screen (Safari on iPhone, an embedded frame without permission).
bool fullscreenSupported() {
  try {
    // Asked for by name first: an older browser has no such property at all.
    return web.document.has('fullscreenEnabled') && web.document.fullscreenEnabled;
  } on Object {
    return false;
  }
}

bool isFullscreen() {
  try {
    return web.document.fullscreenElement != null;
  } on Object {
    return false;
  }
}

/// The whole page goes full screen, not only the game, so the top bar and Flutter's dialogs stay usable. Must be called
/// from a tap or a key press. A refusal is ignored: the page simply stays as it is.
Future<void> setFullscreen(bool on) async {
  try {
    if (on) {
      await web.document.documentElement?.requestFullscreen().toDart;
    } else {
      await web.document.exitFullscreen().toDart;
    }
  } on Object {
    // Refused by the browser.
  }
}

/// Calls [onChange] whenever full screen starts or ends, also by Esc or the phone's back gesture.
void listenForFullscreen(void Function() onChange) {
  try {
    web.document.addEventListener('fullscreenchange', ((web.Event _) => onChange()).toJS);
  } on Object {
    // No events: the icon does not follow Esc.
  }
}

JSObject? _ads() {
  try {
    return (web.window as JSObject).getProperty<JSObject?>('AMCAds'.toJS);
  } on Object {
    return null;
  }
}

/// True when site/ads.js says an ad may show in [place] (switched on, with an ad unit id, outside Europe).
bool adReady(String place) {
  try {
    return _ads()?.callMethod<JSBoolean>('ready'.toJS, place.toJS).toDart ?? false;
  } on Object {
    return false;
  }
}

final Set<String> _adViews = {};

/// The element site/ads.js fills with one ad.
Widget adView(String place, int width, int height) {
  final type = 'amc-ad-$place-${width}x$height';
  if (_adViews.add(type)) {
    ui_web.platformViewRegistry.registerViewFactory(type, (int _) {
      final holder = web.document.createElement('div') as web.HTMLElement;
      try {
        _ads()?.callMethodVarArgs('mount'.toJS, [holder as JSObject, place.toJS, width.toJS, height.toJS]);
      } on Object {
        // Blocked: the box stays empty.
      }
      return holder;
    });
  }
  return HtmlElementView(viewType: type);
}
