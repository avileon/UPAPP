/// Small facts about where the app runs, and the camera safety net.
///
/// Split like `push_browser.dart`: the Android build must never see
/// `dart:js_interop`.
library;

export 'device_info_stub.dart' if (dart.library.js_interop) 'device_info_web.dart';
