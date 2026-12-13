import '../../domain/entities/browser_kind.dart';

/// Not a browser.
BrowserKind browserKind() => BrowserKind.native;

/// Native cameras are released by their plugins; nothing to do.
void stopAllCameras() {}
