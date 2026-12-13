import 'package:flutter/widgets.dart';

/// Whether the app is on screen right now.
///
/// December 2026 QA: polls, location reads and cameras kept running with the
/// tab in the background or the screen off — every five seconds, all night.
/// Anything that costs battery checks [isActive] before doing work, and
/// listens to [active] to catch up the moment the person comes back.
///
/// On the web Flutter reports `visibilitychange` as a lifecycle change:
/// hidden tab / locked screen → `hidden`/`paused`, back → `resumed`.
/// `inactive` (window lost focus but is still visible) counts as on screen.
class Foreground with WidgetsBindingObserver {
  Foreground._() {
    WidgetsFlutterBinding.ensureInitialized();
    WidgetsBinding.instance.addObserver(this);
  }

  static final Foreground instance = Foreground._();

  /// True while the app is visible.
  final ValueNotifier<bool> active = ValueNotifier<bool>(true);

  bool get isActive => active.value;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active.value = switch (state) {
      AppLifecycleState.resumed || AppLifecycleState.inactive => true,
      AppLifecycleState.hidden ||
      AppLifecycleState.paused ||
      AppLifecycleState.detached =>
        false,
    };
  }
}
