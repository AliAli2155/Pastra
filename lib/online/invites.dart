import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../game/friends.dart';
import '../game/name_filter.dart';
import 'online_service.dart';
import 'social_service.dart';

/// An invitation to a room from another player.
class TableInvite {
  const TableInvite({required this.fromUid, required this.name, required this.code, required this.time});

  final String fromUid;
  final String name;
  final String code;

  /// Server time in milliseconds.
  final int time;
}

/// Invitations between players (`invites/<to>/<from>`): the receiver sees a
/// banner while the game is open and joins with one tap.
class Invites {
  Invites._();

  /// An invitation older than this is ignored.
  static const Duration maxAge = Duration(minutes: 15);

  static Future<bool> send({required String toUid, required String name, required String code}) async {
    try {
      if (await OnlineService.ensureReady() != null) return false;
      var clean = name.trim();
      if (clean.length > 16) clean = clean.substring(0, 16);
      await OnlineService.ref('invites/$toUid/${OnlineService.uid}').set(<String, Object?>{
        'name': clean,
        'code': code,
        't': ServerValue.timestamp,
      }).timeout(const Duration(seconds: 8));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The invitations for this player, newest first (fresh ones only).
  /// [friends] are the players they know.
  static Stream<List<TableInvite>> watch({required List<Friend> Function() friends}) async* {
    if (await OnlineService.ensureReady() != null) return;
    yield* OnlineService.ref('invites/${OnlineService.uid}').onValue.asyncMap((e) async {
      final v = e.snapshot.value;
      final out = <TableInvite>[];
      if (v is Map) {
        final now = OnlineService.serverNow;
        final known = <String, Friend>{for (final f in friends()) f.uid: f};
        for (final entry in v.entries) {
          final from = '${entry.key}';
          final raw = entry.value;
          if (raw is! Map) continue;
          final code = raw['code'];
          final t = raw['t'];
          if (code is! String || t is! num) continue;
          if (now - t.toInt() > maxAge.inMilliseconds) continue;
          final name = senderName(from, known, known.containsKey(from) ? null : await _profile(from));
          out.add(TableInvite(fromUid: from, name: name, code: code, time: t.toInt()));
        }
      }
      out.sort((a, b) => b.time.compareTo(a.time));
      return out;
    });
  }

  static Future<PlayerStatus?> _profile(String uid) async {
    try {
      return await SocialService.profile(uid);
    } catch (_) {
      return null;
    }
  }

  /// The sender's name: as in the friends list, or from their profile when
  /// it is confirmed. Not what the invitation says – anybody can write
  /// anybody's name there.
  @visibleForTesting
  static String senderName(String uid, Map<String, Friend> known, PlayerStatus? profile) {
    if (known[uid] case final Friend f) return PlayerHandle.format(f.name, f.tag);
    return profile == null ? neutralName : PlayerHandle.format(profile.name, profile.tag);
  }

  static Future<void> dismiss(String fromUid) async {
    try {
      await OnlineService.ref('invites/${OnlineService.uid}/$fromUid').remove();
    } catch (_) {}
  }
}
