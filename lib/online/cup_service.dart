import 'dart:async';
import 'dart:math';

import 'package:firebase_database/firebase_database.dart';

import '../game/name_filter.dart';
import 'cup_logic.dart';
import 'online_service.dart';
import 'raw.dart';

/// Everything stored for one cup (`cups/<key>`).
class CupData {
  const CupData({
    required this.key,
    this.start,
    this.host,
    this.teamSize = 1,
    this.targetScore = 51,
    this.signups = const <CupSignup>[],
    this.reports = const <String, List<CupReport>>{},
    this.gone = const <String, Map<String, List<int>>>{},
    this.present = const <String>{},
  });

  final String key;

  /// When it starts / started (null: a friends cup not started yet).
  final int? start;

  /// Creator of a friends cup.
  final String? host;

  /// A friends cup: 1v1 or 2v2 and the target score its creator chose.
  final int teamSize;
  final int targetScore;

  CupType get friendsType => CupType.friendsWith(teamSize: teamSize, targetScore: targetScore);
  final List<CupSignup> signups;

  /// What the players reported, by match.
  final Map<String, List<CupReport>> reports;

  /// By match and absent player: when others saw that they were away.
  final Map<String, Map<String, List<int>>> gone;

  /// uids of the players that have the cup screen open.
  final Set<String> present;

  bool get started => start != null && OnlineService.serverNow >= start!;

  bool hasSignup(String uid) => signups.any((s) => s.uid == uid);

  /// Plays in this cup (registered in time and not beyond the last group).
  bool plays(String uid, CupType type) =>
      start != null && CupBracket.groupOf(start!, signups, uid, maxGroups: type.maxGroups) >= 0;

  /// [scheduledStart] for scheduled cups; a friends cup reads `meta/start`.
  /// A registration for a scheduled cup names its start (the database closes
  /// it then); with another start it does not count.
  static CupData parse(String key, Object? value, {int? scheduledStart}) {
    if (value is! Map) return CupData(key: key, start: scheduledStart);
    final signups = <CupSignup>[];
    final players = value['players'];
    if (players is Map) {
      players.forEach((uid, raw) {
        if (raw is! Map) return;
        final t = raw['t'];
        if (t is! num || (scheduledStart != null && raw['s'] != scheduledStart)) return;
        signups.add(CupSignup('$uid', cleanName(raw['name']), t.toInt()));
      });
    }
    final reports = <String, List<CupReport>>{};
    rawMap(value['reports'])?.forEach((id, byPlayer) {
      rawMap(byPlayer)?.forEach((uid, raw) {
        if (raw is! Map) return;
        final w = raw['w'];
        final t = raw['t'];
        if (w is! num || t is! num) return;
        (reports[id] ??= <CupReport>[]).add(CupReport(uid, w.toInt(), t.toInt()));
      });
    });
    final gone = <String, Map<String, List<int>>>{};
    rawMap(value['gone'])?.forEach((id, absent) {
      rawMap(absent)?.forEach((uid, seenBy) {
        final times = <int>[
          for (final t in rawMap(seenBy)?.values ?? const <Object?>[])
            if (t is num) t.toInt(),
        ];
        if (times.isNotEmpty) (gone[id] ??= <String, List<int>>{})[uid] = times;
      });
    });
    final present = <String>{};
    final online = value['online'];
    if (online is Map) {
      online.forEach((uid, v) {
        if (v == true) present.add('$uid');
      });
    }
    final meta = value['meta'];
    final metaStart = meta is Map ? meta['start'] : null;
    return CupData(
      key: key,
      start: scheduledStart ?? (metaStart is num ? metaStart.toInt() : null),
      host: meta is Map && meta['host'] is String ? meta['host'] as String : null,
      teamSize: meta is Map && meta['teams'] == 2 ? 2 : 1,
      targetScore: meta is Map && meta['target'] is num ? (meta['target'] as num).toInt() : 51,
      signups: signups,
      reports: reports,
      gone: gone,
      present: present,
    );
  }
}

/// Reads and writes the cups.
class CupService {
  CupService._();

  static DatabaseReference _ref(String key) => OnlineService.ref('cups/$key');

  static Stream<CupData> watch(String key, {int? scheduledStart}) =>
      _ref(key).onValue.map((e) => CupData.parse(key, e.snapshot.value, scheduledStart: scheduledStart));

  static Future<CupData> read(String key) async =>
      CupData.parse(key, (await _ref(key).once().timeout(const Duration(seconds: 8))).snapshot.value);

  /// [start] of a scheduled cup; a friends cup has none yet.
  static Future<void> register(String key, String name, {int? start}) =>
      _ref(key).child('players/${OnlineService.uid}').set(
        <String, Object?>{'name': name, 't': ServerValue.timestamp, if (start != null) 's': start},
      );

  static Future<void> unregister(String key) => _ref(key).child('players/${OnlineService.uid}').remove();

  /// This player's word on how a match ended; the first one stays (the
  /// database refuses a second).
  static Future<void> report(String key, String matchId, int winner) async {
    try {
      await _ref(key)
          .child('reports/$matchId/${OnlineService.uid}')
          .set(<String, Object?>{'w': winner, 't': ServerValue.timestamp});
    } catch (_) {}
  }

  /// Reports that a player is not there (refused while they are, and in the
  /// first minute after they left).
  static Future<void> reportGone(String key, CupAbsence a) async {
    try {
      await _ref(key).child('gone/${a.matchId}/${a.uid}/${OnlineService.uid}').set(ServerValue.timestamp);
    } catch (_) {}
  }

  /// Marks the player as present while the subscription lives; when the
  /// connection drops the server writes when that was.
  static StreamSubscription<void> keepPresent(String key) => OnlineService.keepOnline(
        <String>['cups/$key/online/${OnlineService.uid}'],
        offline: ServerValue.timestamp,
      ).listen((_) {}, onError: (Object _) {});

  /// Opens a friends cup with a new 5-digit code and registers its creator.
  static Future<String> createFriendsCup(String name, {int teamSize = 1, int targetScore = 51}) async {
    final rnd = Random.secure();
    final uid = OnlineService.uid;
    for (var attempt = 0; attempt < 10; attempt++) {
      final code = (10000 + rnd.nextInt(90000)).toString();
      final tx = await _ref('${CupType.friends.id}$code').child('meta').runTransaction((value) {
        if (value != null) return Transaction.abort();
        return Transaction.success(<String, Object?>{
          'host': uid,
          'created': ServerValue.timestamp,
          'teams': teamSize,
          'target': targetScore,
        });
      });
      if (!tx.committed) continue;
      await register('${CupType.friends.id}$code', name);
      return code;
    }
    throw StateError('no free code');
  }

  /// The creator starts a friends cup: registrations close now.
  static Future<void> startFriendsCup(String key) => _ref(key).child('meta/start').set(ServerValue.timestamp);
}
