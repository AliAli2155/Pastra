import 'package:flutter/foundation.dart';

import 'ad_breaks_stub.dart' if (dart.library.js_interop) 'ad_breaks_web.dart' as web;

/// Full-screen ads between two games, on the web only (`web/ads.js`, switched
/// off there until Google has approved them). Never during a game, and the
/// game never waits for an ad that does not come.
class AdBreaks {
  AdBreaks._();

  /// At least this long between two ads.
  static const Duration gap = Duration(minutes: 3);

  static DateTime? _last;

  /// Tests: shows an ad instead of the web page, true = it was seen.
  @visibleForTesting
  static Future<bool> Function()? presenter;

  @visibleForTesting
  static void reset() {
    _last = null;
    presenter = null;
  }

  /// Whether an ad may come now, after [gamesPlayed] finished games in all
  /// (the first one is always followed by nothing) and the [last] ad.
  static bool due({required int gamesPlayed, required bool tournament, required DateTime now, DateTime? last}) =>
      gamesPlayed > 1 && !tournament && (last == null || now.difference(last) >= gap);

  /// Called when a finished game is left; ends when the next screen may come.
  static Future<void> afterGame({required int gamesPlayed, required bool tournament, required bool sound}) async {
    final show = presenter ?? (web.adsReady() ? () => web.showAd(sound: sound) : null);
    if (show == null || !due(gamesPlayed: gamesPlayed, tournament: tournament, now: DateTime.now(), last: _last)) {
      return;
    }
    if (await show()) _last = DateTime.now();
  }
}
