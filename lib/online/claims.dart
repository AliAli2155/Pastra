import 'package:flutter/foundation.dart' show visibleForTesting;

import 'online_service.dart';
import 'raw.dart';

/// What is in one of the player's slots.
class Held {
  const Held(this.key, {this.since});

  final String key;

  /// When it was taken; null when it is not (or no longer) the player's.
  final int? since;
}

/// Room codes and player codes are few, so a player holds only two of each
/// at a time (`claims/<uid>`: rooms in r1 and r2, player codes in h1 and h2).
/// The code goes into a slot first; the database then accepts the room or
/// the player code with it, and lets a slot go only when what it held is no
/// longer the player's. Two, because a rematch opens while the old room still
/// tells the guests where it is, and a new name is taken before the old one
/// is given back.
///
/// Best effort: when it does not work, taking the code itself fails.
class Claims {
  Claims._();

  static const Duration _wait = Duration(seconds: 8);

  /// Holds [code] for a room this player is about to open. An older room they
  /// left behind (two are there already) is cleared away.
  static Future<void> room(String code) => _hold(
        code,
        const <String>['r1', 'r2'],
        held: (key) async {
          final meta = rawMap(await _read('rooms/$key/meta'));
          return meta?['host'] == OnlineService.uid ? rawInt(meta?['created']) : null;
        },
        drop: (key) => OnlineService.ref('rooms/$key').remove(),
      );

  /// Holds [key] (name~code) for this player; [current] is the one they use.
  static Future<void> handle(String key, {String? current}) => _hold(
        key,
        const <String>['h1', 'h2'],
        held: (k) async => await _read('handles/$k') == OnlineService.uid ? (k == current ? 1 : 0) : null,
        drop: (k) => OnlineService.ref('handles/$k').remove(),
      );

  static Future<Object?> _read(String path) async =>
      (await OnlineService.ref(path).once().timeout(_wait)).snapshot.value;

  static Future<void> _hold(
    String key,
    List<String> slots, {
    required Future<int?> Function(String key) held,
    required Future<void> Function(String key) drop,
  }) async {
    try {
      final mine = 'claims/${OnlineService.uid}';
      final stored = rawMap(await _read(mine)) ?? const <String, dynamic>{};
      if (slots.any((s) => stored[s] == key)) return;
      final taken = <String, Held>{
        for (final s in slots)
          if (stored[s] is String) s: Held(stored[s] as String, since: await held(stored[s] as String)),
      };
      final choice = pick(slots, taken);
      if (choice.drop case final String old) await drop(old).timeout(_wait);
      await OnlineService.ref('$mine/${choice.slot}').set(key).timeout(_wait);
    } catch (_) {}
  }

  /// The slot to use: a free one, else the one held longest, whose content
  /// ([drop]) has to go first.
  @visibleForTesting
  static ({String slot, String? drop}) pick(List<String> slots, Map<String, Held> taken) {
    for (final s in slots) {
      if (taken[s]?.since == null) return (slot: s, drop: null);
    }
    final oldest = slots.reduce((a, b) => taken[b]!.since! < taken[a]!.since! ? b : a);
    return (slot: oldest, drop: taken[oldest]!.key);
  }
}
