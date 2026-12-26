import 'dart:async';
import 'dart:js_interop';

// `window.pastraAds` in web/ads.js; missing while the ads are switched off.

@JS('pastraAds')
external _PageAds? get _ads;

extension type _PageAds._(JSObject _) implements JSObject {
  external bool ready();
  external void show(bool sound, JSFunction done);
}

/// Whether Google's ads are there (not with an ad blocker).
bool adsReady() {
  try {
    return _ads?.ready() ?? false;
  } catch (_) {
    return false;
  }
}

/// Shows an ad if there is one; ends when it is closed. True: it was seen.
Future<bool> showAd({required bool sound}) {
  final done = Completer<bool>();
  void finish(bool shown) {
    if (!done.isCompleted) done.complete(shown);
  }

  try {
    _ads!.show(sound, ((JSBoolean shown) => finish(shown.toDart)).toJS);
  } catch (_) {
    finish(false);
  }
  return done.future;
}
