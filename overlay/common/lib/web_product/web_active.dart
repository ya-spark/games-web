// Active time for the student report (owner, 21 Dec 2026): seconds are counted only while the page is visible AND there
// was input in the last 60 seconds, into `amc.active` (by local hour) and `amc.activeAct` (by day and activity). On this
// device only (web_report.dart).
import 'dart:async';

import 'web_platform.dart';
import 'web_report.dart';

/// The activity (topic key) being played now, set by the shell; null when none (a menu, a puzzle game).
String? currentActivity;

Timer? _timer;

/// Starts counting once per page (later calls do nothing).
void startActiveTime() {
  if (_timer != null) return;
  final clock = ActiveClock();
  listenForInput(() => clock.input(DateTime.now()));
  clock.tick(DateTime.now(), visible: pageVisible());
  _timer = Timer.periodic(const Duration(seconds: 5), (_) {
    final now = DateTime.now();
    final s = clock.tick(now, visible: pageVisible());
    if (s > 0) {
      try {
        addActiveSeconds(storageGet, storageSet, now, s, activity: currentActivity);
      } on Object {
        // storage blocked or full: nothing is counted
      }
    }
  });
}
