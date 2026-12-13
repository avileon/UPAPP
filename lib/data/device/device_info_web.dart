import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import '../../domain/entities/browser_kind.dart';

/// Which browser, for the "how to allow location" steps. Order matters:
/// Samsung Internet and in-app browsers also say "Chrome" and "Safari".
BrowserKind browserKind() {
  final String ua = web.window.navigator.userAgent.toLowerCase();
  final bool ios = ua.contains('iphone') || ua.contains('ipad') ||
      (ua.contains('macintosh') && web.window.navigator.maxTouchPoints > 1);
  if (ios) {
    return BrowserKind.iosSafari;
  }
  if (ua.contains('samsungbrowser')) {
    return BrowserKind.samsung;
  }
  if (ua.contains('android')) {
    return BrowserKind.chromeAndroid;
  }
  return BrowserKind.desktop;
}

/// Stops every camera stream the page opened (see web/index.html).
void stopAllCameras() {
  try {
    if (globalContext.has('appdateStopCameras')) {
      globalContext.callMethod<JSAny?>('appdateStopCameras'.toJS);
    }
  } catch (_) {
    // A missing hook must never break closing a screen.
  }
}
